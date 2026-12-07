import 'package:flutter/material.dart';

/// TORÈ — Direction artistique unique (maquettes docs/design/maquettes).
///
/// Noir profond, or « feu » pour l'autorité et les chiffres, rouge braise pour
/// l'action et le live. TOUTES les autres palettes (AppColors, ToreColors,
/// ToreSemantic) pointent désormais vers ces valeurs.
class DaColors {
  DaColors._();

  // Fonds
  static const bg = Color(0xFF070708);
  static const bgRaised = Color(0xFF0C0C0E);
  static const surface = Color(0xFF131315);
  static const surfaceHigh = Color(0xFF1B1B1E);
  static const line = Color(0xFF2A2726);
  static const lineStrong = Color(0xFF3B3633);

  // Or
  static const gold = Color(0xFFE2AC4E);
  static const goldBright = Color(0xFFF6C66B);
  static const goldDeep = Color(0xFF8A6424);
  static const goldInk = Color(0xFF1E1505);

  // Rouge braise
  static const red = Color(0xFFE0243C);
  static const redBright = Color(0xFFFF3B52);
  static const redDeep = Color(0xFF4A0A13);
  static const redInk = Color(0xFF22050A);

  // Texte
  static const text = Color(0xFFF4F1EC);
  static const textSoft = Color(0xFFBDB6AC);
  static const textMuted = Color(0xFF7F786F);

  // États terrain
  static const success = Color(0xFF34C77B);
  static const warning = Color(0xFFF0A93B);
  static const danger = redBright;
  static const info = Color(0xFF6AA8FF);
}

class DaFonts {
  DaFonts._();
  static const body = 'Barlow';
  static const display = 'BarlowCondensed';
}

class DaRadii {
  DaRadii._();
  static const sm = 10.0;
  static const md = 14.0;
  static const lg = 18.0;
  static const xl = 24.0;
}

/// Styles de texte de la DA. Les titres sont en Barlow Condensed majuscules.
class DaText {
  DaText._();

  /// Grand titre d'écran : « SOIRÉES », « ACCÈS ».
  static const screenTitle = TextStyle(
    fontFamily: DaFonts.display,
    fontSize: 34,
    height: 1.05,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.4,
    color: DaColors.text,
  );

  /// Titre de section : « CE SOIR », « MES AFFILIATIONS ».
  static const section = TextStyle(
    fontFamily: DaFonts.display,
    fontSize: 19,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.6,
    color: DaColors.text,
  );

  /// Titre de carte d'événement : « BAL DE L'EMBUSCADE ».
  static const cardTitle = TextStyle(
    fontFamily: DaFonts.display,
    fontSize: 22,
    height: 1.08,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    color: DaColors.text,
  );

  static const label = TextStyle(
    fontFamily: DaFonts.display,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
  );

  static const body = TextStyle(
    fontFamily: DaFonts.body,
    fontSize: 15,
    height: 1.35,
    fontWeight: FontWeight.w500,
    color: DaColors.text,
  );

  static const meta = TextStyle(
    fontFamily: DaFonts.body,
    fontSize: 13.5,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: DaColors.textSoft,
  );

  static const small = TextStyle(
    fontFamily: DaFonts.body,
    fontSize: 12,
    height: 1.25,
    fontWeight: FontWeight.w500,
    color: DaColors.textMuted,
  );

  /// Chiffres clés (solde, compteurs).
  static const metric = TextStyle(
    fontFamily: DaFonts.display,
    fontSize: 30,
    height: 1,
    fontWeight: FontWeight.w800,
    color: DaColors.goldBright,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Décorations réutilisables.
class DaDecor {
  DaDecor._();

  static BoxDecoration card({bool highlight = false, double radius = 16}) =>
      BoxDecoration(
        color: DaColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: highlight
              ? DaColors.gold.withValues(alpha: 0.75)
              : DaColors.line,
        ),
        boxShadow: highlight
            ? [
                BoxShadow(
                  color: DaColors.gold.withValues(alpha: 0.18),
                  blurRadius: 18,
                ),
              ]
            : null,
      );

  /// Halo rouge discret en haut de l'écran (fond « braise »).
  static const emberBackground = BoxDecoration(
    gradient: RadialGradient(
      center: Alignment(0, -1.1),
      radius: 1.25,
      colors: [Color(0x33E0243C), Color(0x0FE0243C), DaColors.bg],
      stops: [0, 0.45, 1],
    ),
  );

  /// Fond des éléments actifs (onglet, chip sélectionnée).
  static const activeGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A0911), Color(0xFF1A0508)],
  );
}

/// ThemeData global de l'app : toute la Material s'aligne sur la DA.
class DaTheme {
  DaTheme._();

  static ThemeData build() {
    const scheme = ColorScheme.dark(
      primary: DaColors.red,
      onPrimary: Colors.white,
      primaryContainer: DaColors.redDeep,
      onPrimaryContainer: DaColors.text,
      secondary: DaColors.gold,
      onSecondary: DaColors.goldInk,
      secondaryContainer: Color(0xFF2A1F0C),
      onSecondaryContainer: DaColors.goldBright,
      tertiary: DaColors.goldBright,
      surface: DaColors.surface,
      onSurface: DaColors.text,
      onSurfaceVariant: DaColors.textSoft,
      surfaceContainerLowest: DaColors.bg,
      surfaceContainerLow: DaColors.bgRaised,
      surfaceContainer: DaColors.surface,
      surfaceContainerHigh: DaColors.surfaceHigh,
      surfaceContainerHighest: DaColors.surfaceHigh,
      outline: DaColors.lineStrong,
      outlineVariant: DaColors.line,
      error: DaColors.danger,
      onError: Colors.white,
    );

    const condensed = DaFonts.display;
    const textTheme = TextTheme(
      displayLarge: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w800, fontSize: 48),
      displayMedium: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w800, fontSize: 40),
      displaySmall: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w800, fontSize: 34),
      headlineLarge: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w800, fontSize: 32),
      headlineMedium: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w800, fontSize: 28),
      headlineSmall: TextStyle(
          fontFamily: condensed, fontWeight: FontWeight.w700, fontSize: 24),
      titleLarge: TextStyle(
          fontFamily: condensed,
          fontWeight: FontWeight.w700,
          fontSize: 22,
          letterSpacing: 0.3),
      titleMedium: TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
      titleSmall: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      bodyLarge: TextStyle(fontWeight: FontWeight.w500, fontSize: 16),
      bodyMedium: TextStyle(fontWeight: FontWeight.w500, fontSize: 14.5),
      bodySmall: TextStyle(fontWeight: FontWeight.w500, fontSize: 12.5),
      labelLarge: TextStyle(
          fontFamily: condensed,
          fontWeight: FontWeight.w700,
          fontSize: 16,
          letterSpacing: 0.6),
      labelMedium: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      labelSmall: TextStyle(fontWeight: FontWeight.w600, fontSize: 11.5),
    );

    final rounded14 = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(DaRadii.md),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: DaFonts.body,
      colorScheme: scheme,
      textTheme: textTheme,
      scaffoldBackgroundColor: DaColors.bg,
      canvasColor: DaColors.bg,
      dividerColor: DaColors.line,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: const AppBarTheme(
        backgroundColor: DaColors.bg,
        surfaceTintColor: Colors.transparent,
        foregroundColor: DaColors.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: condensed,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: DaColors.text,
        ),
      ),
      cardTheme: CardThemeData(
        color: DaColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: DaColors.line),
        ),
      ),
      dividerTheme: const DividerThemeData(
        color: DaColors.line,
        thickness: 1,
        space: 1,
      ),
      iconTheme: const IconThemeData(color: DaColors.textSoft),
      listTileTheme: const ListTileThemeData(
        iconColor: DaColors.textSoft,
        textColor: DaColors.text,
        subtitleTextStyle: TextStyle(
          fontFamily: DaFonts.body,
          fontSize: 13,
          color: DaColors.textSoft,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: DaColors.gold,
          foregroundColor: DaColors.goldInk,
          disabledBackgroundColor: DaColors.surfaceHigh,
          disabledForegroundColor: DaColors.textMuted,
          minimumSize: const Size(64, 50),
          shape: rounded14,
          textStyle: DaText.label.copyWith(fontSize: 16),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: DaColors.red,
          foregroundColor: Colors.white,
          elevation: 0,
          minimumSize: const Size(64, 48),
          shape: rounded14,
          textStyle: DaText.label.copyWith(fontSize: 16),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: DaColors.gold,
          side: const BorderSide(color: DaColors.goldDeep),
          minimumSize: const Size(64, 48),
          shape: rounded14,
          textStyle: DaText.label.copyWith(fontSize: 15),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: DaColors.redBright,
          textStyle: DaText.label.copyWith(fontSize: 15),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: DaColors.text),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: DaColors.surface,
        selectedColor: DaColors.redDeep,
        disabledColor: DaColors.surface,
        checkmarkColor: DaColors.redBright,
        side: const BorderSide(color: DaColors.line),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
        ),
        labelStyle: const TextStyle(
          fontFamily: DaFonts.body,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: DaColors.text,
        ),
        secondaryLabelStyle: const TextStyle(
          fontFamily: DaFonts.body,
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: DaColors.text,
        ),
        iconTheme: const IconThemeData(color: DaColors.textSoft, size: 18),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        showCheckmark: false,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: DaColors.surface,
        hintStyle: const TextStyle(color: DaColors.textMuted),
        labelStyle: const TextStyle(color: DaColors.textSoft),
        prefixIconColor: DaColors.textSoft,
        suffixIconColor: DaColors.textSoft,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          borderSide: const BorderSide(color: DaColors.line),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          borderSide: const BorderSide(color: DaColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          borderSide: const BorderSide(color: DaColors.gold, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          borderSide: const BorderSide(color: DaColors.danger),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          borderSide: const BorderSide(color: DaColors.danger, width: 1.4),
        ),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : DaColors.textSoft,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? DaColors.red
              : DaColors.surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? DaColors.red
              : DaColors.lineStrong,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? DaColors.red
              : Colors.transparent,
        ),
        side: const BorderSide(color: DaColors.lineStrong, width: 1.5),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? DaColors.red
              : DaColors.textSoft,
        ),
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: DaColors.red,
        linearTrackColor: DaColors.surfaceHigh,
        circularTrackColor: Colors.transparent,
      ),
      tabBarTheme: const TabBarThemeData(
        labelColor: DaColors.redBright,
        unselectedLabelColor: DaColors.textSoft,
        indicatorColor: DaColors.red,
        dividerColor: Colors.transparent,
        labelStyle: TextStyle(
          fontFamily: condensed,
          fontSize: 17,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
        unselectedLabelStyle: TextStyle(
          fontFamily: condensed,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.6,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: DaColors.bgRaised,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: DaColors.bgRaised,
        showDragHandle: true,
        dragHandleColor: DaColors.lineStrong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: DaColors.bgRaised,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: DaColors.line),
        ),
        titleTextStyle: const TextStyle(
          fontFamily: condensed,
          fontSize: 24,
          fontWeight: FontWeight.w800,
          color: DaColors.text,
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: DaColors.surfaceHigh,
        contentTextStyle: const TextStyle(
          fontFamily: DaFonts.body,
          color: DaColors.text,
          fontSize: 14,
        ),
        actionTextColor: DaColors.gold,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DaRadii.md),
          side: const BorderSide(color: DaColors.line),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: DaColors.bgRaised,
        indicatorColor: DaColors.redDeep,
        surfaceTintColor: Colors.transparent,
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? DaColors.redBright
                : DaColors.textSoft,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: DaFonts.body,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: states.contains(WidgetState.selected)
                ? DaColors.redBright
                : DaColors.textSoft,
          ),
        ),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: DaColors.surfaceHigh,
        surfaceTintColor: Colors.transparent,
      ),
      dropdownMenuTheme: const DropdownMenuThemeData(
        menuStyle: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(DaColors.surfaceHigh),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: DaColors.red,
        foregroundColor: Colors.white,
      ),
    );
  }
}
