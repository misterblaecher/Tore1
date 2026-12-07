import 'package:flutter/material.dart';

import '../theme/da.dart';

/// Couche de compatibilité : les écrans existants utilisent ces classes.
/// Toutes les valeurs pointent vers la DA unique (`theme/da.dart`).
class AppColors {
  static const accent = DaColors.gold;
  static const accentSoft = Color(0x33E2AC4E);
  static const surface = DaColors.surface;
  static const cardBorder = DaColors.line;
  static const success = DaColors.success;
  static const warning = DaColors.warning;

  static const backgroundPrimary = DaColors.bg;
  static const accentGold = DaColors.gold;
  static const accentRed = DaColors.red;
  static const accentAmber = DaColors.warning;
  static const solarBackground = backgroundPrimary;
  static const solarGold = accentGold;
  static const solarRed = accentRed;
  static const solarRedSoft = Color(0x40E0243C);

  static BoxDecoration get solarCardDecoration => DaDecor.card();

  static BoxDecoration get solarHaloBackground => DaDecor.emberBackground;
}

class AppSpacing {
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

class AppRadii {
  static const sm = 10.0;
  static const md = 16.0;
  static const lg = 22.0;
}

class AppTextStyles {
  static const sectionTitle = DaText.section;
  static const massiveTitle = DaText.screenTitle;
  static const muted = DaText.meta;
}

class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.icon,
      this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      onPressed: loading ? null : onPressed,
      icon: loading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: DaColors.goldInk))
          : Icon(icon ?? Icons.arrow_forward),
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: DaColors.gold,
        foregroundColor: DaColors.goldInk,
        minimumSize: const Size.fromHeight(52),
      ),
    );
  }
}

class ToreButton extends StatelessWidget {
  const ToreButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : secondary = false;

  const ToreButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  })  : secondary = true,
        loading = false;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    if (secondary) {
      return OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon ?? Icons.chevron_right),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: DaColors.goldDeep),
          foregroundColor: DaColors.gold,
          minimumSize: const Size.fromHeight(50),
        ),
        label: Text(label),
      );
    }
    return PrimaryButton(
        label: label, onPressed: onPressed, icon: icon, loading: loading);
  }
}

class SolarPrimaryButton extends StatelessWidget {
  const SolarPrimaryButton(
      {super.key,
      required this.label,
      required this.onPressed,
      this.icon,
      this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return PrimaryButton(
        label: label, onPressed: onPressed, icon: icon, loading: loading);
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(
      {super.key, required this.label, required this.onPressed, this.icon});

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon ?? Icons.chevron_right),
      label: Text(label),
    );
  }
}

class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: DaDecor.card(),
      padding: const EdgeInsets.all(AppSpacing.md),
      child: child,
    );
  }
}

class ToreCard extends StatelessWidget {
  const ToreCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(AppSpacing.md)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) =>
      SolarCard(padding: padding, child: child);
}

class SolarCard extends StatelessWidget {
  const SolarCard(
      {super.key,
      required this.child,
      this.padding = const EdgeInsets.all(AppSpacing.md)});

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppColors.solarCardDecoration,
      child: Padding(padding: padding, child: child),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
        child: Text(text, style: AppTextStyles.sectionTitle),
      );
}

class ToreSectionHeader extends StatelessWidget {
  const ToreSectionHeader(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) =>
      SolarSectionTitle(text, trailing: trailing);
}

class AppChip extends StatelessWidget {
  const AppChip({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label),
      backgroundColor: color ?? DaColors.surfaceHigh,
      side: const BorderSide(color: DaColors.line),
    );
  }
}

class SolarChip extends StatelessWidget {
  const SolarChip({super.key, required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => AppChip(label: label, color: color);
}

class SolarSectionTitle extends StatelessWidget {
  const SolarSectionTitle(this.text, {super.key, this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(child: Text(text, style: DaText.section)),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class SolarBackground extends StatelessWidget {
  const SolarBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: AppColors.solarHaloBackground,
      child: child,
    );
  }
}

class HaloBackground extends StatelessWidget {
  const HaloBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SolarBackground(child: child);
}

class AuthRequiredNotice extends StatelessWidget {
  const AuthRequiredNotice({super.key, required this.message, this.onLogin});

  final String message;
  final VoidCallback? onLogin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: AppColors.solarCardDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Connecte-toi pour continuer',
              style: DaText.cardTitle.copyWith(fontSize: 19)),
          const SizedBox(height: 6),
          Text(message, style: AppTextStyles.muted),
          if (onLogin != null) ...[
            const SizedBox(height: 10),
            PrimaryButton(
                label: 'Créer un compte / Se connecter',
                onPressed: onLogin,
                icon: Icons.lock_open),
          ],
        ],
      ),
    );
  }
}
