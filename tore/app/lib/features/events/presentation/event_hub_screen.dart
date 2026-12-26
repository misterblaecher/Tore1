import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/network_state_provider.dart';
import '../../../core/perf/prefetch.dart';
import '../../../shared/utils/runtime_write_guard.dart';
import '../../../shared/utils/write_gate.dart';
import '../../../shared/widgets/service_limited_banner.dart';
import '../../broadcast/broadcast_screen.dart';
import '../../menu_market/presentation/menu_screen.dart';
import 'event_polymarket_screen.dart';
import 'event_ranking_screen.dart';
import '../../navigation/presentation/ticker_screen.dart';
import '../../wallet/presentation/wallet_screen.dart';
import '../../hunt/presentation/hunt_screen.dart';
import '../../battles/presentation/battles_screen.dart';
import '../../safety/presentation/safety_screen.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import 'music_vote_screen.dart';
import 'active_event_context_provider.dart';
import '../../map_calendar/presentation/event_map_screen.dart';

class EventHubScreen extends ConsumerWidget {
  const EventHubScreen(
      {super.key, required this.eventId, required this.eventName});

  final int eventId;
  final String eventName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contextAsync = ref.watch(activeEventContextProvider);
    final candidate = contextAsync.valueOrNull;
    final eventCtx = candidate?.eventId == eventId ? candidate : null;
    final rawState = (eventCtx?.eventState ?? 'RUNNING').toUpperCase();
    final state = rawState == 'LIVE'
        ? 'RUNNING'
        : rawState == 'PAUSE'
            ? 'PAUSED'
            : rawState == 'CLOSED'
                ? 'ENDED'
                : rawState;
    final title = eventCtx?.eventName ?? eventName;
    final modules = eventCtx?.modulesOn ?? const <String, bool>{};

    WidgetsBinding.instance.addPostFrameCallback((_) {
      prefetchEventEssentials(
          read: ref.read,
          refresh: ref.refresh,
          eventId: eventId,
          modulesOn: modules);
    });

    final readOnly = isReadOnly(ref);
    final network = ref.watch(networkStatusProvider);
    final degradedBlocked = network == NetworkState.degraded;
    final runtimeBlocked = isWriteBlockedByEventState(state);
    final globalBlocked = isWriteBlocked(
        readOnly: readOnly,
        runtimeBlocked: runtimeBlocked,
        degradedBlocked: degradedBlocked);
    final eventReason = eventWriteBlockedReason(state);

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            tooltip: 'Actualiser',
            onPressed: () => ref
                .read(activeEventContextProvider.notifier)
                .refresh(force: true),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Header(state: state, lastUpdatedAt: eventCtx?.lastUpdatedAt),
          const SizedBox(height: 10),
          if (globalBlocked)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: ServiceLimitedBanner(
                message: eventReason ??
                    writeBlockedMessage(
                        readOnly: readOnly,
                        degradedBlocked: degradedBlocked,
                        runtimeState: state),
              ),
            ),
          ..._moduleCards(context, modules, eventId),
        ],
      ),
    );
  }

  List<Widget> _moduleCards(
      BuildContext context, Map<String, bool> modulesOn, int eventId) {
    final modules = [
      _module(
        key: 'menu',
        title: 'Menu',
        subtitle: 'Commander rapidement',
        icon: Icons.restaurant_menu_outlined,
        builder: (_) => MenuScreen(eventId: eventId),
      ),
      _module(
        key: 'wallet',
        title: 'Crédits',
        subtitle: 'Solde et historique',
        icon: Icons.account_balance_wallet_outlined,
        builder: (_) => WalletScreen(eventId: eventId),
      ),
      _module(
        key: 'ticker',
        title: 'En direct',
        subtitle: 'Commandes, cadeaux et annonces',
        icon: Icons.show_chart,
        builder: (_) => const TickerScreen(),
      ),
      _module(
        key: 'polymarket_event',
        aliases: const ['polymarket'],
        title: 'Polymarket',
        subtitle: 'Pronostics de la soirée',
        icon: Icons.query_stats,
        builder: (_) => EventPolymarketScreen(eventId: eventId),
      ),
      _module(
        key: 'classement',
        title: 'Classement',
        subtitle: 'Le top de la soirée',
        icon: Icons.leaderboard_outlined,
        builder: (_) => EventRankingScreen(eventId: eventId),
      ),
      _module(
          key: 'hunt',
          title: 'Chasse au trésor',
          subtitle: 'Trouve les QR cachés',
          icon: Icons.map_outlined,
          builder: (_) => HuntScreen(eventId: eventId)),
      _module(
          key: 'battles',
          title: 'Battles',
          subtitle: 'Affonds en direct',
          icon: Icons.sports_mma_outlined,
          builder: (_) => BattlesScreen(eventId: eventId)),
      _module(
          key: 'music_vote',
          aliases: const ['music', 'vote'],
          title: 'Musique',
          subtitle: 'Vote pour les morceaux',
          icon: Icons.music_note_outlined,
          builder: (_) => MusicVoteScreen(eventId: eventId)),
      _module(
          key: 'safety',
          title: 'Safe Kit',
          subtitle: 'Binôme, nouvelles et alerte organisateur',
          icon: Icons.health_and_safety_outlined,
          builder: (_) => SafetyScreen(eventId: eventId)),
      _module(
          key: 'map',
          title: 'Carte',
          subtitle: 'Lieu, trajets & navettes',
          icon: Icons.map_outlined,
          builder: (_) => EventMapScreen(eventId: eventId)),
      _module(
        key: 'broadcast',
        title: 'Annonces',
        subtitle: 'Les nouvelles de l’organisateur',
        icon: Icons.campaign_outlined,
        builder: (_) => BroadcastScreen(eventId: eventId),
      ),
    ];

    final enabled =
        modules.where((module) => module.isEnabled(modulesOn)).toList();
    if (enabled.isEmpty) {
      return const [
        DaEmptyState(
          icon: Icons.nightlife_outlined,
          title: 'Rien d’activé pour cette soirée.',
          message: 'L’organisateur n’a pas encore ouvert de module.',
        ),
      ];
    }

    return enabled
        .map(
          (module) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DaCard(
              padding: const EdgeInsets.all(14),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: module.builder)),
              child: Row(
                children: [
                  Icon(module.icon, color: DaColors.gold),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(module.title,
                            style: DaText.cardTitle.copyWith(fontSize: 18)),
                        const SizedBox(height: 3),
                        Text(module.subtitle, style: DaText.meta),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: DaColors.textMuted),
                ],
              ),
            ),
          ),
        )
        .toList();
  }

  _HubModule _module({
    required String key,
    List<String> aliases = const [],
    required String title,
    required String subtitle,
    required IconData icon,
    required WidgetBuilder builder,
  }) {
    return _HubModule(
        key: key,
        aliases: aliases,
        title: title,
        subtitle: subtitle,
        icon: icon,
        builder: builder);
  }

}

class _Header extends StatelessWidget {
  const _Header({required this.state, this.lastUpdatedAt});

  final String state;
  final DateTime? lastUpdatedAt;

  @override
  Widget build(BuildContext context) {
    final running = state == 'RUNNING' || state == 'LIVE';
    final label = switch (state) {
      'RUNNING' || 'LIVE' => 'EN COURS',
      'SCHEDULED' || 'UPCOMING' => 'À VENIR',
      'PAUSED' => 'EN PAUSE',
      'MENU_ONLY' => 'MENU EN CONSULTATION',
      'DEGRADED' => 'RÉSEAU INSTABLE',
      'READ_ONLY' => 'LECTURE SEULE',
      'FROZEN' => 'GELÉE',
      'ENDED' => 'TERMINÉE',
      _ => state,
    };
    return Row(
      children: [
        if (running) DaLiveBadge(label: label) else DaTag(label: label),
        const SizedBox(width: 10),
        if (lastUpdatedAt != null)
          Text('Mis à jour à ${timeLabel(lastUpdatedAt!.toLocal())}',
              style: DaText.small),
      ],
    );
  }
}

class _HubModule {
  const _HubModule({
    required this.key,
    required this.aliases,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.builder,
  });

  final String key;
  final List<String> aliases;
  final String title;
  final String subtitle;
  final IconData icon;
  final WidgetBuilder builder;

  bool isEnabled(Map<String, bool> modules) {
    if (modules[key] == true) return true;
    for (final alias in aliases) {
      if (modules[alias] == true) return true;
    }
    return false;
  }
}
