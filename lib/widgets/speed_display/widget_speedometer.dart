import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'speed_display_visual_theme.dart';

class WidgetSpeedometer extends StatelessWidget {
  const WidgetSpeedometer({
    super.key,
    required this.currentSpeed,
    required this.targetSpeed,
    this.accentColor,
    this.minMaxSpeed = 120.0,
    this.animationDuration = const Duration(milliseconds: 300),
    this.speedUnit = 'km/h',
    this.targetLabel,
  });

  final double currentSpeed;
  final double targetSpeed;
  final Color? accentColor;
  final double minMaxSpeed;
  final Duration animationDuration;
  final String speedUnit;
  final String? targetLabel;

  @override
  Widget build(BuildContext context) {
    final visual = SpeedDisplayVisualTheme.of(context);
    final maxSpeed = math.max(targetSpeed * 1.2, minMaxSpeed);
    final speedPercent = (currentSpeed / maxSpeed).clamp(0.0, 1.0);
    final targetPercent = (targetSpeed / maxSpeed).clamp(0.0, 1.0);
    final accent = accentColor ?? visual.stateTiming;
    final progressColor = _progressTone(
      percent: speedPercent,
      accent: accent,
      visual: visual,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                currentSpeed.toStringAsFixed(0),
                style: TextStyle(
                  color: visual.textStrong,
                  fontWeight: FontWeight.w700,
                  fontSize: 68,
                  height: 1.0,
                  letterSpacing: -1.6,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                speedUnit,
                style: TextStyle(
                  color: visual.textMuted,
                  fontWeight: FontWeight.w500,
                  fontSize: 15,
                  letterSpacing: 0.7,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Text(
                targetLabel ??
                    'TARGET ${targetSpeed.toStringAsFixed(0)} $speedUnit',
                style: TextStyle(
                  color: visual.textMuted,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            height: 56,
            decoration: BoxDecoration(
              color: visual.surfaceSecondary,
              border: Border.all(color: visual.strokeSoft, width: 1),
            ),
            child: Stack(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    return AnimatedContainer(
                      duration: animationDuration,
                      curve: Curves.easeOut,
                      width: constraints.maxWidth * speedPercent,
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [
                            progressColor.withValues(alpha: 0.22),
                            progressColor.withValues(alpha: 0.52),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                if (targetSpeed > 0)
                  Positioned.fill(
                    child: Align(
                      alignment: Alignment(-1 + (targetPercent * 2), 0),
                      child: Container(
                        width: 2,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.86),
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.42),
                              blurRadius: 10,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                Positioned.fill(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: List.generate(9, (index) {
                      return Container(
                        width: 1,
                        height: index.isEven ? 24 : 14,
                        margin: const EdgeInsets.symmetric(vertical: 16),
                        color: visual.strokeHairline,
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '0',
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  '${(maxSpeed / 4).toInt()}',
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  '${(maxSpeed / 2).toInt()}',
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  '${(maxSpeed * 3 / 4).toInt()}',
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
                Text(
                  '${maxSpeed.toInt()}',
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _progressTone({
    required double percent,
    required Color accent,
    required SpeedDisplayVisualTheme visual,
  }) {
    if (percent < 0.55) {
      return Color.lerp(visual.textMedium, accent, 0.18) ?? visual.textMedium;
    }
    if (percent < 0.85) {
      return Color.lerp(visual.textMedium, accent, 0.42) ?? accent;
    }
    return Color.lerp(accent, visual.stateError, 0.34) ?? visual.stateError;
  }
}
