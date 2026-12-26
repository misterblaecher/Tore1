import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/da.dart';
import '../../ui/da/da_widgets.dart';

/// Réglages d'affichage gardés sur l'appareil (roadmap UI USER, § 14).
class DisplaySettings {
  const DisplaySettings({
    this.highContrast = false,
    this.reduceMotion = false,
    this.largeText = false,
  });

  final bool highContrast;
  final bool reduceMotion;
  final bool largeText;

  DisplaySettings copyWith({
    bool? highContrast,
    bool? reduceMotion,
    bool? largeText,
  }) =>
      DisplaySettings(
        highContrast: highContrast ?? this.highContrast,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        largeText: largeText ?? this.largeText,
      );
}

class DisplaySettingsController extends StateNotifier<DisplaySettings> {
  DisplaySettingsController() : super(const DisplaySettings()) {
    _load();
  }

  static const _contrastKey = 'display.high_contrast';
  static const _motionKey = 'display.reduce_motion';
  static const _textKey = 'display.large_text';

  bool _changed = false;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Un réglage touché pendant la lecture l'emporte sur l'ancien.
      if (!mounted || _changed) return;
      state = DisplaySettings(
        highContrast: prefs.getBool(_contrastKey) ?? false,
        reduceMotion: prefs.getBool(_motionKey) ?? false,
        largeText: prefs.getBool(_textKey) ?? false,
      );
    } catch (_) {
      // Stockage indisponible : on garde l'affichage par défaut.
    }
  }

  Future<void> update(DisplaySettings next) async {
    _changed = true;
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_contrastKey, next.highContrast);
      await prefs.setBool(_motionKey, next.reduceMotion);
      await prefs.setBool(_textKey, next.largeText);
    } catch (_) {
      // Le réglage reste actif jusqu'à la fermeture de l'app.
    }
  }
}

final displaySettingsProvider =
    StateNotifierProvider<DisplaySettingsController, DisplaySettings>(
        (ref) => DisplaySettingsController());

/// Éclaircit les gris (textes secondaires, bordures) sans toucher au noir :
/// chaque canal est multiplié, donc un fond noir reste noir.
const _contrastFilter = ColorFilter.matrix(<double>[
  1.45, 0, 0, 0, 0, //
  0, 1.45, 0, 0, 0, //
  0, 0, 1.45, 0, 0, //
  0, 0, 0, 1, 0, //
]);

/// Applique les réglages à toute l'app.
class DisplaySettingsScope extends StatelessWidget {
  const DisplaySettingsScope({
    super.key,
    required this.settings,
    required this.child,
  });

  final DisplaySettings settings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final reduceMotion = settings.reduceMotion || media.disableAnimations;
    final theme = Theme.of(context);
    Widget content = Theme(
      data: !reduceMotion
          ? theme
          : theme.copyWith(
              splashFactory: NoSplash.splashFactory,
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: {
                  TargetPlatform.android: _InstantTransition(),
                  TargetPlatform.iOS: _InstantTransition(),
                  TargetPlatform.windows: _InstantTransition(),
                  TargetPlatform.macOS: _InstantTransition(),
                  TargetPlatform.linux: _InstantTransition(),
                },
              ),
            ),
      child: child,
    );
    if (settings.highContrast) {
      content = ColorFiltered(colorFilter: _contrastFilter, child: content);
    }
    return MediaQuery(
      data: media.copyWith(
        disableAnimations: reduceMotion,
        textScaler: settings.largeText && media.textScaler.scale(10) < 11.5
            ? const TextScaler.linear(1.15)
            : media.textScaler,
      ),
      child: content,
    );
  }
}

class _InstantTransition extends PageTransitionsBuilder {
  const _InstantTransition();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      child;
}

/// Carte « Affichage » du profil.
class DisplaySettingsCard extends ConsumerWidget {
  const DisplaySettingsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(displaySettingsProvider);
    void save(DisplaySettings next) =>
        ref.read(displaySettingsProvider.notifier).update(next);

    return DaCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            SwitchListTile.adaptive(
              title: const Text('Contraste renforcé'),
              subtitle: Text('Textes et bordures plus clairs',
                  style: DaText.small),
              value: settings.highContrast,
              onChanged: (value) => save(settings.copyWith(highContrast: value)),
            ),
            SwitchListTile.adaptive(
              title: const Text('Texte plus grand'),
              value: settings.largeText,
              onChanged: (value) => save(settings.copyWith(largeText: value)),
            ),
            SwitchListTile.adaptive(
              title: const Text('Réduire les animations'),
              value: settings.reduceMotion,
              onChanged: (value) => save(settings.copyWith(reduceMotion: value)),
            ),
          ],
        ),
      ),
    );
  }
}
