import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/discovery/domain/discovery_models.dart';
import 'package:tore/shared/utils/api_date.dart';

void main() {
  final expected = DateTime.utc(2026, 12, 23, 21, 0);

  test('une date sans fuseau venant du backend est en UTC', () {
    for (final raw in [
      '2026-12-23T21:00:00',
      '2026-12-23T21:00:00.000000',
      '2026-12-23T21:00:00Z',
      '2026-12-23T22:00:00+01:00',
    ]) {
      final parsed = parseApiDate(raw)!;
      expect(parsed.isAtSameMomentAs(expected), isTrue, reason: raw);
      expect(parsed.isUtc, isFalse, reason: raw);
    }
  });

  test('valeurs absentes ou invalides', () {
    expect(parseApiDate(null), isNull);
    expect(parseApiDate(''), isNull);
    expect(parseApiDate('bientôt'), isNull);
  });

  test('les soirées de /events utilisent cette règle', () {
    final event = DiscoveryEvent.fromJson(
        {'id': 1, 'starts_at': '2026-12-23T21:00:00'});
    expect(event.startsAt.isAtSameMomentAs(expected), isTrue);
  });
}
