import 'telemetry_sample.dart';
import 'run_metrics.dart';

enum RunGoalType {
  speed,
  distance;

  static RunGoalType fromName(String? value) {
    return RunGoalType.values.firstWhere(
      (type) => type.name == value,
      orElse: () => RunGoalType.speed,
    );
  }
}

class LoggedRun {
  LoggedRun({
    required this.id,
    required this.startTime,
    required this.targetSpeed,
    required this.maxSpeed,
    required this.totalTime,
    required this.totalDistance,
    required this.metrics,
    required this.samples,
    this.goalType = RunGoalType.speed,
    this.targetDistanceMeters,
    this.rolloutEnabled = false,
    this.rolloutDistanceMeters = defaultRolloutDistanceMeters,
    this.endReason,
    this.samplesComplete = true,
    double? rawTotalTime,
    double? rawTotalDistance,
  }) : rawTotalTime = rawTotalTime ?? totalTime,
       rawTotalDistance = rawTotalDistance ?? totalDistance;

  static const double defaultRolloutDistanceMeters = 0.3048;
  static const double quarterMileMeters = 402.336;
  static const double maxAcceptableGradePercent = 1.0;

  /// null when the grade could not be calculated.
  bool? get slopeAcceptable {
    final grade = metrics.averageGradePercent;
    if (grade == null) return null;
    return grade.abs() <= maxAcceptableGradePercent;
  }

  final String id;
  final DateTime startTime;
  final RunGoalType goalType;
  final double targetSpeed;
  final double? targetDistanceMeters;
  final bool rolloutEnabled;
  final double rolloutDistanceMeters;
  // Why the device finished the run: goal, timeout or stop. Null for older runs.
  final String? endReason;
  // False when the full-rate samples were not all received over BLE.
  final bool samplesComplete;
  final double maxSpeed;
  final double totalTime;
  final double totalDistance;
  final double rawTotalTime;
  final double rawTotalDistance;
  final RunMetrics metrics;
  final List<TelemetrySample> samples;

  Map<String, dynamic> toJson() => {
    'id': id,
    'startTime': startTime.toIso8601String(),
    'goalType': goalType.name,
    'targetSpeed': targetSpeed,
    if (targetDistanceMeters != null)
      'targetDistanceMeters': targetDistanceMeters,
    'rolloutEnabled': rolloutEnabled,
    'rolloutDistanceMeters': rolloutDistanceMeters,
    if (endReason != null) 'endReason': endReason,
    'samplesComplete': samplesComplete,
    'maxSpeed': maxSpeed,
    'totalTime': totalTime,
    'totalDistance': totalDistance,
    'rawTotalTime': rawTotalTime,
    'rawTotalDistance': rawTotalDistance,
    'metrics': metrics.toJson(),
    'samples': samples.map((sample) => sample.toJson()).toList(),
  };

  factory LoggedRun.fromJson(Map<String, dynamic> json) {
    double toDouble(dynamic value) {
      if (value is num) return value.toDouble();
      return double.tryParse(value.toString()) ?? 0.0;
    }

    List<TelemetrySample> parseSamples(dynamic raw) {
      if (raw is List) {
        return raw
            .whereType<Map<String, dynamic>>()
            .map(TelemetrySample.fromJson)
            .toList();
      }
      return const [];
    }

    return LoggedRun(
      id: json['id'] as String,
      startTime: DateTime.parse(json['startTime'] as String),
      goalType: RunGoalType.fromName(json['goalType']?.toString()),
      targetSpeed: toDouble(json['targetSpeed']),
      targetDistanceMeters: json['targetDistanceMeters'] == null
          ? null
          : toDouble(json['targetDistanceMeters']),
      rolloutEnabled: json['rolloutEnabled'] == true,
      rolloutDistanceMeters: json['rolloutDistanceMeters'] == null
          ? defaultRolloutDistanceMeters
          : toDouble(json['rolloutDistanceMeters']),
      endReason: json['endReason']?.toString(),
      samplesComplete: json['samplesComplete'] != false,
      maxSpeed: toDouble(json['maxSpeed']),
      totalTime: toDouble(json['totalTime']),
      totalDistance: toDouble(json['totalDistance']),
      rawTotalTime: json['rawTotalTime'] == null
          ? null
          : toDouble(json['rawTotalTime']),
      rawTotalDistance: json['rawTotalDistance'] == null
          ? null
          : toDouble(json['rawTotalDistance']),
      metrics: RunMetrics.fromJson(
        (json['metrics'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      samples: parseSamples(json['samples']),
    );
  }
}
