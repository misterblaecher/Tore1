import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/bars/data/bars_repository.dart';
import 'package:tore/features/bars/presentation/bar_detail_screen.dart';
import 'package:tore/features/bars/presentation/bars_providers.dart';
import 'package:tore/features/bars/presentation/bars_screen.dart';
import 'package:tore/shared/models/bar.dart';
import 'package:tore/shared/models/event_summary.dart';

EventSummary _event(DateTime start, BarEventStatus status) => EventSummary(
      id: 1,
      barId: 1,
      name: 'Test',
      startAt: start,
      endAt: start.add(const Duration(hours: 4)),
      status: status,
    );

void main() {
  testWidgets('deux colonnes sur téléphone et bar fermé non cliquable',
      (tester) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(ProviderScope(
      overrides: [
        barsFutureProvider.overrideWith((ref) async => BarsResult<Bar>(
              items: const [
                Bar(id: 1, name: 'Ouvert', city: 'Liège', status: 'LIVE'),
                Bar(id: 2, name: 'Fermé bar', city: 'Liège', status: 'CLOSED'),
              ],
              fromCache: false,
              lastSyncAt: DateTime.now(),
            )),
      ],
      child: const MaterialApp(home: BarsScreen()),
    ));
    await tester.pumpAndSettle();

    final first = tester.getTopLeft(find.byType(BarCard).at(0));
    final second = tester.getTopLeft(find.byType(BarCard).at(1));
    expect(first.dy, second.dy);
    expect(second.dx, greaterThan(first.dx));
    expect(find.text('SOIRÉE EN COURS'), findsOneWidget);

    await tester.tap(find.text('Fermé bar'));
    await tester.pumpAndSettle();
    expect(find.byType(BarDetailScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('les filtres séparent en cours, aujourd’hui et à venir', () {
    final now = DateTime(2030, 1, 1, 18);
    final live = _event(DateTime(2030, 1, 1, 17), BarEventStatus.live);
    final tonight = _event(DateTime(2030, 1, 1, 22), BarEventStatus.upcoming);
    final later = _event(DateTime(2030, 1, 4, 22), BarEventStatus.upcoming);
    List<bool> run(BarEventFilter filter) => [
          for (final event in [live, tonight, later])
            filter.matches(event, now: now)
        ];
    expect(run(BarEventFilter.all), [true, true, true]);
    expect(run(BarEventFilter.live), [true, false, false]);
    expect(run(BarEventFilter.today), [true, true, false]);
    expect(run(BarEventFilter.upcoming), [false, true, true]);
  });
}
