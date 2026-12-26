import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/da.dart';
import '../../../shared/models/bar.dart';
import '../../../shared/widgets/public_media.dart';
import '../../../ui/da/da_widgets.dart';
import '../../bars/presentation/bars_providers.dart';
import '../../discovery/data/nearby_location_service.dart';
import '../../discovery/domain/discovery_models.dart';
import '../../discovery/presentation/discovery_providers.dart';
import '../../discovery/presentation/discovery_screen.dart';
import '../../profile/domain/profile_models.dart';
import '../domain/home_feed.dart';
import 'soirees_map.dart';

/// « AUTOUR DE MOI » : liste à gauche, carte interactive à droite.
///
/// Sans localisation, la liste montre toutes les soirées annoncées. Avec, elle
/// se limite au rayon demandé et affiche les distances.
class AroundMeSection extends ConsumerWidget {
  const AroundMeSection({
    super.key,
    required this.events,
    required this.followed,
    required this.nearbyQuery,
    required this.locating,
    required this.onLocate,
    required this.onSeeAll,
  });

  final List<DiscoveryEvent> events;
  final List<ProfileStructure> followed;
  final DiscoveryQuery? nearbyQuery;
  final bool locating;
  final VoidCallback onLocate;
  final VoidCallback onSeeAll;

  static const _height = 316.0;
  static const _maxRows = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = nearbyQuery;
    final nearby =
        query == null ? null : ref.watch(discoveryEventsProvider(query));
    final bars =
        ref.watch(barsFutureProvider).valueOrNull?.items ?? const <Bar>[];
    final position = query?.lat != null && query?.lng != null
        ? NearbyCoordinates(query!.lat!, query.lng!)
        : null;
    final now = DateTime.now();
    final mapEvents = events.where((event) => !isOver(event, now)).toList();
    final listed = sortAroundMe(
      nearby == null ? events : nearby.valueOrNull?.events ?? const [],
      followed: followed,
      now: now,
    );

    final Widget list;
    if (nearby != null && nearby.isLoading && !nearby.hasValue) {
      list = const Center(child: CircularProgressIndicator());
    } else if (nearby != null && nearby.hasError) {
      list = const _ListMessage(
        icon: Icons.location_off_outlined,
        text: 'Soirées proches indisponibles.',
      );
    } else if (listed.isEmpty) {
      list = _ListMessage(
        icon: Icons.nightlife_outlined,
        text: query == null
            ? 'Aucune soirée prévue.'
            : 'Aucune soirée à moins de 20 km.',
      );
    } else {
      final shown = listed.take(_maxRows).toList();
      list = Column(
        children: [
          for (var i = 0; i < shown.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            _AroundMeRow(
              event: shown[i],
              followed: followed.any((s) => isHostedBy(shown[i], s)),
            ),
          ],
        ],
      );
    }

    final listCard = Container(
      decoration: DaDecor.card(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              physics: const NeverScrollableScrollPhysics(),
              child: list is Column
                  ? list
                  : SizedBox(height: _height - 50, child: list),
            ),
          ),
          Material(
            color: DaColors.surfaceHigh,
            child: InkWell(
              onTap: query == null ? (locating ? null : onLocate) : onSeeAll,
              child: SizedBox(
                height: 44,
                child: Center(
                  child: Text(
                    query != null
                        ? 'Toutes les soirées'
                        : locating
                            ? 'Localisation…'
                            : 'Activer ma position',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DaText.meta.copyWith(
                      color: DaColors.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    final mapCard = Container(
      decoration: DaDecor.card(),
      clipBehavior: Clip.antiAlias,
      child: SoireesMap(
        events: mapEvents,
        bars: bars,
        position: position,
        compact: true,
      ),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DaSectionHeader(
            'AUTOUR DE MOI',
            actionLabel: 'Voir la carte',
            onAction: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => SoireesMapScreen(
                  events: mapEvents,
                  bars: bars,
                  position: position,
                ),
              ),
            ),
          ),
          SizedBox(
            height: _height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: listCard),
                const SizedBox(width: 10),
                Expanded(child: mapCard),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AroundMeRow extends StatelessWidget {
  const _AroundMeRow({required this.event, required this.followed});

  final DiscoveryEvent event;
  final bool followed;

  String get _when {
    String two(int value) => value.toString().padLeft(2, '0');
    final start = event.startsAt;
    final hour = '${two(start.hour)}:${two(start.minute)}';
    final now = DateTime.now();
    final today = start.year == now.year &&
        start.month == now.month &&
        start.day == now.day;
    return today ? hour : '${two(start.day)}/${two(start.month)} $hour';
  }

  String? get _distance {
    final km = event.distanceKm;
    if (km == null) return null;
    if (km < 1) return '${(km * 1000).round()} m';
    return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  }

  @override
  Widget build(BuildContext context) {
    final host = event.hostName ?? eventPlaceLabel(event);
    final distance = _distance;
    return Semantics(
      button: true,
      label: 'Voir le détail de ${event.name}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('around-me-${event.id}'),
          onTap: () => openEventDetail(context, event),
          child: SizedBox(
            height: 66,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 40,
                    child: PublicMedia(
                      imageUrl: event.imageUrl,
                      height: 40,
                      borderRadius: const BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DaText.meta.copyWith(
                            color: DaColors.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Row(
                          children: [
                            if (followed) ...[
                              const Icon(Icons.star_rounded,
                                  size: 13, color: DaColors.gold),
                              const SizedBox(width: 2),
                            ],
                            Expanded(
                              child: Text(
                                host,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DaText.small
                                    .copyWith(color: DaColors.textSoft),
                              ),
                            ),
                          ],
                        ),
                        Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: event.isLive ? 'EN COURS' : _when,
                                style: TextStyle(
                                  color: event.isLive
                                      ? DaColors.redBright
                                      : DaColors.textSoft,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              if (distance != null)
                                TextSpan(text: ' · $distance'),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DaText.small,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ListMessage extends StatelessWidget {
  const _ListMessage({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 30, color: DaColors.redBright),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: DaText.meta),
        ],
      ),
    );
  }
}
