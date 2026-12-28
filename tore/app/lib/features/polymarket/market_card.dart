import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/providers.dart';
import '../../shared/widgets/require_auth_sheet.dart';
import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';
import 'market_detail_screen.dart';
import 'polymarket_models.dart';

/// Ouvre la fiche d'un marché (compte requis).
void openMarket(BuildContext context, WidgetRef ref, MarketLite market,
    {int? eventId}) {
  if (!ref.read(authSessionProvider).isAuthed) {
    RequireAuthSheet.show(
      context,
      message: 'Connecte-toi pour voir ce marché et faire un Pick.',
    );
    return;
  }
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => MarketDetailScreen(
        marketId: market.id,
        eventId: market.eventId ?? eventId,
      ),
    ),
  );
}

/// Carte d'un marché : question, part de OUI / NON, crédits engagés.
class MarketCard extends ConsumerWidget {
  const MarketCard({super.key, required this.market, this.eventId});

  final MarketLite market;

  /// Soirée dont le hub affiche ce marché (null pour un marché global).
  final int? eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final yes = market.yesPct.clamp(0.0, 1.0).toDouble();
    final yesLabel = (yes * 100).round();
    final live = market.status.toLowerCase() == 'live';
    return DaCard(
      padding: const EdgeInsets.all(14),
      onTap: () => openMarket(context, ref, market, eventId: eventId),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  market.question,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: DaText.body.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              if (live) const DaLiveBadge() else const DaTag(label: 'Résolu'),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: yes,
              minHeight: 8,
              color: DaColors.gold,
              backgroundColor: DaColors.redDeep,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'OUI $yesLabel %',
                style: DaText.label.copyWith(color: DaColors.goldBright),
              ),
              const Spacer(),
              Text(
                'NON ${100 - yesLabel} %',
                style: DaText.label.copyWith(color: DaColors.redBright),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (eventId == null && market.eventName != null)
                market.eventName!,
              '${market.volume} crédits engagés',
            ].join(' · '),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: DaText.small,
          ),
        ],
      ),
    );
  }
}
