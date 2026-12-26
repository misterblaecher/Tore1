import 'package:flutter/material.dart';

import '../../theme/da.dart';

/// En-tête de section : « CE SOIR » + action rouge « Voir tout › ».
class DaSectionHeader extends StatelessWidget {
  const DaSectionHeader(
    this.title, {
    super.key,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.only(bottom: 12),
  });

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(title, style: DaText.section)),
          if (actionLabel != null && onAction != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      actionLabel!,
                      style: DaText.meta.copyWith(
                        color: DaColors.redBright,
                        fontWeight: FontWeight.w600,
                        fontSize: 14.5,
                      ),
                    ),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right,
                        size: 20, color: DaColors.redBright),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Grand titre d'écran en majuscules condensées.
class DaScreenTitle extends StatelessWidget {
  const DaScreenTitle(this.title, {super.key, this.subtitle, this.trailing});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: DaText.screenTitle),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(subtitle!, style: DaText.meta.copyWith(fontSize: 15)),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Pastille de filtre (Tout, Ce soir, Bars…). Active = fond braise + bord rouge.
class DaFilterPill extends StatelessWidget {
  const DaFilterPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = selected ? DaColors.redBright : DaColors.text;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(DaRadii.md),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              gradient: selected ? DaDecor.activeGradient : null,
              color: selected ? null : DaColors.surface,
              borderRadius: BorderRadius.circular(DaRadii.md),
              border: Border.all(
                color: selected ? DaColors.red : DaColors.line,
                width: selected ? 1.3 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon,
                      size: 19,
                      color: selected ? DaColors.redBright : DaColors.textSoft),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: DaText.body.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 14.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Badge « LIVE » rouge.
class DaLiveBadge extends StatelessWidget {
  const DaLiveBadge({super.key, this.label = 'LIVE'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: DaColors.red,
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
              color: DaColors.red.withValues(alpha: 0.45), blurRadius: 10),
        ],
      ),
      child: Text(
        label,
        style: DaText.label.copyWith(
            color: Colors.white, fontSize: 13, letterSpacing: 1),
      ),
    );
  }
}

/// Petit tag encadré (« TICKETS », « Entrée gratuite », modules).
class DaTag extends StatelessWidget {
  const DaTag({
    super.key,
    required this.label,
    this.icon,
    this.color = DaColors.textSoft,
    this.outlined = true,
  });

  final String label;
  final IconData? icon;
  final Color color;
  final bool outlined;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: DaColors.bgRaised.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(8),
        border: outlined ? Border.all(color: DaColors.line) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: DaText.small.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              fontSize: 12.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Bouton carré encadré d'or (cloche, réglages…) avec pastille optionnelle.
class DaIconBox extends StatelessWidget {
  const DaIconBox({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.badgeCount,
    this.size = 46,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final int? badgeCount;
  final double size;

  @override
  Widget build(BuildContext context) {
    final box = Material(
      color: DaColors.bgRaised,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DaRadii.md),
        side: BorderSide(color: DaColors.goldDeep.withValues(alpha: 0.8)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(DaRadii.md),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(icon, color: DaColors.text, size: size * 0.5),
        ),
      ),
    );
    final withBadge = Stack(
      clipBehavior: Clip.none,
      children: [
        box,
        if ((badgeCount ?? 0) > 0)
          Positioned(
            top: -6,
            right: -6,
            child: DaCountBadge(count: badgeCount!),
          ),
      ],
    );
    return tooltip == null
        ? withBadge
        : Tooltip(message: tooltip!, child: withBadge);
  }
}

/// Pastille rouge numérotée.
class DaCountBadge extends StatelessWidget {
  const DaCountBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DaColors.red,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: DaColors.bg, width: 2),
      ),
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(
          fontFamily: DaFonts.body,
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Avatar rond avec anneau rouge lumineux (maquette Profil).
class DaAvatar extends StatelessWidget {
  const DaAvatar({
    super.key,
    required this.name,
    this.imageUrl,
    this.size = 48,
    this.glow = false,
    this.ringColor = DaColors.red,
  });

  final String name;
  final String? imageUrl;
  final double size;
  final bool glow;
  final Color ringColor;

  String get _initial {
    final trimmed = name.trim();
    return trimmed.isEmpty ? 'T' : trimmed.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim() ?? '';
    final hasImage = url.isNotEmpty;
    final fallback = Container(
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          colors: [Color(0xFF3A0B12), DaColors.surface],
        ),
      ),
      child: Text(
        _initial,
        style: TextStyle(
          fontFamily: DaFonts.display,
          fontWeight: FontWeight.w800,
          fontSize: size * 0.42,
          color: DaColors.goldBright,
        ),
      ),
    );
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size > 70 ? 3 : 2),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ringColor,
        boxShadow: glow
            ? [
                BoxShadow(
                  color: ringColor.withValues(alpha: 0.55),
                  blurRadius: size * 0.35,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
      child: ClipOval(
        child: hasImage
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => fallback,
              )
            : fallback,
      ),
    );
  }
}

/// Ligne d'info avec icône (lieu, horaire, distance).
class DaMetaRow extends StatelessWidget {
  const DaMetaRow({
    super.key,
    required this.icon,
    required this.text,
    this.color = DaColors.textSoft,
    this.maxLines = 1,
  });

  final IconData icon;
  final String text;
  final Color color;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: DaText.meta.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}

/// Carte de base DA (surface sombre, bord fin, option bord doré).
class DaCard extends StatelessWidget {
  const DaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.highlight = false,
    this.radius = 16,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool highlight;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Container(
      decoration: DaDecor.card(highlight: highlight, radius: radius),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: onTap == null
            ? content
            : InkWell(
                borderRadius: BorderRadius.circular(radius),
                onTap: onTap,
                child: content,
              ),
      ),
    );
  }
}

/// État vide / erreur cohérent avec la DA.
class DaEmptyState extends StatelessWidget {
  const DaEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return DaCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 26),
      child: Column(
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: DaColors.redInk,
              border: Border.all(color: DaColors.redDeep),
            ),
            child: Icon(icon, size: 28, color: DaColors.redBright),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: DaText.body.copyWith(fontWeight: FontWeight.w600),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(message!, textAlign: TextAlign.center, style: DaText.meta),
          ],
          if (action != null) ...[
            const SizedBox(height: 16),
            action!,
          ],
        ],
      ),
    );
  }
}

/// Bouton compact (« VOIR DÉTAILS », « CRÉER UN EVENT »).
class DaButton extends StatelessWidget {
  const DaButton.outlineGold({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : _kind = _DaButtonKind.outlineGold;

  const DaButton.red({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : _kind = _DaButtonKind.red;

  const DaButton.gold({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : _kind = _DaButtonKind.gold;

  const DaButton.ghost({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  }) : _kind = _DaButtonKind.ghost;

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final _DaButtonKind _kind;

  @override
  Widget build(BuildContext context) {
    final (Color bg, Color fg, Color border) = switch (_kind) {
      _DaButtonKind.outlineGold => (
          DaColors.goldInk.withValues(alpha: 0.6),
          DaColors.gold,
          DaColors.goldDeep
        ),
      _DaButtonKind.red => (DaColors.redDeep, Colors.white, DaColors.red),
      _DaButtonKind.gold => (DaColors.gold, DaColors.goldInk, DaColors.gold),
      _DaButtonKind.ghost => (DaColors.surface, DaColors.text, DaColors.line),
    };
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onPressed,
        child: Container(
          height: 44,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: fg),
                const SizedBox(width: 8),
              ],
              Text(
                label.toUpperCase(),
                style: DaText.label.copyWith(color: fg, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum _DaButtonKind { outlineGold, red, gold, ghost }
