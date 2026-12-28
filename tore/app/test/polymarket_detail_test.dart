import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/polymarket/market_chart.dart';
import 'package:tore/features/polymarket/polymarket_models.dart';

void main() {
  final market = MarketDetail.fromJson({
    'id': 7,
    'question': 'Test ?',
    'status': 'live',
    'yesPct': 0.75,
    'noPct': 0.25,
    'poolYes': 60,
    'poolNo': 20,
    'participants': 2,
    'closesAt': '2030-01-01T20:00:00',
    'history': [
      {'at': null, 'yesPct': 0.5},
      {'at': '2029-12-31T20:00:00', 'yesPct': 0.75},
    ],
    'position': {'yesShares': 60, 'payoutYes': 80},
  });

  test('la fiche marché lit les statistiques du backend', () {
    expect(market.participants, 2);
    expect(market.history, [0.5, 0.75]);
    expect(market.payoutYes, 80);
    expect(market.participationEnabled, isTrue);
    expect(market.closesAt!.isAtSameMomentAs(DateTime.utc(2030, 1, 1, 20)),
        isTrue);
  });

  test('un marché de soirée garde sa soirée dans la liste publique', () {
    final row = MarketLite.fromJson(
        {'id': 1, 'question': 'Q ?', 'eventId': 42, 'eventName': 'Bal'});
    expect(row.eventId, 42);
    expect(row.eventName, 'Bal');
    expect(MarketLite.fromJson({'id': 2, 'event_id': 5}).eventId, 5);
  });

  test('le gain estimé suit la règle du pot commun', () {
    // 20 sur NON : pot de 100, côté NON à 40, soit 20 × 100 / 40.
    expect(market.estimatedPayout(yes: false, stake: 20), 50);
    // 20 sur OUI : pot de 100, côté OUI à 80, soit 20 × 100 / 80.
    expect(market.estimatedPayout(yes: true, stake: 20), 25);
    expect(market.estimatedPayout(yes: true, stake: 0), 0);
  });

  test('deux Picks identiques gardent chacun leur ligne', () {
    TradeRow row(int id) => TradeRow.fromJson({
          'trade_id': id,
          'side': 'yes',
          'amount_cents': 10,
          'created_at': '2030-01-01T20:00:00',
        });
    expect(row(1).id, isNot(row(2).id));
  });

  testWidgets('la courbe attend au moins deux points', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MarketChart(values: [0.5]))));
    expect(find.textContaining('dès les premiers Picks'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: MarketChart(values: [0.5, 0.75]))));
    expect(find.text('100 %'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
