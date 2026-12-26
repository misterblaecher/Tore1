import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tore/features/settings/display_settings.dart';

void main() {
  testWidgets('un réglage est appliqué puis retrouvé au redémarrage',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const ProviderScope(
      child: MaterialApp(home: Scaffold(body: DisplaySettingsCard())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Réduire les animations'));
    await tester.pumpAndSettle();

    final controller = DisplaySettingsController();
    addTearDown(controller.dispose);
    var current = const DisplaySettings();
    controller.addListener((settings) => current = settings);
    await tester.pump();
    await tester.pump();
    expect(current.reduceMotion, isTrue);
    expect(current.highContrast, isFalse);
  });

  testWidgets('changer le contraste conserve la page ouverte', (tester) async {
    late StateSetter refresh;
    var settings = const DisplaySettings();
    await tester.pumpWidget(StatefulBuilder(builder: (context, setState) {
      refresh = setState;
      return MaterialApp(
        builder: (_, child) =>
            DisplaySettingsScope(settings: settings, child: child!),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => const Scaffold(body: Text('Deuxième page')))),
            child: const Text('Ouvrir'),
          ),
        ),
      );
    }));
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    refresh(() => settings = const DisplaySettings(
        highContrast: true, reduceMotion: true, largeText: true));
    await tester.pumpAndSettle();
    expect(find.text('Deuxième page'), findsOneWidget);
    final media =
        MediaQuery.of(tester.element(find.text('Deuxième page')));
    expect(media.disableAnimations, isTrue);
    expect(media.textScaler.scale(10), closeTo(11.5, 0.01));
  });
}
