class RunMetrics {
  RunMetrics({
    this.zeroTo50,
    this.zeroToTarget,
    this.zeroTo60Mph,
    this.quarterMileTime,
    this.quarterMileTrapSpeed,
    this.rolloutTime,
    this.targetDistanceTime,
    this.targetDistanceTrapSpeed,
    this.elevationChangeMeters,
    this.averageGradePercent,
  });

  final double? zeroTo50;
  final double? zeroToTarget;
  final double? zeroTo60Mph;
  final double? quarterMileTime;
  final double? quarterMileTrapSpeed;
  final double? rolloutTime;
  final double? targetDistanceTime;
  final double? targetDistanceTrapSpeed;
  final double? elevationChangeMeters;
  final double? averageGradePercent;

  Map<String, dynamic> toJson() => {
    if (zeroTo50 != null) 'zeroTo50': zeroTo50,
    if (zeroToTarget != null) 'zeroToTarget': zeroToTarget,
    if (zeroTo60Mph != null) 'zeroTo60Mph': zeroTo60Mph,
    if (quarterMileTime != null) 'quarterMileTime': quarterMileTime,
    if (quarterMileTrapSpeed != null)
      'quarterMileTrapSpeed': quarterMileTrapSpeed,
    if (rolloutTime != null) 'rolloutTime': rolloutTime,
    if (targetDistanceTime != null) 'targetDistanceTime': targetDistanceTime,
    if (targetDistanceTrapSpeed != null)
      'targetDistanceTrapSpeed': targetDistanceTrapSpeed,
    if (elevationChangeMeters != null)
      'elevationChangeMeters': elevationChangeMeters,
    if (averageGradePercent != null) 'averageGradePercent': averageGradePercent,
  };

  factory RunMetrics.fromJson(Map<String, dynamic> json) {
    double? parseDouble(dynamic value) {
      if (value == null) return null;
      if (value is num) return value.toDouble();
      return double.tryParse(value.toString());
    }

    return RunMetrics(
      zeroTo50: parseDouble(json['zeroTo50']),
      zeroToTarget: parseDouble(json['zeroToTarget']),
      zeroTo60Mph: parseDouble(json['zeroTo60Mph']),
      quarterMileTime: parseDouble(json['quarterMileTime']),
      quarterMileTrapSpeed: parseDouble(json['quarterMileTrapSpeed']),
      rolloutTime: parseDouble(json['rolloutTime']),
      targetDistanceTime: parseDouble(json['targetDistanceTime']),
      targetDistanceTrapSpeed: parseDouble(json['targetDistanceTrapSpeed']),
      elevationChangeMeters: parseDouble(json['elevationChangeMeters']),
      averageGradePercent: parseDouble(json['averageGradePercent']),
    );
  }
}
