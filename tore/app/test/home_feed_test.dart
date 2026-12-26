import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/discovery/domain/discovery_models.dart';
import 'package:tore/features/home/domain/home_feed.dart';
import 'package:tore/features/profile/domain/profile_models.dart';

void main() {
  final now = DateTime(2026, 12, 23, 21);

  DiscoveryEvent event(
    int id, {
    required DateTime start,
    String status = 'UPCOMING',
    String? hostType,
    int? hostId,
    String? hostName,
    String? barName,
    double? distanceKm,
  }) =>
      DiscoveryEvent(
        id: id,
        name: 'Soirée $id',
        startsAt: start,
        endsAt: start.add(const Duration(hours: 5)),
        status: status,
        eventState: 'LIVE',
        entryPriceCents: 0,
        modules: const [],
        hostType: hostType,
        hostId: hostId,
        hostName: hostName,
        barName: barName,
        distanceKm: distanceKm,
      );

  const cercle = ProfileStructure(id: 7, name: 'Cercle Polytech');

  test('pages suivies, puis en cours, puis heure, puis distance', () {
    final live =
        event(1, start: DateTime(2026, 12, 23, 20), status: 'LIVE');
    final soonFar =
        event(2, start: DateTime(2026, 12, 23, 23), distanceKm: 5);
    final soonNear =
        event(3, start: DateTime(2026, 12, 23, 23), distanceKm: 1);
    final followed = event(4,
        start: DateTime(2026, 12, 26, 20), hostType: 'orga', hostId: 7);
    final over = event(5, start: DateTime(2026, 12, 23, 10));

    final sorted = sortAroundMe(
      [soonFar, over, soonNear, live, followed],
      followed: const [cercle],
      now: now,
    );
    expect(sorted.map((e) => e.id), [4, 1, 3, 2]);
  });

  test('un homonyme avec un autre identifiant n’est pas la page suivie', () {
    final start = DateTime(2026, 12, 23, 22);
    expect(
      isHostedBy(
          event(1,
              start: start,
              hostType: 'orga',
              hostId: 8,
              hostName: 'Cercle Polytech'),
          cercle),
      isFalse,
    );
    expect(
      isHostedBy(
          event(2,
              start: start, hostType: 'orga', hostName: 'cercle polytech '),
          cercle),
      isTrue,
      reason: 'repli sur le nom quand le backend ne donne pas d’identifiant',
    );
    expect(
      isHostedBy(event(3, start: start, barName: 'Cercle Polytech'), cercle),
      isTrue,
    );
  });

  test('« Ce soir » s’arrête à 6 h du matin', () {
    expect(
        isTonight(event(1, start: DateTime(2026, 12, 24, 1)), now), isTrue);
    expect(
        isTonight(event(2, start: DateTime(2026, 12, 24, 20)), now), isFalse);
  });

  test('host.id est lu depuis /events', () {
    Map<String, dynamic> json(Object? id) => {
          'id': 1,
          'host': {'type': 'orga', 'id': id, 'name': 'X'},
        };
    expect(DiscoveryEvent.fromJson(json(7)).hostId, 7);
    expect(DiscoveryEvent.fromJson(json(null)).hostId, isNull);
  });
}
