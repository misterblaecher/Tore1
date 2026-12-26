import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tore/features/home/presentation/home_providers.dart';
import 'package:tore/features/home/presentation/soirees_map.dart';

void main() {
  for (final compact in [true, false]) {
    testWidgets('les boutons + et − zooment la carte (compact: $compact)',
        (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [mapTilesEnabledProvider.overrideWithValue(false)],
        child: MaterialApp(
          home: Scaffold(body: SoireesMap(events: const [], compact: compact)),
        ),
      ));
      await tester.pumpAndSettle();
      double zoom() =>
          MapCamera.of(tester.element(find.byType(MarkerLayer))).zoom;

      final start = zoom();
      await tester.tap(find.byKey(const ValueKey('map-zoom-in')));
      await tester.pumpAndSettle();
      expect(zoom(), start + 1);

      await tester.tap(find.byKey(const ValueKey('map-zoom-out')));
      await tester.pumpAndSettle();
      expect(zoom(), start);

      for (var i = 0; i < 20; i++) {
        await tester.tap(find.byKey(const ValueKey('map-zoom-in')));
        await tester.pump();
      }
      expect(zoom(), 18);

      final flags = tester
          .widget<FlutterMap>(find.byType(FlutterMap))
          .options
          .interactionOptions
          .flags;
      expect(InteractiveFlag.hasScrollWheelZoom(flags), isTrue);
      expect(InteractiveFlag.hasPinchZoom(flags), isTrue);
    });
  }
}
