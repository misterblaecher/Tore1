import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/error_mapper.dart';
import '../../../state.dart';
import '../../../theme/da.dart';
import '../../../ui/da/da_widgets.dart';
import '../../home/presentation/home_providers.dart';
import '../wallet_models.dart';

final _creditLedgerProvider =
    FutureProvider.autoDispose<List<WalletHistoryEntry>>((ref) async {
  final page = await ref.watch(apiProvider).walletLedger(limit: 50);
  return ((page['items'] as List?) ?? const [])
      .whereType<Map>()
      .map((row) => WalletHistoryEntry.fromJson(Map<String, dynamic>.from(row)))
      .toList();
});

/// Libellé français d'un mouvement (`_wallet_ledger_type` côté backend).
String creditMovementLabel(String type) => switch (type) {
      'topup' => 'Recharge',
      'gift_out' => 'Cadeau envoyé',
      'gift_in' => 'Cadeau reçu',
      'order_debit' => 'Commande',
      'polymarket_debit' => 'Pick Polymarket',
      'polymarket_payout' => 'Gain Polymarket',
      'refund' => 'Remboursement',
      'hunt_reward' => 'Chasse au trésor',
      _ => 'Ajustement',
    };

/// Solde de Crédits TORÈ et derniers mouvements, hors soirée. Lecture seule.
class CreditScreen extends ConsumerWidget {
  const CreditScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = ref.watch(creditBalanceProvider);
    final ledger = ref.watch(_creditLedgerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('CRÉDIT TORÈ')),
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(creditBalanceProvider);
          ref.invalidate(_creditLedgerProvider);
          await ref.read(_creditLedgerProvider.future);
        },
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            DaCard(
              highlight: true,
              padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 16),
              child: Column(
                children: [
                  Text(
                    balance.valueOrNull?.toString() ?? '—',
                    style: DaText.metric.copyWith(fontSize: 54),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    balance.hasError ? 'Solde indisponible' : 'crédits',
                    style: DaText.meta,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const DaSectionHeader('DERNIERS MOUVEMENTS'),
            ...ledger.when(
              loading: () => const [
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ],
              error: (error, _) => [
                DaEmptyState(
                  icon: Icons.wifi_off_outlined,
                  title: 'Historique indisponible.',
                  message: ErrorMapper.message(error),
                  action: DaButton.outlineGold(
                    label: 'Réessayer',
                    icon: Icons.refresh,
                    onPressed: () => ref.invalidate(_creditLedgerProvider),
                  ),
                ),
              ],
              data: (entries) => [
                if (entries.isEmpty)
                  const DaEmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'Aucun mouvement pour le moment.',
                  )
                else
                  for (final entry in entries) _MovementRow(entry: entry),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MovementRow extends StatelessWidget {
  const _MovementRow({required this.entry});

  final WalletHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    String two(int value) => value.toString().padLeft(2, '0');
    final date = '${two(entry.ts.day)}/${two(entry.ts.month)}/${entry.ts.year}';
    final positive = entry.delta >= 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DaCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(creditMovementLabel(entry.type), style: DaText.body),
                  Text(date, style: DaText.small),
                ],
              ),
            ),
            Text(
              '${positive ? '+' : ''}${entry.delta}',
              style: DaText.metric.copyWith(
                fontSize: 20,
                color: positive ? DaColors.success : DaColors.redBright,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
