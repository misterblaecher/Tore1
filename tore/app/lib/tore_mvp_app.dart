import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/app_context/app_context.dart';
import 'core/auth/providers.dart';
import 'core/config/remote_config.dart';
import 'core/network/network_state_provider.dart';
import 'core/routing/app_deep_link_router.dart';
import 'features/auth/presentation/welcome_screen.dart';
import 'features/bars/presentation/bar_detail_screen.dart';
import 'features/bars/presentation/bars_screen.dart';
import 'features/community/presentation/orga_detail_screen.dart';
import 'features/discovery/presentation/discovery_screen.dart';
import 'features/events/presentation/event_public_screen.dart';
import 'features/menu_market/presentation/menu_screen.dart';
import 'features/navigation/presentation/home_screen.dart';
import 'features/navigation/presentation/profile_screen.dart';
import 'features/navigation/presentation/shell_tab_provider.dart';
import 'features/navigation/presentation/tore_bottom_nav.dart';
import 'features/navigation/presentation/tore_top_bar.dart';
import 'features/operations/domain/operational_models.dart';
import 'features/operations/presentation/bar_operational_hub_screen.dart';
import 'features/operations/presentation/event_operational_hub_screen.dart';
import 'features/operations/presentation/operational_mode_switcher.dart';
import 'features/operations/presentation/operational_providers.dart';
import 'features/operations/presentation/operational_route_gate.dart';
import 'features/qr/presentation/qr_scanner_screen.dart';
import 'features/qr/qr_router.dart';
import 'features/settings/display_settings.dart';
import 'features/system/presentation/update_required_screen.dart';
import 'theme/da.dart';
import 'theme/tore_theme.dart';
import 'shared/widgets/network_banner.dart';
import 'shared/widgets/require_auth_sheet.dart';
import 'ui/da/brand_logo.dart';

class ToreMvpApp extends ConsumerWidget {
  const ToreMvpApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final display = ref.watch(displaySettingsProvider);
    final remoteConfig = ref.watch(remoteConfigProvider).asData?.value;
    final buildInfo = BuildInfo.fromEnvironment();
    final blockingConfig = remoteConfig != null &&
            requiresRemoteUpdate(remoteConfig, buildInfo)
        ? remoteConfig
        : null;

    Widget updateScreen() => UpdateRequiredScreen(
          message: _updateRequiredMessage(blockingConfig!),
          currentVersion: buildInfo.semver,
          currentBuild: buildInfo.buildNumber,
        );

    return MaterialApp(
      title: 'TORÈ',
      debugShowCheckedModeBanner: false,
      // Calendriers, heures et boutons système en français.
      locale: const Locale('fr'),
      supportedLocales: const [Locale('fr')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ToreTheme.dark(),
      builder: (context, child) =>
          DisplaySettingsScope(settings: display, child: child!),
      home: blockingConfig != null ? updateScreen() : const _SessionGate(),
      onGenerateRoute: (settings) {
        if (blockingConfig != null) {
          return MaterialPageRoute(
            settings: settings,
            builder: (_) => updateScreen(),
          );
        }

        final rawRoute = settings.name ?? '';
        final uri = Uri.tryParse(rawRoute);
        if (uri == null) return null;
        if (uri.path == '/event-staff-invite' ||
            uri.host == 'event-staff-invite') {
          final token = uri.queryParameters['token'] ?? '';
          return MaterialPageRoute(
              settings: settings,
              builder: (_) => OperationalInvitationRouteGate(token: token));
        }
        final segments = uri.host == 'ops'
            ? <String>['ops', ...uri.pathSegments]
            : uri.pathSegments;
        if (segments.length == 3 && segments.first == 'ops') {
          final scopeId = int.tryParse(segments.last);
          final mode = segments[1] == 'event'
              ? OperationalMode.orga
              : segments[1] == 'bar'
                  ? OperationalMode.bar
                  : null;
          if (scopeId != null && mode != null) {
            return MaterialPageRoute(
                settings: settings,
                builder: (_) =>
                    ScopedOperationalRouteGate(mode: mode, scopeId: scopeId));
          }
        }

        final deepLink = const AppDeepLinkRouter().parse(rawRoute);
        if (deepLink == null) return null;
        switch (deepLink.kind) {
          case AppDeepLinkKind.event:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => EventPublicScreen(eventId: deepLink.id!),
            );
          case AppDeepLinkKind.join:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) =>
                  EventPublicScreen(eventId: deepLink.id!, autoJoin: true),
            );
          case AppDeepLinkKind.bar:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => BarDetailScreen(barId: deepLink.id!),
            );
          case AppDeepLinkKind.eventMenu:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => MenuScreen(eventId: deepLink.id!),
            );
          case AppDeepLinkKind.barMenu:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => BarDetailScreen(barId: deepLink.id!),
            );
          case AppDeepLinkKind.orga:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _OrgaDeepLinkGate(orgId: deepLink.id!),
            );
          case AppDeepLinkKind.qr:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _QrDeepLinkGate(payload: deepLink.payload!),
            );
        }
      },
    );
  }

  String _updateRequiredMessage(RemoteConfigPayload config) {
    final parts = <String>[];
    if (config.minSupportedVersion != null) {
      parts.add('Version minimale : ${config.minSupportedVersion}.');
    }
    if (config.minSupportedBuild != null) {
      parts.add('Build minimum : ${config.minSupportedBuild}.');
    }
    return parts.isEmpty
        ? 'Une version plus récente de TORÈ est requise.'
        : parts.join(' ');
  }
}

class _SessionGate extends ConsumerWidget {
  const _SessionGate();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    switch (session.status) {
      case AuthStatus.unknown:
      case AuthStatus.loading:
        return const _BrandLoadingScreen();
      case AuthStatus.unauthenticated:
        return const WelcomeScreen();
      case AuthStatus.guest:
      case AuthStatus.authenticated:
        return const ToreMvpShell();
      case AuthStatus.bootstrapError:
        return _SessionErrorScreen(
          message: session.message ?? 'Session indisponible.',
          onRetry: () => ref.read(authSessionProvider.notifier).bootstrap(),
        );
    }
  }
}

class ToreMvpShell extends ConsumerStatefulWidget {
  const ToreMvpShell({super.key});

  @override
  ConsumerState<ToreMvpShell> createState() => _ToreMvpShellState();
}

class _ToreMvpShellState extends ConsumerState<ToreMvpShell>
    with WidgetsBindingObserver {
  Timer? _capabilityTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _capabilityTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      ref.invalidate(operationalCapabilitiesProvider);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _capabilityTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(operationalCapabilitiesProvider);
      ref.invalidate(remoteConfigProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(appContextInitProvider);
    ref.listen<NetworkSnapshot>(networkStateProvider, (previous, next) {
      if (next.state == NetworkState.online &&
          previous?.state != NetworkState.online) {
        ref.invalidate(operationalCapabilitiesProvider);
        ref.invalidate(remoteConfigProvider);
      }
    });
    ref.listen<AsyncValue<OperationalCapabilities>>(
        operationalCapabilitiesProvider, (previous, next) {
      next.whenData((capabilities) => ref
          .read(operationalSelectionProvider.notifier)
          .revalidate(capabilities));
    });
    final operational = ref.watch(operationalSelectionProvider);
    final tab = ref.watch(shellTabProvider);
    final capabilities =
        ref.watch(operationalCapabilitiesProvider).valueOrNull;

    final pages = <Widget>[
      const HomeScreen(),
      const DiscoveryScreen(),
      // La caméra ne tourne que lorsque l'onglet Scanner est affiché.
      tab == ShellTab.scanner
          ? const QrScannerScreen(embedded: true)
          : const SizedBox.shrink(),
      const BarsScreen(),
      const ProfileScreen(),
    ];
    final operationalBody = operational.mode == OperationalMode.orga &&
            operational.capability != null
        ? EventOperationalHubScreen(capability: operational.capability!)
        : operational.mode == OperationalMode.bar &&
                operational.capability != null
            ? BarOperationalHubScreen(capability: operational.capability!)
            : null;
    // Le sélecteur USER / ORGA / BAR n'apparaît que pour les comptes qui ont
    // un rôle opérationnel (ou quand un mode opérationnel est actif).
    final showModeSwitcher = operationalBody != null ||
        (capabilities != null &&
            (capabilities.canUseOrga || capabilities.canUseBar));

    return Scaffold(
      backgroundColor: DaColors.bg,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const ToreNetworkBanner(),
            if (showModeSwitcher) const OperationalModeSwitcher(),
            if (operationalBody == null) const ToreTopBar(),
            Expanded(
              child: operationalBody ??
                  IndexedStack(index: tab.index, children: pages),
            ),
          ],
        ),
      ),
      bottomNavigationBar: operationalBody == null
          ? ToreBottomNav(
              selected: tab,
              onSelect: (next) =>
                  ref.read(shellTabProvider.notifier).state = next,
            )
          : null,
    );
  }
}

/// Structure ouverte depuis le Forum : attend la session avant de charger.
class _OrgaDeepLinkGate extends ConsumerWidget {
  const _OrgaDeepLinkGate({required this.orgId});

  final int orgId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    if (session.isAuthed) return OrgaDetailScreen(orgId: orgId);
    final waiting = session.status == AuthStatus.unknown ||
        session.status == AuthStatus.loading;
    return Scaffold(
      appBar: AppBar(title: const Text('Structure')),
      body: Center(
        child: waiting
            ? const CircularProgressIndicator()
            : Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Connecte-toi avec ton compte TORÈ pour ouvrir cette structure.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => RequireAuthSheet.show(context),
                      icon: const Icon(Icons.login),
                      label: const Text('Se connecter'),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _QrDeepLinkGate extends ConsumerStatefulWidget {
  const _QrDeepLinkGate({required this.payload});

  final String payload;

  @override
  ConsumerState<_QrDeepLinkGate> createState() => _QrDeepLinkGateState();
}

class _QrDeepLinkGateState extends ConsumerState<_QrDeepLinkGate> {
  bool _started = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _route());
  }

  Future<void> _route() async {
    if (_started) return;
    _started = true;
    try {
      await ref.read(qrRouterServiceProvider).route(
            context: context,
            raw: widget.payload,
          );
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Ce lien QR TORÈ ne peut pas être ouvert.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: const Text('Ouvrir TORÈ')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: error == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(error, textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => Navigator.of(context).maybePop(),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Retour'),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Suite exacte de l'écran de chargement de `web/index.html` : même logo, même
/// taille et même barre, pour ne voir qu'un seul chargement.
class _BrandLoadingScreen extends StatelessWidget {
  const _BrandLoadingScreen();

  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: DaColors.bg,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandLogo(size: 144),
              SizedBox(height: 22),
              SizedBox(
                width: 120,
                child: LinearProgressIndicator(
                  minHeight: 3,
                  color: DaColors.red,
                  backgroundColor: DaColors.surfaceHigh,
                ),
              ),
            ],
          ),
        ),
      );
}

class _SessionErrorScreen extends StatelessWidget {
  const _SessionErrorScreen({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_outlined, size: 48),
                  const SizedBox(height: 12),
                  Text(message, textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Réessayer'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
