import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/events/domain/event_public_view.dart';

void main() {
  test('une soirée terminée reste lisible mais ne se rejoint plus', () {
    final ended = EventPublicView.fromJson({
      'id': 3,
      'name': 'After noel',
      'flags': {'canJoin': false, 'isEnded': true},
    });
    expect(ended.name, 'After noel');
    expect(ended.isEnded, isTrue);
    expect(ended.canJoin, isFalse);
  });

  test('sans indication du serveur, la soirée est considérée en cours', () {
    final live = EventPublicView.fromJson({
      'id': 4,
      'name': 'Bal',
      'flags': {'canJoin': true},
    });
    expect(live.isEnded, isFalse);
    expect(live.canJoin, isTrue);
  });
}
