import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/auth/providers.dart';
import '../../../state.dart';
import '../../polymarket/polymarket_models.dart';

/// Solde de Crédits TORÈ du compte connecté (null pour un invité).
final creditBalanceProvider = FutureProvider.autoDispose<int?>((ref) async {
  final session = ref.watch(authSessionProvider);
  if (!session.isAuthed) return null;
  final wallet = await ref.watch(apiProvider).walletMe();
  return (wallet['balance_tickets'] as num?)?.toInt();
});

/// Marchés ouverts (globaux et soirées publiques), pour l'aperçu de l'accueil.
final liveMarketsProvider =
    FutureProvider.autoDispose<List<MarketLite>>((ref) async {
  final page = await ref
      .watch(apiProvider)
      .fetchPolymarketMarkets(scope: 'global', status: 'live');
  return page.items;
});

/// Permet aux tests de widgets de ne pas télécharger de tuiles.
final mapTilesEnabledProvider = Provider<bool>((ref) => true);
