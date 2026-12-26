import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_context/app_context.dart';
import '../../../core/network/network_state_provider.dart';
import '../../../shared/utils/api_date.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../events/presentation/event_config_providers.dart';
import '../../events/presentation/event_ranking_screen.dart';
import '../../qr/presentation/module_unavailable_screen.dart';
import '../../ticker/ticker_filter_provider.dart';
import '../../ticker/ticker_models.dart';
import '../../ticker/ticker_providers.dart';

class TickerScreen extends ConsumerWidget {
  const TickerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ctx = ref.watch(appContextProvider);
    final eventId = ctx.activeEventId;
    if (eventId == null) {
      return const Scaffold(
          body:
              Center(child: Text('Choisis une soirée pour voir le direct.')));
    }

    final configAsync = ref.watch(eventConfigProvider(eventId));
    return configAsync.when(
      loading: () => Scaffold(
        appBar: AppBar(title: const Text('En direct')),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (_, __) => Scaffold(
        appBar: AppBar(title: const Text('En direct')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 48),
                const SizedBox(height: 12),
                const Text(
                  'Impossible de charger le direct.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () =>
                      ref.invalidate(eventConfigProvider(eventId)),
                  child: const Text('Réessayer'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (config) {
        if (!config.tickerEnabled) {
          return const ModuleUnavailableScreen(
            title: 'Direct indisponible',
            message: 'L’organisateur n’a pas activé le direct pour cette soirée.',
            reasonCode: 'module_off',
          );
        }
        return _TickerFeed(eventId: eventId);
      },
    );
  }

}

class _TickerFeed extends ConsumerStatefulWidget {
  const _TickerFeed({required this.eventId});

  final int eventId;

  @override
  ConsumerState<_TickerFeed> createState() => _TickerFeedState();
}

class _TickerFeedState extends ConsumerState<_TickerFeed> {
  /// Fil figé pendant la pause (null : le fil défile normalement).
  List<TickerItem>? _frozen;

  bool _matches(TickerItem item, TickerFilter filter) => switch (filter) {
        TickerFilter.all => true,
        TickerFilter.prices => item.type == 'price',
        TickerFilter.orders => item.type == 'order',
        TickerFilter.gifts => item.type == 'gift',
        TickerFilter.alerts => item.severity == 'warning' ||
            item.severity == 'error' ||
            item.type == 'broadcast',
      };

  Future<void> _pickFilter(TickerFilter selected) async {
    final filter = await showModalBottomSheet<TickerFilter>(
      context: context,
      backgroundColor: DaColors.bgRaised,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DaSectionHeader('AFFICHER'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final filter in TickerFilter.values)
                    DaFilterPill(
                      label: filter.label,
                      selected: filter == selected,
                      onTap: () => Navigator.of(context).pop(filter),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (filter == null || !mounted) return;
    ref.read(tickerFilterProvider(widget.eventId).notifier).state = filter;
  }

  @override
  Widget build(BuildContext context) {
    final eventId = widget.eventId;
    final state = ref.watch(tickerControllerProvider(eventId));
    final selected = ref.watch(tickerFilterProvider(eventId));
    final offline = ref.watch(networkStatusProvider) == NetworkState.offline;
    final rankingEnabled =
        ref.watch(appContextProvider).activeEventModules?['classement'] == true;
    final paused = _frozen != null;
    final shown = _frozen ?? state.items;
    final shownIds = shown.map((item) => item.id).toSet();
    final waiting = paused
        ? state.items.where((item) => !shownIds.contains(item.id)).length
        : 0;
    final items = shown.where((item) => _matches(item, selected)).toList();
    final lastSync = state.lastSyncAt;

    return Scaffold(
      appBar: AppBar(
        title: const Text('En direct'),
        actions: [
          IconButton(
            tooltip: paused ? 'Reprendre' : 'Mettre en pause',
            onPressed: () =>
                setState(() => _frozen = paused ? null : state.items),
            icon: Icon(paused ? Icons.play_arrow : Icons.pause),
          ),
          IconButton(
            tooltip: 'Filtrer',
            onPressed: () => _pickFilter(selected),
            icon: Icon(Icons.tune,
                color: selected == TickerFilter.all ? null : DaColors.gold),
          ),
          if (rankingEnabled)
            IconButton(
              tooltip: 'Classement',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EventRankingScreen(eventId: eventId),
                ),
              ),
              icon: const Icon(Icons.emoji_events_outlined),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () =>
            ref.read(tickerControllerProvider(eventId).notifier).refresh(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            if (offline || state.unstableConnection)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  '${offline ? 'Hors ligne' : 'Connexion instable'}'
                  '${lastSync == null ? '' : ' · à jour à ${timeLabel(lastSync)}'}',
                  style: DaText.meta.copyWith(color: DaColors.warning),
                ),
              ),
            if (paused)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: DaButton.outlineGold(
                  label: waiting == 0
                      ? 'En pause · reprendre'
                      : '$waiting nouveau${waiting > 1 ? 'x' : ''} · reprendre',
                  icon: Icons.play_arrow,
                  onPressed: () => setState(() => _frozen = null),
                ),
              ),
            if (state.loading && state.items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 100),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 100),
                child: Center(child: Text('Aucune activité.')),
              )
            else
              for (final item in items) _TickerTile(item: item),
          ],
        ),
      ),
    );
  }
}

String _orderStatusLabel(String status) => switch (status.toLowerCase()) {
      'created' || 'pending' => 'Nouvelle commande',
      'paid' => 'Commande payée',
      'accepted' || 'preparing' || 'in_progress' => 'Commande en préparation',
      'ready' => 'Commande prête',
      'served' || 'delivered' || 'completed' || 'done' => 'Commande servie',
      'cancelled' || 'canceled' || 'refunded' => 'Commande annulée',
      _ => 'Commande',
    };

class _TickerTile extends StatelessWidget {
  const _TickerTile({required this.item});

  final TickerItem item;

  @override
  Widget build(BuildContext context) {
    final (title, subtitle, icon) = switch (item.payload) {
      BroadcastTickerPayload p => (
          'Annonce',
          p.message,
          Icons.campaign_outlined
        ),
      GiftTickerPayload p => (
          'Cadeau',
          '${p.fromLabel} a offert ${p.amount} crédits à ${p.toLabel}',
          Icons.card_giftcard
        ),
      PriceTickerPayload p => (
          'Prix en ${p.direction == 'up' ? 'hausse' : 'baisse'}',
          '${p.drinkName} : ${p.fromPrice} → ${p.toPrice}',
          p.direction == 'up' ? Icons.trending_up : Icons.trending_down
        ),
      OrderTickerPayload p => (
          _orderStatusLabel(p.status),
          'N° ${p.orderId} · ${p.totalTickets} crédits',
          Icons.receipt_long
        ),
    };
    // Le backend envoie l'heure UTC sans fuseau.
    final at = parseApiDate(item.ts.toIso8601String()) ?? item.ts;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DaCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: DaColors.gold),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: DaText.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(subtitle, style: DaText.meta),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(timeLabel(at), style: DaText.small),
          ],
        ),
      ),
    );
  }
}
