import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../navigation/presentation/polymarket_tab_screen.dart';
import '../../polymarket/market_card.dart';
import 'home_providers.dart';

/// Aperçu du Polymarket global sur l'accueil, avec accès au hub.
class HomePolymarketSection extends ConsumerWidget {
  const HomePolymarketSection({super.key});

  void _openHub(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const PolymarketTabScreen()),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final markets = ref.watch(liveMarketsProvider);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DaSectionHeader(
            'POLYMARKET',
            actionLabel: 'Voir tout',
            onAction: () => _openHub(context),
          ),
          markets.when(
            loading: () => Container(height: 120, decoration: DaDecor.card()),
            error: (_, __) => _HubLink(
              text: 'Marchés indisponibles pour le moment.',
              onTap: () => ref.invalidate(liveMarketsProvider),
              icon: Icons.refresh,
            ),
            data: (items) => items.isEmpty
                ? _HubLink(
                    text: 'Aucun marché ouvert pour le moment.',
                    onTap: () => _openHub(context),
                    icon: Icons.chevron_right,
                  )
                : Column(
                    children: [
                      for (final market in items.take(2))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: MarketCard(market: market),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _HubLink extends StatelessWidget {
  const _HubLink({
    required this.text,
    required this.onTap,
    required this.icon,
  });

  final String text;
  final VoidCallback onTap;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return DaCard(
      onTap: onTap,
      child: Row(
        children: [
          const Icon(Icons.query_stats, color: DaColors.gold, size: 28),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: DaText.body)),
          Icon(icon, color: DaColors.textMuted),
        ],
      ),
    );
  }
}
