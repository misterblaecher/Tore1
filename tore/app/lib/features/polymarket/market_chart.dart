import 'package:flutter/material.dart';

import '../../theme/da.dart';

/// Courbe de la part du OUI, Pick après Pick, sur une échelle fixe 0–100 %.
class MarketChart extends StatelessWidget {
  const MarketChart({super.key, required this.values});

  /// Valeurs entre 0 et 1, de la plus ancienne à la plus récente.
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return SizedBox(
        height: 90,
        child: Center(
          child: Text(
            'La courbe apparaîtra dès les premiers Picks.',
            style: DaText.small,
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final first = (values.first * 100).round();
    final last = (values.last * 100).round();
    return Semantics(
      label: 'Évolution du OUI : de $first à $last pour cent',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 140,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('100 %', style: DaText.small),
                Text('50 %', style: DaText.small),
                Text('0 %', style: DaText.small),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 140,
              child: CustomPaint(painter: _MarketChartPainter(values)),
            ),
          ),
        ],
      ),
    );
  }
}

class _MarketChartPainter extends CustomPainter {
  const _MarketChartPainter(this.values);

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    // Les libellés de l'axe font ~16 px : on aligne les lignes sur leur centre.
    const pad = 8.0;
    final height = size.height - pad * 2;
    double y(double value) => pad + (1 - value.clamp(0.0, 1.0)) * height;

    final grid = Paint()
      ..color = DaColors.line
      ..strokeWidth = 1;
    for (final level in const [0.0, 0.5, 1.0]) {
      canvas.drawLine(Offset(0, y(level)), Offset(size.width, y(level)), grid);
    }

    final width = size.width - 6;
    final line = Path()..moveTo(0, y(values.first));
    for (var i = 1; i < values.length; i++) {
      line.lineTo(i / (values.length - 1) * width, y(values[i]));
    }
    final area = Path.from(line)
      ..lineTo(width, y(0))
      ..lineTo(0, y(0))
      ..close();
    canvas.drawPath(
      area,
      Paint()..color = DaColors.gold.withValues(alpha: 0.12),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = DaColors.gold
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(
      Offset(width, y(values.last)),
      5,
      Paint()..color = DaColors.goldBright,
    );
  }

  @override
  bool shouldRepaint(_MarketChartPainter oldDelegate) =>
      oldDelegate.values != values;
}
