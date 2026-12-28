import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/polymarket/ready_markets_screen.dart';

const _items = [
  {
    'key': 'entries_end',
    'category': 'Affluence',
    'template': 'Au moins {n} entrées ?',
    'threshold': 140,
    'current': 12,
    'editable': true,
    'closesLabel': 'à la fin de la soirée',
    'closesAt': '2030-01-01T20:00:00',
  },
  {
    'key': 'gifts_first',
    'category': 'Cadeaux',
    'template': 'Un premier cadeau ?',
    'threshold': 1,
    'current': 0,
    'editable': false,
    'alreadyOpen': true,
    'closesLabel': 'à minuit',
  },
];

void main() {
  test('un seuil déjà atteint est refusé', () {
    final item = ReadyMarket.fromJson(_items.first);
    expect(item.question(90), 'Au moins 90 entrées ?');
    expect((item.accepts(12), item.accepts(13)), (false, true));
  });

  testWidgets('on coche un vote, pas celui déjà ouvert', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        readyMarketsProvider(3)
            .overrideWith((ref) async => {'maxPerRequest': 10, 'items': _items}),
      ],
      child: const MaterialApp(home: ReadyMarketsScreen(eventId: 3)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Déjà ouvert'), findsOneWidget);
    expect(find.text('Ouvrir ce vote'), findsNothing);

    await tester.tap(find.text('Un premier cadeau ?'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir ce vote'), findsNothing);

    await tester.tap(find.text('Au moins 140 entrées ?'));
    await tester.pumpAndSettle();
    expect(find.text('Ouvrir ce vote'), findsOneWidget);
    expect(find.byTooltip('Changer le seuil'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
