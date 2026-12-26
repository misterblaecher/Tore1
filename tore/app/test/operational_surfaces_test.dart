import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tore/core/auth/auth_session_provider.dart';
import 'package:tore/core/network/network_state_provider.dart';
import 'package:tore/features/entry/presentation/entry_mode_screen.dart';
import 'package:tore/features/operations/data/operational_repository.dart';
import 'package:tore/features/operations/domain/operational_models.dart';
import 'package:tore/features/operations/presentation/bar_operational_hub_screen.dart';
import 'package:tore/features/operations/presentation/event_operational_hub_screen.dart';
import 'package:tore/features/operations/presentation/invitation_center_screen.dart';
import 'package:tore/features/operations/presentation/operational_mode_switcher.dart';
import 'package:tore/features/operations/presentation/operational_providers.dart';
import 'package:tore/features/reports/data/event_report_service.dart';
import 'package:tore/features/reports/presentation/report_providers.dart';
import 'package:tore/shared/models/event_report.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  ScopedCapability eventCap(int id, {String role = 'ENTRY'}) =>
      ScopedCapability(
        id: 'event:$id:staff',
        type: 'EVENT',
        scope: 'event:$id',
        eventId: id,
        role: role,
        actions: role == 'MANAGER'
            ? const {
                'event.view_ops',
                'event.manage_entry',
                'event.manage_staff',
                'event.manage_state'
              }
            : const {'event.view_ops', 'event.manage_entry'},
        source: 'EVENT_STAFF',
        event: {'id': id, 'name': 'Event $id'},
      );

  ScopedCapability stateCap(int id, {bool allowed = true}) =>
      ScopedCapability(
        id: 'event:$id:state',
        type: 'EVENT',
        scope: 'event:$id',
        eventId: id,
        role: 'MANAGER',
        actions: allowed
            ? const {'event.manage_state'}
            : const {'event.manage_entry'},
        source: 'EVENT_STAFF',
        event: {'id': id, 'name': 'Event $id'},
      );

  ScopedCapability barCap(int id) => ScopedCapability(
        id: 'bar:$id:access',
        type: 'BAR',
        scope: 'bar:$id',
        barId: id,
        role: 'BARTENDER',
        actions: const {'bar.view_ops', 'bar.manage_orders'},
        source: 'PARTNER_ACCESS',
        bar: {'id': id, 'name': 'Bar $id'},
      );

  testWidgets('mode selector only renders authorized operational modes',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        operationalCapabilitiesProvider.overrideWith((ref) async =>
            OperationalCapabilities(
                userId: 'u', events: [eventCap(1)], bars: [barCap(2)])),
      ],
      child: const MaterialApp(home: Scaffold(body: OperationalModeSwitcher())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('USER'), findsOneWidget);
    expect(find.text('ORGA'), findsOneWidget);
    expect(find.text('BAR'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        operationalCapabilitiesProvider.overrideWith(
            (ref) async => const OperationalCapabilities(userId: 'u')),
      ],
      child: const MaterialApp(home: Scaffold(body: OperationalModeSwitcher())),
    ));
    await tester.pumpAndSettle();
    expect(find.text('USER'), findsOneWidget);
    expect(find.text('ORGA'), findsNothing);
    expect(find.text('BAR'), findsNothing);
  });

  testWidgets('multiple events require an explicit context selection',
      (tester) async {
    final caps = OperationalCapabilities(
        userId: 'u', events: [eventCap(1), eventCap(2)]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        operationalCapabilitiesProvider.overrideWith((ref) async => caps),
      ],
      child: const MaterialApp(home: Scaffold(body: OperationalModeSwitcher())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ORGA'));
    await tester.pumpAndSettle();
    expect(find.text('Choisir un contexte actif'), findsOneWidget);
    await tester.tap(find.text('Event 2'));
    await tester.pumpAndSettle();
    final context = ProviderScope.containerOf(
        tester.element(find.byType(OperationalModeSwitcher)));
    expect(context.read(operationalSelectionProvider).scopeId, 2);
  });

  testWidgets('multiple bars require an explicit context selection',
      (tester) async {
    final caps =
        OperationalCapabilities(userId: 'u', bars: [barCap(3), barCap(4)]);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        operationalCapabilitiesProvider.overrideWith((ref) async => caps),
      ],
      child: const MaterialApp(home: Scaffold(body: OperationalModeSwitcher())),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('BAR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bar 4'));
    await tester.pumpAndSettle();
    final context = ProviderScope.containerOf(
        tester.element(find.byType(OperationalModeSwitcher)));
    expect(context.read(operationalSelectionProvider).scopeId, 4);
  });

  testWidgets('ORGA hub opens Entry offline', (tester) async {
    final cap = eventCap(10);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.offline),
        eventOperationalHubProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'event': {'id': id, 'name': 'Event 10', 'state': 'LIVE'},
                  'entry_count': 42,
                })),
      ],
      child: MaterialApp(
          home: Scaffold(body: EventOperationalHubScreen(capability: cap))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('État : En cours'), findsOneWidget);
    expect(find.text('Entrées : 42'), findsOneWidget);
    expect(find.text('Contrôle des entrées · hors ligne'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull);
    await tester.ensureVisible(find.text('Contrôle des entrées · hors ligne'));
    await tester.tap(find.text('Contrôle des entrées · hors ligne'));
    await tester.pumpAndSettle();
    expect(find.byType(EntryModeScreen), findsOneWidget);
    expect(find.text('Bilan soirée'), findsNothing);
  });

  testWidgets('ORGA manager sees cached bilan and opens its detail',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final cap = eventCap(10, role: 'MANAGER');
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.offline),
        eventOperationalHubProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'event': {'state': 'LIVE'},
                  'entry_count': 42,
                })),
        eventOperationalStaffProvider.overrideWith((ref, id) async =>
            const OperationalLoadResult({'items': [], 'invitations': []})),
        eventReportProvider
            .overrideWith((ref, id) async => EventReportFetchResult(
                  fromCache: true,
                  report: EventReport.fromJson({
                    'event_id': id,
                    'sales': {'gross_revenue_cents': 12000},
                    'costs': {'total_cost_cents': 3000},
                    'profit': {'gross_profit_cents': 9000},
                  }),
                )),
      ],
      child: MaterialApp(
          home: Scaffold(body: EventOperationalHubScreen(capability: cap))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Entrées : 42'), findsOneWidget);
    expect(find.text('Recettes estimées'), findsOneWidget);
    expect(find.text('120,00 €'), findsOneWidget);
    expect(find.text('Bilan en cache · lecture seule'), findsOneWidget);
    await tester.ensureVisible(find.text('Ouvrir le bilan soirée'));
    await tester.tap(find.text('Ouvrir le bilan soirée'));
    await tester.pumpAndSettle();
    expect(find.text('Bilan soirée'), findsOneWidget);
    expect(find.text('Mode hors ligne (lecture seule)'), findsOneWidget);
    expect(find.text('Ajouter'), findsOneWidget);
    expect(
        tester
            .widget<ElevatedButton>(
                find.widgetWithText(ElevatedButton, 'Ajouter'))
            .onPressed,
        isNull);
  });

  testWidgets('BAR hub displays scoped live order and allowed transition',
      (tester) async {
    final cap = barCap(20);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        barOperationalHubProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'bar': {'id': id, 'partner_status': 'ACTIVE'}
                })),
        barOperationalOrdersProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'items': [
                    {'id': 7, 'status': 'NEW', 'total_tickets': 2}
                  ]
                })),
      ],
      child: MaterialApp(
          home: Scaffold(body: BarOperationalHubScreen(capability: cap))),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Bar partenaire actif'), findsOneWidget);
    expect(find.text('Commande n° 7 · nouvelle'), findsOneWidget);
    expect(find.text('PRÉPARER'), findsOneWidget);
    expect(find.byTooltip('Annuler'), findsOneWidget);
  });

  testWidgets('BAR menu shows prices and disables stock changes from cache',
      (tester) async {
    final cap = ScopedCapability(
      id: 'bar:20:manager',
      type: 'BAR',
      scope: 'bar:20',
      barId: 20,
      role: 'MANAGER',
      actions: const {'bar.view_ops', 'bar.manage_menu'},
      source: 'PARTNER_ACCESS',
      bar: const {'name': 'Bar 20'},
    );
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.offline),
        barOperationalHubProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'bar': {'partner_status': 'ACTIVE'}
                })),
        barOperationalOrdersProvider.overrideWith(
            (ref, id) async => OperationalLoadResult({'items': []})),
        barOperationalMenuProvider
            .overrideWith((ref, id) async => OperationalLoadResult({
                  'items': [
                    {
                      'id': 4,
                      'name': 'Cola',
                      'category': 'Soft',
                      'price_cents': 350,
                      'available': false,
                      'stock_status': 'OUT',
                      'version': 2
                    }
                  ]
                }, isFromCache: true)),
      ],
      child: MaterialApp(
          home: Scaffold(body: BarOperationalHubScreen(capability: cap))),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Cola'));
    expect(find.textContaining('3,50 €'), findsOneWidget);
    expect(find.text('Menu local · lecture seule'), findsOneWidget);
    expect(
        tester
            .widget<PopupMenuButton<String>>(
                find.byType(PopupMenuButton<String>))
            .enabled,
        isFalse);
  });

  testWidgets('invitation route accepts a prefilled opaque token',
      (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        operationalInvitationsProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(
          home: InvitationCenterScreen(initialToken: 'opaque-token-123')),
    ));
    await tester.pumpAndSettle();
    expect(find.text('opaque-token-123'), findsOneWidget);
    expect(find.text('Accepter'), findsOneWidget);
  });

  testWidgets('event state button follows server capability',
      (tester) async {
    final hubOverride = eventOperationalHubProvider.overrideWith(
      (ref, id) async => OperationalLoadResult({
        'event': {'id': id, 'name': 'Event $id', 'state': 'LIVE'},
      }),
    );

    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        hubOverride,
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10, allowed: false)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Changer l'état"), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    await tester.pumpWidget(ProviderScope(
      key: UniqueKey(),
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        eventOperationalHubProvider.overrideWith(
          (ref, id) async => OperationalLoadResult({
            'event': {'id': id, 'name': 'Event $id', 'state': 'LIVE'},
          }),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text("Changer l'état"), findsOneWidget);
  });

  testWidgets('event state control is disabled offline', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.offline),
        eventOperationalHubProvider.overrideWith(
          (ref, id) async => OperationalLoadResult({
            'event': {'id': id, 'name': 'Event $id', 'state': 'LIVE'},
          }),
        ),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10)),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final button =
        tester.widget<FilledButton>(find.widgetWithText(FilledButton, "Changer l'état"));
    expect(button.onPressed, isNull);
  });

  testWidgets('frozen event state requires explicit confirmation',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        eventOperationalHubProvider.overrideWith(
          (ref, id) async => OperationalLoadResult({
            'event': {'id': id, 'name': 'Event $id', 'state': 'LIVE'},
          }),
        ),
        eventRuntimeStateUpdateProvider.overrideWithValue(({
          required int eventId,
          required String state,
          required String reason,
          required String idempotencyKey,
        }) async {
          calls += 1;
          return {'event_id': eventId, 'state': state, 'reason': reason};
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10)),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Changer l'état"));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelé').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Incident de sécurité');
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    expect(find.text("Confirmer le changement d'état"), findsOneWidget);
    expect(find.textContaining('Gelé'), findsOneWidget);
    expect(calls, 0);

    await tester.tap(find.text('Retour'));
    await tester.pumpAndSettle();
  });

  testWidgets('event state success refreshes hub and capabilities',
      (tester) async {
    var hubLoads = 0;
    var capabilityLoads = 0;
    String? sentState;
    String? sentReason;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        eventOperationalHubProvider.overrideWith((ref, id) async {
          hubLoads += 1;
          return OperationalLoadResult({
            'event': {
              'id': id,
              'name': 'Event $id',
              'state': hubLoads == 1 ? 'LIVE' : 'PAUSE',
            },
          });
        }),
        operationalCapabilitiesProvider.overrideWith((ref) async {
          capabilityLoads += 1;
          return OperationalCapabilities(
            userId: 'u',
            events: [stateCap(10)],
          );
        }),
        eventRuntimeStateUpdateProvider.overrideWithValue(({
          required int eventId,
          required String state,
          required String reason,
          required String idempotencyKey,
        }) async {
          sentState = state;
          sentReason = reason;
          return {
            'ok': true,
            'event_id': eventId,
            'state': state,
            'reason': reason,
          };
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10)),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('État : En cours'), findsOneWidget);

    await tester.tap(find.text("Changer l'état"));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('En pause').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pause opérationnelle');
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pumpAndSettle();

    expect(sentState, 'PAUSE');
    expect(sentReason, 'Pause opérationnelle');
    expect(hubLoads, greaterThanOrEqualTo(2));
    expect(capabilityLoads, greaterThanOrEqualTo(1));
    expect(find.text('État : En pause'), findsOneWidget);
  });

  testWidgets('server refusal keeps the current event state',
      (tester) async {
    var hubLoads = 0;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        networkStatusProvider.overrideWithValue(NetworkState.online),
        eventOperationalHubProvider.overrideWith((ref, id) async {
          hubLoads += 1;
          return OperationalLoadResult({
            'event': {'id': id, 'name': 'Event $id', 'state': 'LIVE'},
          });
        }),
        eventRuntimeStateUpdateProvider.overrideWithValue(({
          required int eventId,
          required String state,
          required String reason,
          required String idempotencyKey,
        }) async {
          throw StateError('403');
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: EventOperationalHubScreen(capability: stateCap(10)),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text("Changer l'état"));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('En pause').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Pause refusée');
    await tester.pump();
    await tester.tap(find.text('Continuer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text("Changement d'état refusé par le serveur"), findsOneWidget);
    expect(find.text('État : En cours'), findsOneWidget);
    expect(hubLoads, 1);
  });

  test('revocation or expiry refresh closes the selected context', () async {
    final container = ProviderContainer(overrides: [
      authSessionProvider.overrideWith(
          (ref) => AuthSessionNotifier(ref, autoBootstrap: false)),
    ]);
    addTearDown(container.dispose);
    final current = OperationalCapabilities(userId: 'u', events: [eventCap(1)]);
    final controller = container.read(operationalSelectionProvider.notifier);
    expect(
        await controller.selectScoped(
            OperationalMode.orga, eventCap(1), current),
        isTrue);
    expect(container.read(operationalSelectionProvider).mode,
        OperationalMode.orga);
    await controller.revalidate(const OperationalCapabilities(userId: 'u'));
    expect(container.read(operationalSelectionProvider).mode,
        OperationalMode.user);
    // Let the auth bootstrap started by the provider finish before teardown.
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
}
