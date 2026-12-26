import 'package:flutter/material.dart';

import '../../theme/da.dart';

class ServiceLimitedBanner extends StatelessWidget {
  const ServiceLimitedBanner({super.key, required this.message, this.padding});

  final String message;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final child = Material(
      color: DaColors.redInk,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: DaColors.redDeep),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.lock_clock_outlined, color: DaColors.redBright),
            const SizedBox(width: 8),
            Expanded(child: Text(message, style: DaText.body)),
          ],
        ),
      ),
    );

    if (padding == null) return child;
    return Padding(padding: padding!, child: child);
  }
}
