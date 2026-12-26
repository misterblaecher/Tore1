import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../shared/widgets/public_media.dart';
import '../../../theme/da.dart';
import '../../../ui/app_design_system.dart';
import '../../../ui/da/da_widgets.dart';
import '../../events/presentation/create_event_wizard_screen.dart';
import '../../events/presentation/event_detail_screen.dart';
import '../../map_calendar/presentation/calendar_screen.dart';
import '../domain/discovery_models.dart';
import 'discovery_providers.dart';

/// Onglet « Soirées » (maquette UI soirées).
class DiscoveryScreen extends ConsumerStatefulWidget {
  const DiscoveryScreen({super.key, this.compactHome = false});

  /// Conservé pour compatibilité : l'accueil a désormais son propre écran.
  final bool compactHome;

  @override
  ConsumerState<DiscoveryScreen> createState() => _DiscoveryScreenState();
}

class _DiscoveryScreenState extends ConsumerState<DiscoveryScreen> {
  late final TextEditingController _searchController;
  Timer? _debounce;
  bool _locating = false;

  Future<void> _toggleNearby(bool selected) async {
    if (!selected) {
      final current = ref.read(discoveryQueryProvider);
      ref.read(discoveryQueryProvider.notifier).state =
          current.copyWith(clearNearby: true);
      return;
    }
    setState(() => _locating = true);
    try {
      final coords = await ref.read(nearbyLocationServiceProvider).locate();
      if (!mounted) return;
      if (coords == null) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Localisation indisponible. Toutes les soirées restent affichées.'),
        ));
        return;
      }
      final current = ref.read(discoveryQueryProvider);
      ref.read(discoveryQueryProvider.notifier).state = current.copyWith(
        clearCity: true,
        lat: coords.lat,
        lng: coords.lng,
        radius: 20,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'Position introuvable. Toutes les soirées restent affichées.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: ref.read(discoveryQueryProvider).search,
    );
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _updateSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final current = ref.read(discoveryQueryProvider);
      ref.read(discoveryQueryProvider.notifier).state =
          current.copyWith(search: value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(discoveryQueryProvider);
    final events = ref.watch(discoveryEventsProvider(query));

    return Scaffold(
      backgroundColor: DaColors.bg,
      body: RefreshIndicator(
        onRefresh: () async =>
            ref.refresh(discoveryEventsProvider(query).future),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            DaScreenTitle(
              'SOIRÉES',
              trailing: TextButton.icon(
                key: const ValueKey('calendar-entry'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CalendarScreen()),
                ),
                icon: const Icon(Icons.calendar_month_outlined, size: 20),
                label: const Text('Calendrier'),
              ),
            ),
            const SizedBox(height: 14),
            _StatusTabs(
              selected: query.status,
              onSelected: (status) => ref
                  .read(discoveryQueryProvider.notifier)
                  .state = query.copyWith(status: status),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _searchController,
              onChanged: _updateSearch,
              textInputAction: TextInputAction.search,
              decoration: const InputDecoration(
                hintText: 'Rechercher une soirée, un bar, une structure…',
                prefixIcon: Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilterChip(
                avatar: Icon(
                  Icons.near_me_outlined,
                  size: 18,
                  color: query.isNearby ? DaColors.redBright : DaColors.textSoft,
                ),
                label: Text(_locating
                    ? 'Localisation…'
                    : 'Autour de moi · 20 km'),
                selected: query.isNearby,
                onSelected: _locating ? null : _toggleNearby,
                side: BorderSide(
                  color: query.isNearby ? DaColors.red : DaColors.line,
                ),
              ),
            ),
            const SizedBox(height: 20),
            events.when(
              loading: () => const _DiscoveryLoading(),
              error: (error, _) => _DiscoveryError(
                message: ErrorMapper.message(error),
                onRetry: () => ref.invalidate(discoveryEventsProvider(query)),
              ),
              data: (result) {
                if (result.events.isEmpty) {
                  return const _DiscoveryEmpty();
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (result.fromCache) ...[
                      DiscoveryCacheNotice(lastSyncAt: result.lastSyncAt),
                      const SizedBox(height: 12),
                    ],
                    DaSectionHeader(
                      '${query.status.label.toUpperCase()} · ${result.events.length}',
                    ),
                    for (final event in result.events)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: DiscoveryEventCard(event: event),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            const _CreateEventBanner(),
          ],
        ),
      ),
    );
  }
}

/// Onglets texte soulignés en rouge : TOUT · LIVE · CE SOIR · À VENIR.
class _StatusTabs extends StatelessWidget {
  const _StatusTabs({required this.selected, required this.onSelected});

  final DiscoveryStatus selected;
  final ValueChanged<DiscoveryStatus> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final status in DiscoveryStatus.values)
            Padding(
              padding: const EdgeInsets.only(right: 22),
              child: InkWell(
                onTap: () => onSelected(status),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.label.toUpperCase(),
                      style: DaText.section.copyWith(
                        fontSize: 18,
                        color: status == selected
                            ? DaColors.redBright
                            : DaColors.textSoft,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      height: 3,
                      width: status == selected ? 34 : 0,
                      decoration: BoxDecoration(
                        color: DaColors.red,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CreateEventBanner extends StatelessWidget {
  const _CreateEventBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2A0710), DaColors.surface],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: DaColors.redDeep),
      ),
      child: Row(
        children: [
          const Icon(Icons.edit_calendar_outlined,
              color: DaColors.redBright, size: 34),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tu organises une soirée ?',
                    style: DaText.body.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                const Text('Crée-la en quelques étapes.', style: DaText.meta),
              ],
            ),
          ),
          const SizedBox(width: 10),
          DaButton.red(
            label: 'Créer',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) => const CreateEventWizardScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Cartes d'événement (partagées avec l'accueil)
// ---------------------------------------------------------------------------

void openEventDetail(BuildContext context, DiscoveryEvent event) {
  Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => EventDetailScreen(eventId: event.id)),
  );
}

String eventPlaceLabel(DiscoveryEvent event) {
  return [event.barName, event.venue, event.city]
      .whereType<String>()
      .where((value) => value.trim().isNotEmpty)
      .toSet()
      .join(' · ');
}

String eventPriceLabel(DiscoveryEvent event) {
  if (event.isFree) return 'Entrée gratuite';
  final euros = (event.entryPriceCents / 100).toStringAsFixed(2);
  return '${euros.replaceAll('.', ',')} €';
}

/// « 22:00 – 05:00 » aujourd'hui, sinon « sam. 12/05 · 22:00 – 05:00 ».
String eventTimeLabel(DiscoveryEvent event, {DateTime? now}) {
  String two(int value) => value.toString().padLeft(2, '0');
  const days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];
  final start = event.startsAt;
  final end = event.endsAt;
  final hours =
      '${two(start.hour)}:${two(start.minute)} – ${two(end.hour)}:${two(end.minute)}';
  final today = now ?? DateTime.now();
  final sameDay = start.year == today.year &&
      start.month == today.month &&
      start.day == today.day;
  if (sameDay || event.isLive) return hours;
  return '${days[start.weekday - 1]} ${two(start.day)}/${two(start.month)} · $hours';
}

/// Modules connus → (libellé, icône). Les modules inconnus sont ignorés.
List<(String, IconData)> eventModuleTags(DiscoveryEvent event, {int max = 2}) {
  const known = <String, (String, IconData)>{
    'polymarket': ('Picks', Icons.query_stats),
    'bets': ('Picks', Icons.query_stats),
    'hunt': ('Chasse', Icons.track_changes),
    'hunts': ('Chasse', Icons.track_changes),
    'music': ('Musique', Icons.music_note_outlined),
    'music_vote': ('Musique', Icons.music_note_outlined),
    'market': ('Shots Market', Icons.swap_vert),
    'menu_market': ('Shots Market', Icons.swap_vert),
    'menu': ('Menu', Icons.room_service_outlined),
    'orders': ('Commande', Icons.local_drink_outlined),
    'wallet': ('Crédits', Icons.account_balance_wallet_outlined),
    'battles': ('Battles', Icons.sports_kabaddi_outlined),
    'wifi': ('WiFi', Icons.wifi),
  };
  final seen = <String>{};
  final tags = <(String, IconData)>[];
  for (final module in event.modules) {
    final tag = known[module.toLowerCase()];
    if (tag == null || !seen.add(tag.$1)) continue;
    tags.add(tag);
    if (tags.length >= max) break;
  }
  return tags;
}

/// Carte liste de l'onglet Soirées : visuel à gauche, infos à droite.
class DiscoveryEventCard extends StatelessWidget {
  const DiscoveryEventCard({super.key, required this.event});

  final DiscoveryEvent event;

  @override
  Widget build(BuildContext context) {
    final place = eventPlaceLabel(event);
    final distance = event.distanceKm == null
        ? null
        : '${event.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km';
    final tags = eventModuleTags(event);
    return Semantics(
      button: true,
      label: 'Voir le détail de ${event.name}',
      child: Container(
        decoration: DaDecor.card(highlight: event.isLive),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('event-card-${event.id}'),
            onTap: () => openEventDetail(context, event),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 112,
                  height: 196,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PublicMedia(
                        imageUrl: event.imageUrl,
                        height: 196,
                        borderRadius: BorderRadius.zero,
                      ),
                      if (event.isLive)
                        const Positioned(
                            top: 8, left: 8, child: DaLiveBadge()),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (event.hostName != null)
                          Text(
                            event.hostName!.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DaText.label.copyWith(
                                color: DaColors.redBright, fontSize: 14),
                          ),
                        const SizedBox(height: 2),
                        Text(
                          event.name.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DaText.cardTitle.copyWith(fontSize: 20),
                        ),
                        const SizedBox(height: 8),
                        if (place.isNotEmpty || distance != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: DaMetaRow(
                              icon: Icons.place_outlined,
                              text: [place, distance]
                                  .whereType<String>()
                                  .where((v) => v.isNotEmpty)
                                  .join(' · '),
                            ),
                          ),
                        DaMetaRow(
                          icon: Icons.schedule,
                          text: eventTimeLabel(event),
                        ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final tag in tags)
                                DaTag(label: tag.$1, icon: tag.$2),
                            ],
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                eventPriceLabel(event),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DaText.meta.copyWith(
                                  color: DaColors.goldBright,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            DaButton.outlineGold(
                              label: 'Détails',
                              onPressed: () => openEventDetail(context, event),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Affiche verticale du carrousel « CE SOIR » de l'accueil.
class EventPosterCard extends StatelessWidget {
  const EventPosterCard({super.key, required this.event, this.width = 236});

  final DiscoveryEvent event;
  final double width;

  static const double height = 336;

  @override
  Widget build(BuildContext context) {
    final place = eventPlaceLabel(event);
    return Semantics(
      button: true,
      label: 'Voir le détail de ${event.name}',
      child: Container(
        width: width,
        height: height,
        decoration: DaDecor.card(highlight: event.isLive),
        clipBehavior: Clip.antiAlias,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('event-card-${event.id}'),
            onTap: () => openEventDetail(context, event),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 140,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      PublicMedia(
                        imageUrl: event.imageUrl,
                        height: 140,
                        borderRadius: BorderRadius.zero,
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0xCC131315)],
                            stops: [0.55, 1],
                          ),
                        ),
                      ),
                      if (event.isLive)
                        const Positioned(
                            top: 10, right: 10, child: DaLiveBadge()),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.name.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DaText.cardTitle,
                        ),
                        if (event.hostName != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            event.hostName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DaText.meta.copyWith(
                                color: DaColors.text,
                                fontWeight: FontWeight.w600),
                          ),
                        ],
                        const Spacer(),
                        if (place.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: DaMetaRow(
                                icon: Icons.place_outlined, text: place),
                          ),
                        DaMetaRow(
                            icon: Icons.schedule, text: eventTimeLabel(event)),
                        const SizedBox(height: 8),
                        DaTag(
                          label: eventPriceLabel(event),
                          icon: Icons.confirmation_number_outlined,
                          color: DaColors.goldBright,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Ligne compacte (listes « À venir » / « Autour de moi » de l'accueil).
class EventCompactTile extends StatelessWidget {
  const EventCompactTile({super.key, required this.event});

  final DiscoveryEvent event;

  @override
  Widget build(BuildContext context) {
    final place = eventPlaceLabel(event);
    final distance = event.distanceKm == null
        ? null
        : '${event.distanceKm!.toStringAsFixed(1).replaceAll('.', ',')} km';
    final subtitle = [place, distance]
        .whereType<String>()
        .where((v) => v.isNotEmpty)
        .join(' · ');
    return Semantics(
      button: true,
      label: 'Voir le détail de ${event.name}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('event-card-${event.id}'),
          onTap: () => openEventDetail(context, event),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 64,
                  height: 64,
                  child: PublicMedia(
                    imageUrl: event.imageUrl,
                    height: 64,
                    borderRadius: const BorderRadius.all(Radius.circular(10)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style:
                            DaText.body.copyWith(fontWeight: FontWeight.w700),
                      ),
                      if (event.hostName != null)
                        Text(event.hostName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: DaText.meta),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        DaMetaRow(
                          icon: Icons.place_outlined,
                          text: subtitle,
                          color: DaColors.textMuted,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (event.isLive)
                      const DaLiveBadge()
                    else
                      Text(
                        eventTimeLabel(event).split(' · ').first,
                        style: DaText.small.copyWith(color: DaColors.textSoft),
                      ),
                    const SizedBox(height: 6),
                    const Icon(Icons.chevron_right,
                        color: DaColors.textMuted, size: 20),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bandeau « données en cache ».
class DiscoveryCacheNotice extends StatelessWidget {
  const DiscoveryCacheNotice({super.key, required this.lastSyncAt});

  final DateTime lastSyncAt;

  @override
  Widget build(BuildContext context) {
    final local = lastSyncAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: DaColors.warning.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: DaColors.warning.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_outlined,
              size: 20, color: DaColors.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Données en cache · synchronisées à $time',
                style: DaText.meta.copyWith(color: DaColors.text)),
          ),
        ],
      ),
    );
  }
}

class _DiscoveryLoading extends StatelessWidget {
  const _DiscoveryLoading();

  @override
  Widget build(BuildContext context) => Column(
        children: [
          for (var i = 0; i < 3; i++)
            Container(
              height: 150,
              margin: const EdgeInsets.only(bottom: 12),
              decoration: DaDecor.card(),
            ),
        ],
      );
}

class _DiscoveryEmpty extends StatelessWidget {
  const _DiscoveryEmpty();

  @override
  Widget build(BuildContext context) => const DaEmptyState(
        icon: Icons.event_busy_outlined,
        title: 'Aucune soirée ne correspond à ces filtres.',
        message: 'Essaie un autre filtre ou scanne le QR d’une soirée.',
      );
}

class _DiscoveryError extends StatelessWidget {
  const _DiscoveryError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => DaEmptyState(
        icon: Icons.wifi_off_outlined,
        title: 'Impossible de charger les soirées.',
        message: message,
        action: ToreButton.secondary(
          label: 'Réessayer',
          icon: Icons.refresh,
          onPressed: onRetry,
        ),
      );
}
