import 'package:flutter/material.dart';

@immutable
class SpeedDisplayVisualTheme extends ThemeExtension<SpeedDisplayVisualTheme> {
  const SpeedDisplayVisualTheme({
    this.canvas = const Color(0xFF070809),
    this.surfacePrimary = const Color(0xFF0D0F11),
    this.surfaceSecondary = const Color(0xFF13161A),
    this.surfaceRaised = const Color(0xFF181B1F),
    this.textStrong = const Color(0xFFF5F5F5),
    this.textMedium = const Color(0xFFD9D9D9),
    this.textMuted = const Color(0xFFA9A9A9),
    this.strokeStrong = const Color(0x73FFFFFF),
    this.strokeSoft = const Color(0x2FFFFFFF),
    this.strokeHairline = const Color(0x1FFFFFFF),
    this.shadow = const Color(0x7A000000),
    this.stateIdle = const Color(0xFF8D8D8D),
    this.stateReady = const Color(0xFFE2B85F),
    this.stateTiming = const Color(0xFF8EBC8D),
    this.stateFinished = const Color(0xFFCFCFCF),
    this.stateError = const Color(0xFFD78A8A),
  });

  final Color canvas;
  final Color surfacePrimary;
  final Color surfaceSecondary;
  final Color surfaceRaised;
  final Color textStrong;
  final Color textMedium;
  final Color textMuted;
  final Color strokeStrong;
  final Color strokeSoft;
  final Color strokeHairline;
  final Color shadow;
  final Color stateIdle;
  final Color stateReady;
  final Color stateTiming;
  final Color stateFinished;
  final Color stateError;

  static SpeedDisplayVisualTheme of(BuildContext context) {
    return Theme.of(context).extension<SpeedDisplayVisualTheme>() ??
        const SpeedDisplayVisualTheme();
  }

  @override
  SpeedDisplayVisualTheme copyWith({
    Color? canvas,
    Color? surfacePrimary,
    Color? surfaceSecondary,
    Color? surfaceRaised,
    Color? textStrong,
    Color? textMedium,
    Color? textMuted,
    Color? strokeStrong,
    Color? strokeSoft,
    Color? strokeHairline,
    Color? shadow,
    Color? stateIdle,
    Color? stateReady,
    Color? stateTiming,
    Color? stateFinished,
    Color? stateError,
  }) {
    return SpeedDisplayVisualTheme(
      canvas: canvas ?? this.canvas,
      surfacePrimary: surfacePrimary ?? this.surfacePrimary,
      surfaceSecondary: surfaceSecondary ?? this.surfaceSecondary,
      surfaceRaised: surfaceRaised ?? this.surfaceRaised,
      textStrong: textStrong ?? this.textStrong,
      textMedium: textMedium ?? this.textMedium,
      textMuted: textMuted ?? this.textMuted,
      strokeStrong: strokeStrong ?? this.strokeStrong,
      strokeSoft: strokeSoft ?? this.strokeSoft,
      strokeHairline: strokeHairline ?? this.strokeHairline,
      shadow: shadow ?? this.shadow,
      stateIdle: stateIdle ?? this.stateIdle,
      stateReady: stateReady ?? this.stateReady,
      stateTiming: stateTiming ?? this.stateTiming,
      stateFinished: stateFinished ?? this.stateFinished,
      stateError: stateError ?? this.stateError,
    );
  }

  @override
  SpeedDisplayVisualTheme lerp(
    ThemeExtension<SpeedDisplayVisualTheme>? other,
    double t,
  ) {
    if (other is! SpeedDisplayVisualTheme) {
      return this;
    }

    return SpeedDisplayVisualTheme(
      canvas: Color.lerp(canvas, other.canvas, t) ?? canvas,
      surfacePrimary:
          Color.lerp(surfacePrimary, other.surfacePrimary, t) ?? surfacePrimary,
      surfaceSecondary: Color.lerp(surfaceSecondary, other.surfaceSecondary, t) ??
          surfaceSecondary,
      surfaceRaised:
          Color.lerp(surfaceRaised, other.surfaceRaised, t) ?? surfaceRaised,
      textStrong: Color.lerp(textStrong, other.textStrong, t) ?? textStrong,
      textMedium: Color.lerp(textMedium, other.textMedium, t) ?? textMedium,
      textMuted: Color.lerp(textMuted, other.textMuted, t) ?? textMuted,
      strokeStrong: Color.lerp(strokeStrong, other.strokeStrong, t) ?? strokeStrong,
      strokeSoft: Color.lerp(strokeSoft, other.strokeSoft, t) ?? strokeSoft,
      strokeHairline:
          Color.lerp(strokeHairline, other.strokeHairline, t) ?? strokeHairline,
      shadow: Color.lerp(shadow, other.shadow, t) ?? shadow,
      stateIdle: Color.lerp(stateIdle, other.stateIdle, t) ?? stateIdle,
      stateReady: Color.lerp(stateReady, other.stateReady, t) ?? stateReady,
      stateTiming: Color.lerp(stateTiming, other.stateTiming, t) ?? stateTiming,
      stateFinished:
          Color.lerp(stateFinished, other.stateFinished, t) ?? stateFinished,
      stateError: Color.lerp(stateError, other.stateError, t) ?? stateError,
    );
  }
}
