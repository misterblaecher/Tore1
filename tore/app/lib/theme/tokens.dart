import 'package:flutter/material.dart';

import 'da.dart';

/// TORÈ — anciens tokens conservés pour compatibilité.
/// Toutes les valeurs pointent vers la DA unique ([DaColors], [DaFonts]).
/// Pour du nouveau code, utiliser directement `theme/da.dart`.
class ToreColors {
  // Neutres « Night »
  static const ink0 = DaColors.bg;
  static const ink1 = DaColors.bgRaised;
  static const ink2 = DaColors.surface;
  static const ink3 = DaColors.surfaceHigh;

  static const lineWeak = DaColors.line;

  static const text0 = DaColors.text;
  static const text1 = DaColors.textSoft;
  static const text2 = DaColors.textMuted;

  // Rouge braise (ex-« Ruby »)
  static const rubyCore = DaColors.red;
  static const rubyHot = DaColors.red;
  static const rubyDeep = DaColors.redDeep;
  static const rubyGlow = DaColors.redBright;

  // Or
  static const goldCore = DaColors.gold;
  static const goldDim = DaColors.goldDeep;
  static const goldInk = DaColors.goldInk;

  // États (terrain)
  static const ok = DaColors.success;
  static const warn = DaColors.warning;
  static const bad = DaColors.danger;
  static const info = DaColors.info;
}

/// Semantic tokens — « ce que les devs utilisent vraiment ».
class ToreSemantic {
  // Surfaces
  static const bg = ToreColors.ink0;
  static const surfaceBase = ToreColors.ink1;
  static const surfaceCard = ToreColors.ink2;
  static const surfacePanel = ToreColors.ink3;
  static const divider = ToreColors.lineWeak;

  // Texte
  static const textPrimary = ToreColors.text0;
  static const textSecondary = ToreColors.text1;
  static const textMuted = ToreColors.text2;

  // Actions
  static const accentPrimary = ToreColors.rubyHot;
  static const accentAmbient = ToreColors.rubyCore;
  static const accentBorder = ToreColors.rubyDeep;
  static const accentAuthority = ToreColors.goldCore;

  // Feedback
  static const success = ToreColors.ok;
  static const warning = ToreColors.warn;
  static const danger = ToreColors.bad;
  static const info = ToreColors.info;
}

class ToreRadii {
  static const sm = DaRadii.sm;
  static const md = DaRadii.md;
  static const lg = DaRadii.lg;
}

class ToreStroke {
  static const hairline = 1.0;
  static const strong = 2.0;
}

class ToreSpace {
  static const s1 = 4.0;
  static const s2 = 8.0;
  static const s3 = 12.0;
  static const s4 = 16.0;
  static const s5 = 20.0;
  static const s6 = 24.0;
}

/// Échelle typo (Barlow / Barlow Condensed).
class ToreType {
  static const uiFont = DaFonts.body;
  static const displayFont = DaFonts.display;
  static const monoFont = DaFonts.body;

  static const h1 = TextStyle(
      fontFamily: displayFont,
      fontSize: 30,
      height: 34 / 30,
      fontWeight: FontWeight.w800);
  static const h2 = TextStyle(
      fontFamily: displayFont,
      fontSize: 24,
      height: 28 / 24,
      fontWeight: FontWeight.w700);
  static const h3 = TextStyle(
      fontFamily: displayFont,
      fontSize: 20,
      height: 24 / 20,
      fontWeight: FontWeight.w700);

  static const body = TextStyle(
      fontFamily: uiFont,
      fontSize: 15,
      height: 22 / 15,
      fontWeight: FontWeight.w500);
  static const meta = TextStyle(
      fontFamily: uiFont,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w500);

  static const monoMetric = TextStyle(
      fontFamily: displayFont,
      fontSize: 18,
      height: 20 / 18,
      fontWeight: FontWeight.w700,
      fontFeatures: [FontFeature.tabularFigures()]);
}
