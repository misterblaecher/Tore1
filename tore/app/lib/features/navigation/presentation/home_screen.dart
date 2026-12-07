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
import '../../profile/domain/profile_models.dart';
import '../../profile/presentation/profile_providers.dart';
import 'shell_tab_provider.dart';

/// Onglet « Accueil » (maquette UI HOME TORÈ).
///
/// Une seule requête de découverte (toutes les soirées), répartie côté
/// client entre « Ce soir » et « À venir » : aucune soirée n'apparaît deux
/// fois. « Autour de moi » ne lance une requête que si l'utilisateur
/// active la localisation.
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

    return Scaffold(
      backgroundColor: DaColors.bg,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(discoveryEventsProvider(_allQuery));
          if (_nearbyQuery != null) {
            ref.invalidate(discoveryEventsProvider(_nearbyQuery!));
          }
          if (session.isAuthed) ref.invalidate(affiliationsProvider);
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
            if (_nearbyQuery != null) ...[
              _NearbySection(query: _nearbyQuery!),
              const SizedBox(height: 22),
            ],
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
              data: (result) => _HomeEvents(
                result: result,
                onSeeTonight: () => _openSoirees(DiscoveryStatus.tonight),
                onSeeUpcoming: () => _openSoirees(DiscoveryStatus.upcoming),
              ),
            ),
            const SizedBox(height: 26),
            if (session.isAuthed)
              const _FollowedStructures()
            else
              const _DiscoverStructuresCard(),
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

class _HomeEvents extends StatelessWidget {
  const _HomeEvents({
    required this.result,
    required this.onSeeTonight,
    required this.onSeeUpcoming,
  });

  final DiscoveryResult result;
  final VoidCallback onSeeTonight;
  final VoidCallback onSeeUpcoming;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final cutoff = DateTime(now.year, now.month, now.day + 1, 6);
    final tonight = <DiscoveryEvent>[];
    final upcoming = <DiscoveryEvent>[];
    for (final event in result.events) {
      if (event.endsAt.isBefore(now) && !event.isLive) continue;
      if (event.isLive || event.startsAt.isBefore(cutoff)) {
        tonight.add(event);
      } else {
        upcoming.add(event);
      }
    }
    tonight.sort((a, b) {
      if (a.isLive != b.isLive) return a.isLive ? -1 : 1;
      return a.startsAt.compareTo(b.startsAt);
    });
    upcoming.sort((a, b) => a.startsAt.compareTo(b.startsAt));

    if (tonight.isEmpty && upcoming.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 16),
        child: DaEmptyState(
          icon: Icons.nightlife_outlined,
          title: 'Aucune soirée annoncée pour le moment.',
          message: 'Reviens plus tard ou scanne le QR d’une soirée.',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (result.fromCache)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: DiscoveryCacheNotice(lastSyncAt: result.lastSyncAt),
          ),
        if (tonight.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DaSectionHeader(
              'CE SOIR',
              actionLabel: 'Voir tout',
              onAction: onSeeTonight,
            ),
          ),
          SizedBox(
            height: EventPosterCard.height,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: tonight.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, index) =>
                  EventPosterCard(event: tonight[index]),
            ),
          ),
          const SizedBox(height: 26),
        ],
        if (upcoming.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DaSectionHeader(
                  'À VENIR',
                  actionLabel: 'Voir tout',
                  onAction: onSeeUpcoming,
                ),
                _TileList(events: upcoming.take(5).toList()),
              ],
            ),
          ),
      ],
    );
  }
}

/// Liste de lignes compactes dans une seule carte, séparées par un filet.
class _TileList extends StatelessWidget {
  const _TileList({required this.events});

  final List<DiscoveryEvent> events;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: DaDecor.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
            EventCompactTile(event: events[i]),
          ],
        ],
      ),
    );
  }
}

class _NearbySection extends ConsumerWidget {
  const _NearbySection({required this.query});

  final DiscoveryQuery query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nearby = ref.watch(discoveryEventsProvider(query));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DaSectionHeader('AUTOUR DE MOI'),
          nearby.when(
            loading: () => Container(height: 90, decoration: DaDecor.card()),
            error: (_, __) => const DaEmptyState(
              icon: Icons.location_off_outlined,
              title: 'Soirées proches indisponibles.',
            ),
            data: (result) {
              final items = result.events.toList()
                ..sort((a, b) => (a.distanceKm ?? 999)
                    .compareTo(b.distanceKm ?? 999));
              if (items.isEmpty) {
                return const DaEmptyState(
                  icon: Icons.location_searching,
                  title: 'Aucune soirée dans un rayon de 20 km.',
                );
              }
              return _NearbyList(events: items.take(4).toList());
            },
          ),
        ],
      ),
    );
  }
}

class _NearbyList extends StatelessWidget {
  const _NearbyList({required this.events});

  final List<DiscoveryEvent> events;

  @override
  Widget build(BuildContext context) {
    // Lignes sans clé `event-card-*` : la même soirée peut aussi figurer
    // plus bas dans « Ce soir » / « À venir ».
    return Container(
      decoration: DaDecor.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < events.length; i++) ...[
            if (i > 0) const Divider(height: 1, indent: 12, endIndent: 12),
            ListTile(
              onTap: () => openEventDetail(context, events[i]),
              title: Text(
                events[i].name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: DaText.body.copyWith(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                [
                  eventPlaceLabel(events[i]),
                  if (events[i].distanceKm != null)
                    '${events[i].distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km',
                ].where((v) => v.isNotEmpty).join(' · '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: events[i].isLive
                  ? const DaLiveBadge()
                  : Text(eventTimeLabel(events[i]).split(' · ').first,
                      style: DaText.small),
            ),
          ],
        ],
      ),
    );
  }
}

/// « STRUCTURES QUE TU SUIS » : affiliations du compte connecté.
class _FollowedStructures extends ConsumerWidget {
  const _FollowedStructures();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final affiliations = ref.watch(affiliationsProvider);
    final items = affiliations.valueOrNull ?? const <Affiliation>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: DaSectionHeader(
            'MES STRUCTURES',
            actionLabel: 'Explorer',
            onAction: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const CommunityScreen()),
            ),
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
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CommunityScreen()),
                ),
              ),
              for (final item in items)
                if (item.status.toUpperCase() == 'ACTIVE')
                  _StructureBubble(
                    label: item.structure.name,
                    onTap: item.structure.id > 0
                        ? () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                OrgaDetailScreen(orgId: item.structure.id)))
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
  });

  final String label;
  final VoidCallback? onTap;
  final bool dashed;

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
                DaAvatar(name: label, size: 66, ringColor: DaColors.goldDeep),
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
