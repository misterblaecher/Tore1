import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/error_mapper.dart';
import '../../product_api.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';

final rewardsProvider = FutureProvider.autoDispose<Json>(
    (ref) => ref.watch(productApiProvider).rewards());

final perksProvider = FutureProvider.autoDispose<List<Json>>(
    (ref) => ref.watch(productApiProvider).perks());

const _badgeIcons = {
  'first_night': Icons.nightlife,
  'regular': Icons.repeat,
  'pillar': Icons.account_balance,
  'explorer': Icons.explore_outlined,
  'oracle': Icons.query_stats,
  'hunter': Icons.travel_explore,
  'fighter': Icons.sports_mma,
  'dj': Icons.headphones,
  'guardian': Icons.shield_outlined,
};

/// XP, badges et avantages : visibles par la personne seulement.
class RewardsScreen extends ConsumerWidget {
  const RewardsScreen({super.key});

  Future<void> _claim(BuildContext context, WidgetRef ref, Json perk) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final code = await ref
          .read(productApiProvider)
          .claimPerk((perk['id'] as num).toInt());
      ref.invalidate(perksProvider);
      if (!context.mounted) return;
      await _showCode(context, perk['title'].toString(), code);
    } catch (error) {
      if (messenger.mounted) {
        messenger
            .showSnackBar(SnackBar(content: Text(ErrorMapper.message(error))));
      }
    }
  }

  Future<void> _showCode(BuildContext context, String title, String code) =>
      showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Montre ce code sur place. Il sert une seule fois.'),
              const SizedBox(height: 16),
              SelectableText(code,
                  style: DaText.metric
                      .copyWith(fontSize: 32, color: DaColors.goldBright)),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Clipboard.setData(ClipboardData(text: code)),
              child: const Text('Copier'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rewards = ref.watch(rewardsProvider);
    final perks = ref.watch(perksProvider).valueOrNull ?? const <Json>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Mes récompenses')),
      body: rewards.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DaEmptyState(
              icon: Icons.wifi_off_outlined,
              title: 'Récompenses indisponibles.',
              message: ErrorMapper.message(error),
              action: DaButton.outlineGold(
                label: 'Réessayer',
                icon: Icons.refresh,
                onPressed: () => ref.invalidate(rewardsProvider),
              ),
            ),
          ],
        ),
        data: (data) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(perksProvider);
            ref.invalidate(rewardsProvider);
            await ref.read(rewardsProvider.future);
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              LevelCard(data: data),
              const SizedBox(height: 24),
              const DaSectionHeader('AVANTAGES'),
              if (perks.isEmpty)
                const DaCard(
                  child: Text(
                      'Les bars et structures n’en proposent pas encore.'),
                ),
              for (final perk in perks)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _PerkCard(
                    perk: perk,
                    onClaim: () => _claim(context, ref, perk),
                    onShow: (code) =>
                        _showCode(context, perk['title'].toString(), code),
                  ),
                ),
              const SizedBox(height: 24),
              const DaSectionHeader('BADGES'),
              for (final badge in jsonList(data['badges']))
                _BadgeLine(badge: badge),
              const SizedBox(height: 24),
              const DaSectionHeader('D’OÙ VIENT MON XP'),
              DaCard(
                child: Column(
                  children: [
                    for (final row in jsonList(data['breakdown']))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Expanded(
                                child: Text(row['label'].toString(),
                                    style: DaText.meta)),
                            Text('${row['count']}', style: DaText.meta),
                            SizedBox(
                              width: 72,
                              child: Text('+${row['xp']} XP',
                                  textAlign: TextAlign.end,
                                  style: DaText.body),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'Les boissons et les commandes ne donnent aucun point.',
                style: DaText.small,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LevelCard extends StatelessWidget {
  const LevelCard({super.key, required this.data});

  final Json data;

  @override
  Widget build(BuildContext context) {
    final xp = (data['xp'] as num?)?.toInt() ?? 0;
    final floor = (data['levelFloor'] as num?)?.toInt() ?? 0;
    final next = (data['nextLevelXp'] as num?)?.toInt() ?? 1;
    final progress =
        next <= floor ? 0.0 : ((xp - floor) / (next - floor)).clamp(0.0, 1.0);
    return DaCard(
      highlight: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('Niveau ${data['level'] ?? 1}',
                      style:
                          DaText.metric.copyWith(color: DaColors.goldBright)),
                ),
              ),
              const SizedBox(width: 12),
              Text('$xp XP', style: DaText.cardTitle),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress.toDouble(),
              minHeight: 10,
              color: DaColors.gold,
              backgroundColor: DaColors.surfaceHigh,
            ),
          ),
          const SizedBox(height: 8),
          Text('Encore ${next - xp} XP avant le niveau suivant',
              style: DaText.small),
        ],
      ),
    );
  }
}

class _PerkCard extends StatelessWidget {
  const _PerkCard({
    required this.perk,
    required this.onClaim,
    required this.onShow,
  });

  final Json perk;
  final VoidCallback onClaim;
  final ValueChanged<String> onShow;

  @override
  Widget build(BuildContext context) {
    final claim = perk['claim'] is Map ? perk['claim'] as Map : null;
    final unlocked = perk['unlocked'] == true;
    final remaining = (perk['remaining'] as num?)?.toInt();
    final (String label, VoidCallback? action) = claim != null
        ? claim['used'] == true
            ? ('Déjà utilisé', null)
            : ('Voir mon code', () => onShow(claim['code'].toString()))
        : !unlocked
            ? ('Niveau ${perk['minLevel']} requis', null)
            : remaining == 0
                ? ('Épuisé', null)
                : ('Obtenir', onClaim);
    return DaCard(
      highlight: unlocked && action != null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(perk['title'].toString(), style: DaText.cardTitle),
          Text(
            [
              if (perk['offeredBy'] != null) perk['offeredBy'].toString(),
              if (remaining != null) '$remaining restants',
            ].join(' · '),
            style: DaText.small,
          ),
          if ((perk['description'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(perk['description'].toString(), style: DaText.meta),
          ],
          const SizedBox(height: 12),
          action == null
              ? DaTag(label: label)
              : DaButton.outlineGold(label: label, onPressed: action),
        ],
      ),
    );
  }
}

class _BadgeLine extends StatelessWidget {
  const _BadgeLine({required this.badge});

  final Json badge;

  @override
  Widget build(BuildContext context) {
    final earned = badge['earned'] == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DaCard(
        highlight: earned,
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(_badgeIcons[badge['code']] ?? Icons.star_outline,
                size: 28,
                color: earned ? DaColors.goldBright : DaColors.textMuted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(badge['label'].toString(),
                      style:
                          DaText.body.copyWith(fontWeight: FontWeight.w700)),
                  Text(badge['description'].toString(), style: DaText.small),
                ],
              ),
            ),
            earned
                ? const Icon(Icons.check_circle, color: DaColors.success)
                : Text('${badge['progress']}/${badge['target']}',
                    style: DaText.meta),
          ],
        ),
      ),
    );
  }
}
