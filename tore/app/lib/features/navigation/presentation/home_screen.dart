import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/providers.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/network_state_provider.dart';
import '../../../theme/da.dart';
import '../../../ui/app_design_system.dart';
import '../../../ui/da/da_widgets.dart';
import '../../community/presentation/community_screen.dart';
import '../../community/presentation/orga_detail_screen.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../discovery/presentation/discovery_providers.dart';
import '../../discovery/presentation/discovery_screen.dart';
import '../../home/domain/home_feed.dart';
import '../../home/presentation/around_me_section.dart';
import '../../home/presentation/home_providers.dart';
import '../../home/presentation/polymarket_section.dart';
import '../../profile/domain/profile_models.dart';
import '../../profile/presentation/profile_providers.dart';
import 'shell_tab_provider.dart';

/// Onglet « Accueil » (maquette UI HOME TORÈ).
///
/// Une seule requête de découverte alimente « Ce soir », « Autour de moi » et
/// la carte. Une requête de proximité n'est lancée que si l'utilisateur active
/// la localisation.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  static const _allQuery = DiscoveryQuery();

  DiscoveryQuery? _nearbyQuery;
  bool _locating = false;

  Future<void> _toggleNearby() async {
    if (_nearbyQuery != null) {
      setState(() => _nearbyQuery = null);
      return;
    }
    setState(() => _locating = true);
    try {
      final coords = await ref.read(nearbyLocationServiceProvider).locate();
      if (!mounted) return;
      if (coords == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Localisation indisponible pour le moment.'),
        ));
        return;
      }
      setState(() {
        _nearbyQuery = DiscoveryQuery(
          lat: coords.lat,
          lng: coords.lng,
          radius: 20,
        );
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Position introuvable pour le moment.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _openSoirees(DiscoveryStatus status) {
    final current = ref.read(discoveryQueryProvider);
    ref.read(discoveryQueryProvider.notifier).state =
        current.copyWith(status: status);
    ref.read(shellTabProvider.notifier).state = ShellTab.soirees;
  }

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(discoveryEventsProvider(_allQuery));
    final session = ref.watch(authSessionProvider);
    final followed = activeStructures(
      ref.watch(affiliationsProvider).valueOrNull ?? const [],
    );

    return Scaffold(
      backgroundColor: DaColors.bg,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(discoveryEventsProvider(_allQuery));
          if (_nearbyQuery != null) {
            ref.invalidate(discoveryEventsProvider(_nearbyQuery!));
          }
          ref.invalidate(liveMarketsProvider);
          if (session.isAuthed) {
            ref.invalidate(affiliationsProvider);
            ref.invalidate(creditBalanceProvider);
          }
          await ref.read(discoveryEventsProvider(_allQuery).future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(top: 4, bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _StatusStrip(
                nearbyActive: _nearbyQuery != null,
                locating: _locating,
                onTap: _locating ? null : _toggleNearby,
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  DaFilterPill(
                    label: 'Tout',
                    icon: Icons.celebration_outlined,
                    selected: true,
                    onTap: () => _openSoirees(DiscoveryStatus.all),
                  ),
                  const SizedBox(width: 8),
                  DaFilterPill(
                    label: 'Ce soir',
                    icon: Icons.nightlight_outlined,
                    selected: false,
                    onTap: () => _openSoirees(DiscoveryStatus.tonight),
                  ),
                  const SizedBox(width: 8),
                  DaFilterPill(
                    label: 'À venir',
                    icon: Icons.calendar_today_outlined,
                    selected: false,
                    onTap: () => _openSoirees(DiscoveryStatus.upcoming),
                  ),
                  const SizedBox(width: 8),
                  DaFilterPill(
                    label: 'Bars',
                    icon: Icons.local_bar_outlined,
                    selected: false,
                    onTap: () => ref.read(shellTabProvider.notifier).state =
                        ShellTab.bars,
                  ),
                  const SizedBox(width: 8),
                  DaFilterPill(
                    label: 'Structures',
                    icon: Icons.shield_outlined,
                    selected: false,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                          builder: (_) => const CommunityScreen()),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            events.when(
              loading: () => const _HomeLoading(),
              error: (error, _) => Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DaEmptyState(
                  icon: Icons.wifi_off_outlined,
                  title: 'Impossible de charger les soirées.',
                  message: ErrorMapper.message(error),
                  action: ToreButton.secondary(
                    label: 'Réessayer',
                    icon: Icons.refresh,
                    onPressed: () =>
                        ref.invalidate(discoveryEventsProvider(_allQuery)),
                  ),
                ),
              ),
              data: (result) => _TonightSection(
                result: result,
                onSeeTonight: () => _openSoirees(DiscoveryStatus.tonight),
              ),
            ),
            const SizedBox(height: 26),
            if (events.valueOrNull case final result?) ...[
              AroundMeSection(
                events: result.events,
                followed: followed,
                nearbyQuery: _nearbyQuery,
                locating: _locating,
                onLocate: _toggleNearby,
                onSeeAll: () => _openSoirees(DiscoveryStatus.all),
              ),
              const SizedBox(height: 26),
            ],
            if (session.isAuthed)
              _FollowedStructures(
                structures: followed,
                events: events.valueOrNull?.events ?? const [],
              )
            else
              const _DiscoverStructuresCard(),
            const SizedBox(height: 26),
            const HomePolymarketSection(),
          ],
        ),
      ),
    );
  }
}

/// Bandeau « Liège · En ligne » de la maquette (sans météo : pas de source).
class _StatusStrip extends ConsumerWidget {
  const _StatusStrip({
    required this.nearbyActive,
    required this.locating,
    required this.onTap,
  });

  final bool nearbyActive;
  final bool locating;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final network = ref.watch(networkStateProvider).state;
    final (Color dot, String label) = switch (network) {
      NetworkState.online => (DaColors.success, 'En ligne'),
      NetworkState.offline => (DaColors.redBright, 'Hors ligne'),
      _ => (DaColors.warning, 'Réseau instable'),
    };
    return DaCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Icon(
            nearbyActive ? Icons.my_location : Icons.place_outlined,
            size: 20,
            color: nearbyActive ? DaColors.redBright : DaColors.text,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              locating
                  ? 'Localisation…'
                  : nearbyActive
                      ? 'Autour de moi · 20 km'
                      : 'Liège · activer « autour de moi »',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DaText.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(label, style: DaText.meta),
        ],
      ),
    );
  }
}

class _TonightSection extends StatelessWidget {
  const _TonightSection({required this.result, required this.onSeeTonight});

  final DiscoveryResult result;
  final VoidCallback onSeeTonight;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final tonight =
        result.events.where((event) => isTonight(event, now)).toList()
          ..sort((a, b) {
            if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
            return a.startsAt.compareTo(b.startsAt);
          });

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.fromCache)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: DiscoveryCacheNotice(lastSyncAt: result.lastSyncAt),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DaSectionHeader(
            'CE SOIR',
            actionLabel: 'Voir tout',
            onAction: onSeeTonight,
          ),
        ),
        if (tonight.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: DaCard(
              child: Row(
                children: [
                  Icon(Icons.nightlife_outlined,
                      color: DaColors.redBright, size: 28),
                  SizedBox(width: 14),
                  Expanded(
                    child: Text('Aucune soirée annoncée ce soir.',
                        style: DaText.body),
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: EventPosterCard.height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: tonight.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, index) => EventPosterCard(event: tonight[index]),
            ),
          ),
      ],
    );
  }
}

/// « STRUCTURES QUE TU SUIS » : pages actives du compte connecté. La pastille
/// rouge signale une soirée ce soir ou en cours.
class _FollowedStructures extends StatelessWidget {
  const _FollowedStructures({required this.structures, required this.events});

  final List<ProfileStructure> structures;
  final List<DiscoveryEvent> events;

  @override
  Widget build(BuildContext context) {
    void openCommunity() => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CommunityScreen()),
        );
    final now = DateTime.now();
    final tonight = events.where((event) => isTonight(event, now)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DaSectionHeader(
            'STRUCTURES QUE TU SUIS',
            actionLabel: 'Voir tout',
            onAction: openCommunity,
          ),
        ),
        SizedBox(
          height: 118,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _StructureBubble(
                label: 'Découvrir',
                dashed: true,
                onTap: openCommunity,
              ),
              for (final structure in structures)
                _StructureBubble(
                  label: structure.name,
                  highlighted:
                      tonight.any((event) => isHostedBy(event, structure)),
                  onTap: structure.id > 0
                      ? () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) =>
                              OrgaDetailScreen(orgId: structure.id)))
                      : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StructureBubble extends StatelessWidget {
  const _StructureBubble({
    required this.label,
    required this.onTap,
    this.dashed = false,
    this.highlighted = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool dashed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 14),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              if (dashed)
                Container(
                  width: 66,
                  height: 66,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: DaColors.goldDeep, width: 1.5),
                  ),
                  child: const Icon(Icons.add, color: DaColors.gold, size: 30),
                )
              else
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    DaAvatar(
                        name: label, size: 66, ringColor: DaColors.goldDeep),
                    if (highlighted)
                      Positioned(
                        top: 0,
                        right: 0,
                        child: Container(
                          width: 16,
                          height: 16,
                          decoration: BoxDecoration(
                            color: DaColors.red,
                            shape: BoxShape.circle,
                            border: Border.all(color: DaColors.bg, width: 2),
                          ),
                        ),
                      ),
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: DaText.small.copyWith(color: DaColors.textSoft),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DiscoverStructuresCard extends StatelessWidget {
  const _DiscoverStructuresCard();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: DaCard(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CommunityScreen()),
        ),
        child: Row(
          children: [
            const Icon(Icons.shield_outlined, color: DaColors.gold, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cercles, ordres et comités',
                      style: DaText.body.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  const Text('Découvre les structures de la guindaille.',
                      style: DaText.meta),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: DaColors.textMuted),
          ],
        ),
      ),
    );
  }
}

class _HomeLoading extends StatelessWidget {
  const _HomeLoading();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: EventPosterCard.height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (var i = 0; i < 2; i++)
            Container(
              width: 236,
              margin: const EdgeInsets.only(right: 12),
              decoration: DaDecor.card(),
            ),
        ],
      ),
    );
  }
}
