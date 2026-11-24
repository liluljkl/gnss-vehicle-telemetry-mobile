class TelemetrySample {
  TelemetrySample({
    required this.elapsedTime,
    required this.speedKmh,
    required this.distanceMeters,
    required this.acceleration,
    this.confidence,
    this.rawSpeedKmh,
    this.velDownMs,
    this.altitudeMeters,
  });

  final double elapsedTime;
  final double speedKmh;
  final double distanceMeters;
  final double acceleration;
  final double? confidence;

  /// Unfiltered GNSS ground speed from the device buffer. Only used while
  /// analysing a received run; not persisted.
  final double? rawSpeedKmh;

  /// GNSS down velocity (m/s) from the device buffer; not persisted.
  final double? velDownMs;

  /// Altitude relative to the first sample of the run, in metres.
  final double? altitudeMeters;

  TelemetrySample withAltitude(double altitude) => TelemetrySample(
        elapsedTime: elapsedTime,
        speedKmh: speedKmh,
        distanceMeters: distanceMeters,
        acceleration: acceleration,
        confidence: confidence,
        rawSpeedKmh: rawSpeedKmh,
        velDownMs: velDownMs,
        altitudeMeters: altitude,
      );

  Map<String, dynamic> toJson() => {
        'elapsedTime': elapsedTime,
        'speedKmh': speedKmh,
        'distanceMeters': distanceMeters,
        'acceleration': acceleration,
        if (confidence != null) 'confidence': confidence,
        if (altitudeMeters != null) 'altitudeMeters': altitudeMeters,
      };

  factory TelemetrySample.fromJson(Map<String, dynamic> json) {
    double parseDouble(dynamic value) {
      if (value is num) return value.toDouble();
      return double.tryParse(value.toString()) ?? 0.0;
    }

    return TelemetrySample(
      elapsedTime: parseDouble(json['elapsedTime']),
      speedKmh: parseDouble(json['speedKmh']),
      distanceMeters: parseDouble(json['distanceMeters']),
      acceleration: parseDouble(json['acceleration']),
      confidence: json.containsKey('confidence')
          ? parseDouble(json['confidence'])
          : null,
      altitudeMeters: json.containsKey('altitudeMeters')
          ? parseDouble(json['altitudeMeters'])
          : null,
    );
  }
}
