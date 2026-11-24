import 'package:flutter/material.dart';

class RunCompletionCinematicOverlay extends StatelessWidget {
  const RunCompletionCinematicOverlay({
    super.key,
    required this.progress,
    required this.maxSpeed,
    required this.elapsedTime,
    required this.distance,
    this.onDismissRequested,
  });

  final double progress;
  final double maxSpeed;
  final double elapsedTime;
  final double distance;
  final VoidCallback? onDismissRequested;

  static const String frogSilhouetteAssetPath =
      'assets/icons/frog_silhouette.png';

  @override
  Widget build(BuildContext context) {
    final t = progress.clamp(0.0, 1.0).toDouble();
    const crestMotionFraction = 0.26; // 2600ms out of 10000ms total.
    final crestT = (t / crestMotionFraction).clamp(0.0, 1.0).toDouble();

    final fadeIn = _interval(crestT, 0.0, 0.07);
    final fadeOut = 1.0 - _interval(t, 0.80, 1.0);
    final overlayAlpha = (fadeIn * fadeOut).clamp(0.0, 1.0);

    final headlineIn =
      Curves.easeOutBack.transform(_interval(crestT, 0.03, 0.30));
    final crestLift =
      Curves.easeOutCubic.transform(_interval(crestT, 0.0, 0.20));
    final metricsIn =
      Curves.easeOutCubic.transform(_interval(crestT, 0.16, 0.52));

    final content = Opacity(
      opacity: overlayAlpha,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    const Color(0xFF101113).withValues(alpha: 0.86),
                    const Color(0xFF050506).withValues(alpha: 0.94),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: Center(
              child: Transform.translate(
                  offset: Offset(0, 22 * (1 - crestLift)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildCrest(headlineIn, crestT),
                    const SizedBox(height: 16),
                    Text(
                      'RUN COMPLETE',
                      style: TextStyle(
                        color: const Color(0xFFFAFAFA),
                        fontSize: 34,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 3.2,
                        shadows: [
                          Shadow(
                            color: Colors.white.withValues(alpha: 0.30 * overlayAlpha),
                            blurRadius: 18,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Telemetry locked and final metrics captured',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: const Color(0xFFE0E0E0).withValues(alpha: 0.86 * overlayAlpha),
                        fontSize: 13,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 22),
                    Opacity(
                      opacity: metricsIn,
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          _MetricPill(
                            label: 'MAX SPEED',
                            value: '${maxSpeed.toStringAsFixed(1)} km/h',
                          ),
                          _MetricPill(
                            label: 'TIME',
                            value: '${elapsedTime.toStringAsFixed(2)} s',
                          ),
                          _MetricPill(
                            label: 'DISTANCE',
                            value: '${distance.toStringAsFixed(1)} m',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (onDismissRequested == null) {
      return content;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onDismissRequested,
      child: content,
    );
  }

  Widget _buildCrest(double headlineIn, double t) {
    final crestScale =
        (0.72 + (headlineIn * 0.42) - (_interval(t, 0.50, 1.0) * 0.14))
            .clamp(0.72, 1.05);

    return Transform.scale(
      scale: crestScale,
      child: Container(
        width: 94,
        height: 94,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF0D0F10),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.45),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: 0.12),
              blurRadius: 24,
              spreadRadius: 1,
            ),
          ],
        ),
        child: const Center(
          child: SizedBox(width: 48, height: 48, child: _FrogAssetMark()),
        ),
      ),
    );
  }

  double _interval(double value, double begin, double end) {
    if (value <= begin) {
      return 0;
    }
    if (value >= end) {
      return 1;
    }
    return (value - begin) / (end - begin);
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0B0C).withValues(alpha: 0.9),
        border: Border.all(color: Colors.white.withValues(alpha: 0.32), width: 1.1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.34),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.66),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFFF2F2F2),
              fontSize: 16,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class _FrogAssetMark extends StatelessWidget {
  const _FrogAssetMark();

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      RunCompletionCinematicOverlay.frogSilhouetteAssetPath,
      fit: BoxFit.contain,
      color: const Color(0xFFF0F0F0),
      colorBlendMode: BlendMode.srcIn,
      errorBuilder: (context, error, stackTrace) {
        return CustomPaint(
          painter: _FrogAssetPlaceholderPainter(),
        );
      },
    );
  }
}

class _FrogAssetPlaceholderPainter extends CustomPainter {
  const _FrogAssetPlaceholderPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFF0F0F0).withValues(alpha: 0.70);

    final body = Path()
      ..moveTo(size.width * 0.18, size.height * 0.72)
      ..lineTo(size.width * 0.50, size.height * 0.20)
      ..lineTo(size.width * 0.82, size.height * 0.72)
      ..close();
    canvas.drawPath(body, stroke);

    final textPainter = TextPainter(
      text: const TextSpan(
        text: 'FROG',
        style: TextStyle(
          color: Color(0xFFEDEDED),
          fontSize: 9,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.0,
        ),
      ),
      textDirection: TextDirection.ltr,
      textAlign: TextAlign.center,
    )..layout(maxWidth: size.width);

    textPainter.paint(
      canvas,
      Offset((size.width - textPainter.width) / 2, size.height * 0.45),
    );
  }

  @override
  bool shouldRepaint(covariant _FrogAssetPlaceholderPainter oldDelegate) {
    return false;
  }
}
