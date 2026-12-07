import 'package:flutter/material.dart';
import 'da.dart';
import 'tokens.dart';

enum ToreThemeMode { ritual, ops, admin }

class ToreTheme {
  final ToreThemeMode mode;
  const ToreTheme(this.mode);

  bool get allowGlow => mode != ToreThemeMode.admin;
  bool get allowGrain => mode == ToreThemeMode.ritual;
  bool get allowEmbers => mode == ToreThemeMode.ritual;

  Color get cardBorderColor {
    switch (mode) {
      case ToreThemeMode.admin:
        return ToreSemantic.divider;
      case ToreThemeMode.ops:
      case ToreThemeMode.ritual:
        return ToreSemantic.accentBorder;
    }
  }

  Color get primaryCTA => ToreSemantic.accentPrimary;
  Color get authority => ToreSemantic.accentAuthority;
}

/// ThemeData unique de la DA (le mode ne change que les effets).
ThemeData buildToreThemeData(ToreThemeMode mode) => DaTheme.build();
