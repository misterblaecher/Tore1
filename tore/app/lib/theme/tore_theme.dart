import 'package:flutter/material.dart';

import 'da.dart';

/// Point d'entrée historique du thème : délègue à la DA unique.
class ToreTheme {
  static ThemeData dark() => DaTheme.build();
}
