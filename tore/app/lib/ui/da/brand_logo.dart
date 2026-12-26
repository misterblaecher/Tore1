import 'package:flutter/material.dart';

import '../../theme/da.dart';

/// Le seul logo de TORÈ : même image au chargement, à la connexion et dans l'app.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
        'assets/branding/logo_fire.png',
        width: size,
        height: size,
        fit: BoxFit.contain,
        semanticLabel: 'TORÈ',
        errorBuilder: (_, __, ___) => Icon(
          Icons.local_fire_department,
          size: size * 0.7,
          color: DaColors.gold,
        ),
      );
}
