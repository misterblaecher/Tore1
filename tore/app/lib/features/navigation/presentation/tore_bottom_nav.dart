import 'package:flutter/material.dart';

import '../../../theme/da.dart';
import 'shell_tab_provider.dart';

/// Barre du bas des maquettes : 4 onglets + gros bouton Scanner au centre.
class ToreBottomNav extends StatelessWidget {
  const ToreBottomNav({
    super.key,
    required this.selected,
    required this.onSelect,
  });

  final ShellTab selected;
  final ValueChanged<ShellTab> onSelect;

  static const double barHeight = 76;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      decoration: const BoxDecoration(
        color: DaColors.bgRaised,
        border: Border(top: BorderSide(color: DaColors.line)),
      ),
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SizedBox(
        height: barHeight,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Row(
              children: [
                _tab(ShellTab.home, 'Accueil', Icons.home_outlined,
                    Icons.home_rounded, 'nav-accueil'),
                _tab(ShellTab.soirees, 'Soirées', Icons.event_outlined,
                    Icons.event, 'nav-soirees'),
                const Expanded(child: SizedBox.shrink()),
                _tab(ShellTab.bars, 'Bars', Icons.local_bar_outlined,
                    Icons.local_bar, 'nav-bars'),
                _tab(ShellTab.profil, 'Profil', Icons.person_outline,
                    Icons.person, 'nav-profil'),
              ],
            ),
            Positioned(
              top: -14,
              child: _ScanButton(
                selected: selected == ShellTab.scanner,
                onTap: () => onSelect(ShellTab.scanner),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(ShellTab tab, String label, IconData icon, IconData activeIcon,
      String key) {
    final isSelected = selected == tab;
    final color = isSelected ? DaColors.redBright : DaColors.textSoft;
    return Expanded(
      child: Semantics(
        button: true,
        selected: isSelected,
        label: label,
        excludeSemantics: true,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: ValueKey(key),
              borderRadius: BorderRadius.circular(DaRadii.md),
              onTap: () => onSelect(tab),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  gradient: isSelected ? DaDecor.activeGradient : null,
                  borderRadius: BorderRadius.circular(DaRadii.md),
                  border: isSelected
                      ? Border.all(
                          color: DaColors.red.withValues(alpha: 0.45))
                      : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(isSelected ? activeIcon : icon, color: color, size: 25),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.fade,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: DaFonts.body,
                        fontSize: 12.5,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Scanner un QR TORÈ',
      excludeSemantics: true,
      child: GestureDetector(
        key: const ValueKey('nav-scanner'),
        onTap: onTap,
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const RadialGradient(
              center: Alignment(0, -0.3),
              radius: 0.9,
              colors: [Color(0xFFE53048), Color(0xFF8E1022), Color(0xFF4A0A13)],
              stops: [0, 0.7, 1],
            ),
            border: Border.all(
              color: selected
                  ? DaColors.goldBright
                  : DaColors.redBright.withValues(alpha: 0.85),
              width: 2,
            ),
            boxShadow: [
              BoxShadow(
                color: DaColors.red.withValues(alpha: selected ? 0.7 : 0.45),
                blurRadius: selected ? 26 : 18,
                spreadRadius: 1,
              ),
            ],
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 30),
              SizedBox(height: 2),
              Text(
                'Scanner',
                style: TextStyle(
                  fontFamily: DaFonts.body,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
