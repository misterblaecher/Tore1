import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_context/app_context.dart';
import '../../../core/auth/providers.dart';
import '../../../core/network/error_mapper.dart';
import '../../../state.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../events/presentation/event_ranking_screen.dart';
import '../../../product_api.dart';
import '../../polymarket/create_market_screen.dart';
import '../../polymarket/market_card.dart';
import '../../polymarket/my_positions_screen.dart';
import '../../polymarket/polymarket_models.dart';
import '../../polymarket/ready_markets_screen.dart';

/// Filtres du hub (roadmap UI USER, § 11 « Polymarket GLOBAL »).
enum MarketFilter {
  live('En cours', 'live', 'all'),
  objective('Objectifs', 'live', 'objective'),
  subjective('Subjectifs', 'live', 'subjective'),
  resolved('Résolus', 'resolved', 'all');

  const MarketFilter(this.label, this.status, this.type);

  final String label;
  final String status;
  final String type;
}

typedef _HubQuery = ({int? eventId, MarketFilter filter});

final _hubMarketsProvider = FutureProvider.autoDispose
    .family<List<MarketLite>, _HubQuery>((ref, query) async {
  final filter = query.filter;
  final page = await ref.watch(apiProvider).fetchPolymarketMarkets(
        scope: query.eventId == null ? 'global' : 'event',
        eventId: query.eventId,
        status: filter.status,
        type: filter.type,
        limit: 50,
      );
  return page.items;
});

/// Hub Polymarket : tous les marchés publics par défaut, ou limité aux marchés d'une soirée.
class PolymarketTabScreen extends ConsumerStatefulWidget {
  const PolymarketTabScreen({super.key, this.eventId});

  final int? eventId;

  @override
  ConsumerState<PolymarketTabScreen> createState() =>
      _PolymarketTabScreenState();
}

class _PolymarketTabScreenState extends ConsumerState<PolymarketTabScreen> {
  MarketFilter _filter = MarketFilter.live;

  @override
  Widget build(BuildContext context) {
    final eventId = widget.eventId;
    final query = (eventId: eventId, filter: _filter);
    final markets = ref.watch(_hubMarketsProvider(query));
    final rankingEnabled =
        ref.watch(appContextProvider).activeEventModules?['classement'] == true;
    final isAuthed = ref.watch(authSessionProvider).isAuthed;

    return Scaffold(
      appBar: AppBar(
        title: const Text('POLYMARKET'),
        actions: [
          if (eventId != null && rankingEnabled)
            IconButton(
              tooltip: 'Classement',
              icon: const Icon(Icons.emoji_events_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => EventRankingScreen(eventId: eventId),
                ),
              ),
            ),
          if (isAuthed)
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => MyPositionsScreen(
                    scope: eventId == null ? 'all' : 'event',
                    eventId: eventId,
                  ),
                ),
              ),
              child: const Text('Mes Picks'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(_hubMarketsProvider(query).future),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final filter in MarketFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: DaFilterPill(
                        label: filter.label,
                        selected: filter == _filter,
                        onTap: () => setState(() => _filter = filter),
                      ),
                    ),
                ],
              ),
            ),
            if (eventId != null) _OrganizerPanel(eventId: eventId, onCreated: () {
              ref.invalidate(_hubMarketsProvider(query));
            }),
            const SizedBox(height: 16),
            ...markets.when(
              loading: () => [
                for (var i = 0; i < 3; i++)
                  Container(
                    height: 130,
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: DaDecor.card(),
                  ),
              ],
              error: (error, _) => [
                DaEmptyState(
                  icon: Icons.wifi_off_outlined,
                  title: 'Impossible de charger les marchés.',
                  message: ErrorMapper.message(error),
                  action: DaButton.outlineGold(
                    label: 'Réessayer',
                    icon: Icons.refresh,
                    onPressed: () =>
                        ref.invalidate(_hubMarketsProvider(query)),
                  ),
                ),
              ],
              data: (items) => [
                if (items.isEmpty)
                  const DaEmptyState(
                    icon: Icons.query_stats,
                    title: 'Aucun marché dans cette catégorie.',
                    message: 'Les marchés s’affichent ici dès leur ouverture.',
                  ),
                for (final market in items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: MarketCard(market: market, eventId: eventId),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Outils de l'organisateur ; invisible pour les autres.
class _OrganizerPanel extends ConsumerWidget {
  const _OrganizerPanel({required this.eventId, required this.onCreated});

  final int eventId;
  final VoidCallback onCreated;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(authSessionProvider).isAuthed) {
      return const SizedBox.shrink();
    }
    final settings = ref.watch(marketSettingsProvider(eventId)).valueOrNull;
    if (settings?['canManage'] != true) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: DaCard(
        padding: const EdgeInsets.all(12),
        child: Material(
          color: Colors.transparent,
          child: Column(
            children: [
              DaButton.outlineGold(
                label: 'Ajouter des votes',
                icon: Icons.add,
                onPressed: () async {
                  final created = await Navigator.of(context).push<bool>(
                    MaterialPageRoute(
                      builder: (_) => ReadyMarketsScreen(eventId: eventId),
                    ),
                  );
                  if (created == true) onCreated();
                },
              ),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('Le staff peut jouer'),
                value: settings?['staffCanPlay'] != false,
                onChanged: (value) async {
                  final messenger = ScaffoldMessenger.of(context);
                  try {
                    await ref
                        .read(productApiProvider)
                        .setStaffCanPlay(eventId, value);
                    ref.invalidate(marketSettingsProvider(eventId));
                  } catch (error) {
                    if (messenger.mounted) {
                      messenger.showSnackBar(SnackBar(
                          content: Text(ErrorMapper.message(error))));
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
