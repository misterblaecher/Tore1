import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tore/api.dart';
import 'package:tore/features/committees/presentation/bapteme_organisation_screen.dart';
import 'package:tore/features/home/presentation/map_points.dart';
import 'package:tore/features/map_calendar/presentation/calendar_screen.dart';
import 'package:tore/features/polymarket/polymarket_models.dart';
import 'package:tore/features/rewards/rewards_screen.dart';
import 'package:tore/features/safety/emergency_contacts.dart';
import 'package:tore/features/safety/presentation/location_share_card.dart';
import 'package:tore/features/wallet/wallet_models.dart';
import 'package:tore/shared/utils/credits_label.dart';

void main() {
  test('la recherche du calendrier couvre lieu, structure et type', () {
    const item = {
      'name': 'Bal des Sciences',
      'barName': 'Le Trink',
      'hostName': 'Cercle Agro',
      'eventType': 'TD',
    };
    for (final query in ['', 'bal', 'TRINK', 'agro', 'td']) {
      expect(calendarItemMatches(item, query), isTrue, reason: query);
    }
    expect(calendarItemMatches(item, 'cantus'), isFalse);
  });

  test('un résultat contestable n’est pas définitif', () {
    MarketDetail market(Map<String, dynamic> extra) =>
        MarketDetail.fromJson({'id': 1, 'question': '?', ...extra});
    final pending = market({
      'status': 'resolved',
      'outcome': 'YES',
      'isFinal': false,
      'canDispute': true,
      'disputeUntil': '2030-01-01T20:00:00',
      'autoRule': {'threshold': 100, 'observed': 124},
    });
    expect((pending.isFinal, pending.canDispute), (false, true));
    expect((pending.observedValue, pending.autoThreshold), (124, 100));
    // Ancien serveur : pas d'information, donc rien à contester.
    expect(market({}).isFinal, isTrue);
    expect(market({}).canDispute, isFalse);
  });

  test('un point de carte incomplet est ignoré', () {
    final point = MapPoint.tryParse(
        {'id': 1, 'kind': 'WATER', 'name': 'Fontaine', 'lat': 50.6, 'lng': 5});
    expect(point!.kindLabel, 'Point d’eau');
    expect(MapPoint.tryParse({'id': 1, 'lat': 50.6}), isNull);
    expect(walkingDirections(50.6, 5.5).queryParameters['destination'],
        '50.6,5.5');
  });

  test('les numéros d’urgence sont vérifiés', () {
    expect(normalizePhone('0470 12.34/56'), '0470123456');
    expect(normalizePhone('+32 470 123456'), '+32470123456');
    expect(normalizePhone('112'), '112');
    expect(normalizePhone('maman'), isNull);
    expect(normalizePhone(''), isNull);
  });

  testWidgets('un proche ajouté reste sur le téléphone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: EmergencyContactsCard())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajouter un proche'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Maman');
    await tester.enterText(find.byType(TextField).last, '0470 12 34 56');
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();
    expect(find.text('0470123456'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('safety.emergency_contacts'), contains('Maman'));
  });

  testWidgets('les récompenses montrent niveau, badge et avantage bloqué',
      (tester) async {
    tester.view.physicalSize = const Size(375, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        rewardsProvider.overrideWith((ref) async => {
              'xp': 115,
              'level': 2,
              'levelFloor': 100,
              'nextLevelXp': 300,
              'breakdown': [
                {'label': 'Soirées rejointes', 'count': 5, 'xp': 100},
              ],
              'badges': [
                {
                  'code': 'first_night',
                  'label': 'Première soirée',
                  'description': 'Rejoindre une première soirée',
                  'progress': 1,
                  'target': 1,
                  'earned': true,
                },
              ],
            }),
        perksProvider.overrideWith((ref) async => [
              {
                'id': 1,
                'title': 'Entrée prioritaire',
                'offeredBy': 'Le Trink',
                'minLevel': 5,
                'unlocked': false,
                'claim': null,
              },
            ]),
      ],
      child: const MaterialApp(home: RewardsScreen()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Niveau 2'), findsOneWidget);
    expect(find.textContaining('Encore 185 XP'), findsOneWidget);
    expect(find.text('Niveau 5 requis'), findsOneWidget);
    expect(find.text('Première soirée'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('une campagne archivée est en lecture seule', (tester) async {
    const key = (committeeId: 1, campaignId: 2);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        baptemeProvider(key).overrideWith((ref) async => {
              'campaign': {'id': 2, 'name': '2026', 'isActive': false},
              'participants': [
                {'id': 7, 'name': 'Participant 1'},
              ],
              'slots': const [],
              'supervisors': const [],
              'checklist': [
                {'id': 1, 'label': 'Trousse de secours', 'done': true},
              ],
            }),
      ],
      child: const MaterialApp(
          home: BaptemeOrganisationScreen(committeeId: 1, campaignId: 2)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('CHECKLIST · 1/1'), findsOneWidget);
    expect(find.text('Ajouter une tâche'), findsNothing);
    expect(find.textContaining('Archiver la campagne'), findsNothing);
  });

  test('un cadeau accepte un code, un lien crédits ou un QR cadeau', () {
    expect(Api.giftTarget(' abc123 '), {'to_user_id': 'abc123'});
    expect(Api.giftTarget('tore://user?uid=abc&event_id=5'),
        {'to_user_id': 'abc'});
    expect(Api.giftTarget('tore://gift-receive?gt=tok'),
        {'to_qr_token': 'tok'});
  });

  test('crédits, euros et heures sont lisibles', () {
    expect(creditsLabel(1), '1 crédit');
    expect(creditsLabel(12), '12 crédits');
    expect(euroLabel(250), '2,50 €');
    expect(parseEuroCents('12,50'), 1250);
    expect(parseEuroCents('douze'), isNull);
    expect(parseEuroCents('0'), isNull);
    final entry = WalletHistoryEntry.fromJson(
        const {'id': 1, 'ts': '2026-12-25T14:00:00', 'amount': -1});
    expect(entry.ts.toUtc(), DateTime.utc(2026, 12, 25, 14));
  });
}
