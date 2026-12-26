import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../api.dart';
import '../../../state.dart';
import '../../../shared/utils/api_date.dart';
import '../../../shared/utils/date_labels.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';

final eventRankingProvider =
    FutureProvider.family<EventRankingFetchResult, int>((ref, eventId) async {
  final api = ref.watch(apiProvider);
  return api.eventRankingWithCacheStatus(eventId);
});

class EventRankingScreen extends ConsumerWidget {
  const EventRankingScreen({super.key, required this.eventId});

  final int eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rankingAsync = ref.watch(eventRankingProvider(eventId));
    return Scaffold(
      appBar: AppBar(title: const Text('Classement')),
      body: rankingAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DaEmptyState(
              icon: Icons.wifi_off_outlined,
              title: 'Classement indisponible.',
              message: 'Vérifie ta connexion et réessaie.',
              action: DaButton.outlineGold(
                label: 'Réessayer',
                icon: Icons.refresh,
                onPressed: () => ref.invalidate(eventRankingProvider(eventId)),
              ),
            ),
          ],
        ),
        data: (result) => RefreshIndicator(
          onRefresh: () => ref.refresh(eventRankingProvider(eventId).future),
          child: _RankingBody(result: result),
        ),
      ),
    );
  }
}

List<Map<String, dynamic>> _rows(Object? raw) => (raw as List? ?? const [])
    .whereType<Map>()
    .map((row) => Map<String, dynamic>.from(row))
    .toList(growable: false);

class _RankingBody extends StatelessWidget {
  const _RankingBody({required this.result});

  final EventRankingFetchResult result;

  @override
  Widget build(BuildContext context) {
    final payload = result.payload;
    final top3 = _rows(payload['top3']);
    final topRanks = top3.map((row) => row['rank']).toSet();
    // Le backend renvoie aussi le podium dans la liste complète.
    final list = _rows(payload['list'])
        .where((row) => !topRanks.contains(row['rank']))
        .toList(growable: false);
    final me = payload['me'] is Map
        ? Map<String, dynamic>.from(payload['me'] as Map)
        : null;
    final meRank = (me?['rank'] as num?)?.toInt();
    final updatedAt = parseApiDate(payload['updatedAt']);
    final rulesText = (payload['rulesText'] ?? '').toString();
    final visibleRanks = [...top3, ...list].map((row) => row['rank']).toSet();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Text(
          [
            if (result.fromCache) 'Hors ligne : dernier classement enregistré',
            if (updatedAt != null) 'Mis à jour à ${timeLabel(updatedAt)}',
          ].join(' · '),
          style: DaText.small,
        ),
        const SizedBox(height: 12),
        if (top3.isEmpty && list.isEmpty)
          const DaEmptyState(
            icon: Icons.emoji_events_outlined,
            title: 'Personne au classement pour l’instant.',
            message: 'Le premier à participer prend la tête.',
          ),
        for (final row in top3)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _TopCard(entry: row, isMe: _isMe(row, meRank)),
          ),
        if (list.isNotEmpty) const SizedBox(height: 6),
        for (final row in list) _RankLine(entry: row, isMe: _isMe(row, meRank)),
        if (me != null && meRank != null && !visibleRanks.contains(meRank)) ...[
          const SizedBox(height: 14),
          const DaSectionHeader('MA PLACE'),
          _RankLine(entry: {'displayName': 'Moi', ...me}, isMe: true),
        ],
        const SizedBox(height: 8),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Règles du classement'),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(rulesText, style: DaText.meta),
              ),
            ),
          ],
        ),
      ],
    );
  }

  bool _isMe(Map<String, dynamic> row, int? meRank) =>
      meRank != null && row['rank'] == meRank;
}

/// Le backend masque les comptes privés en « Anonymous-1a2b3c ».
String _displayName(Map<String, dynamic> entry) =>
    (entry['displayName'] ?? 'Participant')
        .toString()
        .replaceFirst('Anonymous-', 'Anonyme ');

String _statsText(Map<String, dynamic> entry) {
  final stats = entry['stats'] is Map
      ? Map<String, dynamic>.from(entry['stats'] as Map)
      : const <String, dynamic>{};
  return [
    for (final (key, one, many) in const [
      ('orders', 'commande', 'commandes'),
      ('spentTickets', 'crédit dépensé', 'crédits dépensés'),
      ('giftsSent', 'cadeau', 'cadeaux'),
      ('bets', 'Pick', 'Picks'),
    ])
      if (((stats[key] as num?) ?? 0) > 0)
        '${stats[key]} ${stats[key] == 1 ? one : many}',
  ].join(' · ');
}

class _TopCard extends StatelessWidget {
  const _TopCard({required this.entry, required this.isMe});

  final Map<String, dynamic> entry;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final rank = (entry['rank'] as num?)?.toInt() ?? 0;
    final name = _displayName(entry);
    final color = switch (rank) {
      1 => DaColors.goldBright,
      2 => const Color(0xFFC9CDD3),
      _ => const Color(0xFFC98A56),
    };
    final stats = _statsText(entry);
    return DaCard(
      highlight: rank == 1 || isMe,
      child: Row(
        children: [
          Icon(Icons.emoji_events, color: color, size: rank == 1 ? 34 : 28),
          const SizedBox(width: 12),
          DaAvatar(name: name, size: rank == 1 ? 52 : 44, ringColor: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DaText.cardTitle),
                if (stats.isNotEmpty) Text(stats, style: DaText.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text('${entry['score'] ?? 0}',
              style: DaText.metric.copyWith(color: color)),
        ],
      ),
    );
  }
}

class _RankLine extends StatelessWidget {
  const _RankLine({required this.entry, required this.isMe});

  final Map<String, dynamic> entry;
  final bool isMe;

  @override
  Widget build(BuildContext context) {
    final stats = _statsText(entry);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: DaDecor.card(highlight: isMe, radius: 12),
      child: Row(
        children: [
          SizedBox(
            width: 34,
            child: Text('${entry['rank'] ?? '–'}', style: DaText.label),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_displayName(entry),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DaText.body.copyWith(fontWeight: FontWeight.w600)),
                if (stats.isNotEmpty) Text(stats, style: DaText.small),
              ],
            ),
          ),
          Text('${entry['score'] ?? 0}',
              style: DaText.body.copyWith(fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
