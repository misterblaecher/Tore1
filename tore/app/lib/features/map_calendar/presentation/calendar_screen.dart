import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../shared/utils/api_date.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../shared/utils/event_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../events/presentation/event_detail_screen.dart';
import '../../events/presentation/event_interest_card.dart';
import 'map_calendar_providers.dart';

/// Recherche dans le nom, le lieu, l'organisateur et le type de soirée.
bool calendarItemMatches(Map<String, dynamic> item, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return ['name', 'venue', 'barName', 'hostName', 'eventType'].any(
      (key) => (item[key] ?? '').toString().toLowerCase().contains(needle));
}

/// Calendrier guindaille : soirées publiques et soirées sauvegardées.
class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  /// null : « Mes sauvegardes ».
  CalendarRange? _range = CalendarRange.week;
  String _query = '';
  String? _type;

  static const _labels = {
    CalendarRange.today: 'Aujourd’hui',
    CalendarRange.week: '7 jours',
    CalendarRange.month: '1 mois',
  };

  void _reload() {
    final range = _range;
    if (range == null) {
      ref.invalidate(savedEventsProvider);
    } else {
      ref.invalidate(calendarEventsProvider(range));
    }
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final items = range == null
        ? ref.watch(savedEventsProvider)
        : ref
            .watch(calendarEventsProvider(range))
            .whenData((result) => result.items);
    final cached = range != null &&
        ref.watch(calendarEventsProvider(range)).valueOrNull?.fromCache == true;
    final all = items.valueOrNull ?? const <Map<String, dynamic>>[];
    final types = all
        .map((item) => (item['eventType'] ?? '').toString())
        .where((type) => type.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    final type = types.contains(_type) ? _type : null;
    final shown = all
        .where((item) =>
            calendarItemMatches(item, _query) &&
            (type == null || item['eventType'] == type))
        .toList(growable: false);

    return Scaffold(
      appBar: AppBar(title: const Text('Calendrier guindaille')),
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final entry in _labels.entries)
                  DaFilterPill(
                    label: entry.value,
                    selected: range == entry.key,
                    onTap: () => setState(() => _range = entry.key),
                  ),
                DaFilterPill(
                  label: 'Mes sauvegardes',
                  selected: range == null,
                  onTap: () => setState(() => _range = null),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Bar, structure, nom de soirée…',
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
            if (types.length > 1) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in types)
                    DaFilterPill(
                      label: eventTypeLabel(value) ?? value,
                      selected: value == type,
                      onTap: () =>
                          setState(() => _type = value == type ? null : value),
                    ),
                ],
              ),
            ],
            if (cached) ...[
              const SizedBox(height: 12),
              const Text('Hors ligne : calendrier enregistré',
                  style: DaText.small),
            ],
            const SizedBox(height: 16),
            if (items.isLoading && all.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 60),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (items.hasError && all.isEmpty)
              DaEmptyState(
                icon: Icons.cloud_off_outlined,
                title: 'Calendrier indisponible.',
                message: ErrorMapper.message(items.error!),
                action: DaButton.outlineGold(
                  label: 'Réessayer',
                  icon: Icons.refresh,
                  onPressed: _reload,
                ),
              )
            else if (shown.isEmpty)
              DaEmptyState(
                icon: range == null
                    ? Icons.bookmark_border
                    : Icons.event_busy_outlined,
                title: range == null
                    ? 'Aucune soirée sauvegardée.'
                    : 'Aucune soirée trouvée.',
                message: range == null
                    ? 'Ouvre une soirée et touche « Ça m’intéresse ».'
                    : 'Essaie une autre période ou une autre recherche.',
              )
            else
              for (final item in shown) _CalendarCard(item: item),
          ],
        ),
      ),
    );
  }
}

class _CalendarCard extends ConsumerWidget {
  const _CalendarCard({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventId = (item['id'] as num).toInt();
    final start = parseApiDate(item['startAt']);
    final place = [item['hostName'], item['barName'] ?? item['venue']]
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .toSet()
        .join(' · ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DaCard(
        padding: const EdgeInsets.all(14),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => EventDetailScreen(eventId: eventId))),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (item['status'] == 'LIVE')
                    const Padding(
                      padding: EdgeInsets.only(bottom: 6),
                      child: DaLiveBadge(),
                    )
                  else if (start != null)
                    Text(dayTimeLabel(start),
                        style: DaText.meta.copyWith(color: DaColors.gold)),
                  Text((item['name'] ?? '').toString(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DaText.cardTitle.copyWith(fontSize: 18)),
                  if (place.isNotEmpty) Text(place, style: DaText.meta),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Ajouter à mon agenda',
              onPressed: () => addToCalendar(context, ref, eventId),
              icon: const Icon(Icons.event_available_outlined,
                  color: DaColors.gold),
            ),
          ],
        ),
      ),
    );
  }
}
