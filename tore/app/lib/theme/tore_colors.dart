import 'package:flutter/material.dart';

import 'da.dart';

/// Ancienne palette « marché » conservée pour compatibilité.
/// Pointe vers la DA unique (`theme/da.dart`).
class ToreColors {
  static const bg = DaColors.bg;
  static const surface = DaColors.surface;
  static const surface2 = DaColors.bgRaised;

  static const rubine = DaColors.red;
  static const jaune = DaColors.gold;

  static const up = DaColors.success;
  static const down = DaColors.redBright;

  static const text = DaColors.text;
  static const subtext = DaColors.textSoft;
  static const border = DaColors.line;
}
