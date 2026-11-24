import 'dart:math' as math;

import 'package:flutter/material.dart';

class TelemetryLineFieldPainter extends CustomPainter {
  const TelemetryLineFieldPainter({
    required this.strokeColor,
    required this.phase,
  });

  final Color strokeColor;
  final double phase;

  static const int _lineCount = 22;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;

    final t = phase * math.pi * 2;
    final lineLength = math.sqrt(
          (size.width * size.width) + (size.height * size.height),
        ) *
        1.9;
    final spacing = size.height / (_lineCount - 2);
    final driftDistance = size.height + 140;

    for (var i = 0; i < _lineCount; i++) {
      final base = i * 0.37;
      final seed = (((i * 1103515245) + 12345) & 0x7fffffff) / 0x7fffffff;
      final directionY = seed > 0.5 ? 1.0 : -1.0;
      final directionX = ((seed * 11).floor().isEven) ? 1.0 : -1.0;
      final speedFactor = 0.24 + (seed * 0.44);
      final baseY = (-60 + (i * spacing));
      final movingY = (baseY +
          (phase * driftDistance * directionY * speedFactor) +
          ((i % 3) * 18)) %
        driftDistance;
      final y = movingY - 70;

      final skew =
          (-0.24 + ((i % 6) * 0.085)) + (math.sin(base + (t * 0.32)) * 0.03);
      final dx = lineLength;
      final dy = lineLength * skew;

      final alpha = 0.03 + (0.035 * (0.5 + 0.5 * math.sin(base + (t * 0.42))));
      paint
        ..strokeWidth = i.isEven ? 1.0 : 0.8
        ..color = strokeColor.withValues(alpha: alpha.clamp(0.02, 0.075));

      final start = Offset(
        (-size.width * 0.55) + (phase * 30 * directionX * speedFactor),
        y,
      );
      canvas.drawLine(
        start,
        Offset(start.dx + dx, start.dy + dy),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant TelemetryLineFieldPainter oldDelegate) {
    return oldDelegate.strokeColor != strokeColor || oldDelegate.phase != phase;
  }
}
