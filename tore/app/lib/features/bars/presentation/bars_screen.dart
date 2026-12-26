import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_context/app_context.dart';
import '../../../core/network/error_mapper.dart';
import '../../../shared/models/bar.dart';
import '../../../shared/widgets/public_media.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import 'bar_detail_screen.dart';
import 'bar_labels.dart';
import 'bars_providers.dart';

/// Onglet « Bars » : grille de cartes compactes (roadmap UI USER, § 4).
class BarsScreen extends ConsumerWidget {
  const BarsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final barsAsync = ref.watch(barsFutureProvider);
    // La carte grandit avec la taille de texte du téléphone.
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final grid = SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 240,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      mainAxisExtent: 96 + 86 * textScale,
    );

    return Scaffold(
      backgroundColor: DaColors.bg,
      body: RefreshIndicator(
        onRefresh: () async => ref.refresh(barsFutureProvider.future),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 16),
              sliver: SliverToBoxAdapter(
                child: Text('BARS', style: DaText.screenTitle),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
              sliver: barsAsync.when(
                loading: () => SliverGrid.builder(
                  gridDelegate: grid,
                  itemCount: 6,
                  itemBuilder: (_, __) => const _BarSkeleton(),
                ),
                error: (error, _) => SliverToBoxAdapter(
                  child: DaEmptyState(
                    icon: Icons.wifi_off_outlined,
                    title: 'Impossible de charger les bars.',
                    message: ErrorMapper.message(error),
                    action: DaButton.outlineGold(
                      label: 'Réessayer',
                      icon: Icons.refresh,
                      onPressed: () => ref.invalidate(barsFutureProvider),
                    ),
                  ),
                ),
                data: (result) {
                  final bars = result.items;
                  if (bars.isEmpty) {
                    return const SliverToBoxAdapter(
                      child: DaEmptyState(
                        icon: Icons.local_bar_outlined,
                        title: 'Aucun bar disponible.',
                      ),
                    );
                  }
                  return SliverMainAxisGroup(
                    slivers: [
                      if (result.fromCache)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.only(bottom: 12),
                            child: DaTag(
                              icon: Icons.cloud_off_outlined,
                              label: 'Hors ligne : liste enregistrée',
                            ),
                          ),
                        ),
                      SliverGrid.builder(
                        gridDelegate: grid,
                        itemCount: bars.length,
                        itemBuilder: (_, index) => BarCard(bar: bars[index]),
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BarSkeleton extends StatelessWidget {
  const _BarSkeleton();

  @override
  Widget build(BuildContext context) => Container(
        decoration: DaDecor.card(),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Expanded(
              child: SizedBox(
                width: double.infinity,
                child: ColoredBox(color: DaColors.surfaceHigh),
              ),
            ),
            for (final width in const [110.0, 70.0])
              Container(
                width: width,
                height: 12,
                margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                decoration: BoxDecoration(
                  color: DaColors.surfaceHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            const SizedBox(height: 16),
          ],
        ),
      );
}

class BarCard extends ConsumerWidget {
  const BarCard({super.key, required this.bar});

  final Bar bar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final meta = [bar.distanceLabel, bar.district ?? bar.city, bar.style]
        .whereType<String>()
        .where((value) => value.trim().isNotEmpty)
        .join(' · ');
    final icons = bar.modules
        .map(barModuleIcon)
        .whereType<IconData>()
        .toSet()
        .take(5)
        .toList();

    final card = Container(
      decoration: DaDecor.card(highlight: bar.isLive),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: bar.isClosed
              ? null
              : () {
                  ref
                      .read(appContextProvider.notifier)
                      .setBar(barId: bar.id, barName: bar.name);
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BarDetailScreen(barId: bar.id),
                    ),
                  );
                },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (_, box) => PublicMedia(
                          imageUrl: bar.bannerUrl,
                          height: box.maxHeight,
                          icon: Icons.local_bar_outlined,
                          borderRadius: BorderRadius.zero,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      top: 8,
                      right: 8,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: _StatusBadge(bar: bar),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bar.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DaText.cardTitle.copyWith(fontSize: 18),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DaText.small,
                    ),
                    if (icons.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Row(
                        children: [
                          for (final icon in icons)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child:
                                  Icon(icon, size: 15, color: DaColors.gold),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return Semantics(
      button: true,
      enabled: !bar.isClosed,
      child: bar.isClosed ? Opacity(opacity: 0.45, child: card) : card,
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.bar});

  final Bar bar;

  @override
  Widget build(BuildContext context) {
    final planned = bar.status?.toUpperCase() == 'OPEN';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bar.isLive
            ? DaColors.red
            : DaColors.bg.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        barStatusLabel(bar.status),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: DaText.label.copyWith(
          fontSize: 11.5,
          color: bar.isLive
              ? Colors.white
              : planned
                  ? DaColors.goldBright
                  : DaColors.textSoft,
        ),
      ),
    );
  }
}
