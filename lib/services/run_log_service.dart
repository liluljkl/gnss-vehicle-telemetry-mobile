import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../models/logged_run.dart';
import '../models/run_metrics.dart';
import '../models/telemetry_sample.dart';
import 'ble_service.dart';
import 'sqlite_service.dart';

class RunLogService extends ChangeNotifier {
  RunLogService() {
    _sqliteService = SqliteService();
  }

  late final SqliteService _sqliteService;
  BleService? _bleService;
  VoidCallback? _bleListener;
  StreamSubscription<RunBufferEvent>? _runBufferSubscription;
  // Phone time when the device entered TIMING
  DateTime? _runStartTime;
  _RunBufferReception? _bufferReception;
  Timer? _bufferTimeoutTimer;
  final List<LoggedRun> _runs = [];
  bool _isLoadingRuns = false;

  // Cache DateFormat
  static final DateFormat _runIdFormatter = DateFormat('yyyyMMdd_HHmmss');
  static const Duration _bufferTransferTimeout = Duration(seconds: 5);

  List<LoggedRun> get runs => List.unmodifiable(_runs);
  bool get isLoading => _isLoadingRuns;

  Future<void> attach(BleService service) async {
    if (_bleService == service) {
      return;
    }

    if (_bleListener != null && _bleService != null) {
      _bleService!.removeListener(_bleListener!);
    }
    await _runBufferSubscription?.cancel();

    _bleService = service;
    _bleListener = _handleBleUpdate;
    _bleService!.addListener(_bleListener!);
    _runBufferSubscription = _bleService!.runBufferEvents.listen(
      _handleRunBufferEvent,
    );

    if (_runs.isEmpty && !_isLoadingRuns) {
      unawaited(_loadRuns());
    }
  }

  Future<void> _loadRuns() async {
    _isLoadingRuns = true;
    notifyListeners();

    try {
      final loadedRuns = await _sqliteService.loadAllRuns();

      _runs
        ..clear()
        ..addAll(loadedRuns);
    } catch (error, stackTrace) {
      debugPrint('Failed to load runs: $error');
      debugPrint(stackTrace.toString());
    } finally {
      _isLoadingRuns = false;
      notifyListeners();
    }
  }

  Future<void> deleteRun(LoggedRun run) async {
    await _sqliteService.deleteRun(run.id);
    _runs.removeWhere((item) => item.id == run.id);
    notifyListeners();
  }

  void _handleBleUpdate() {
    final service = _bleService;
    if (service == null) {
      return;
    }

    final state = service.systemState.toUpperCase();

    if (state == 'TIMING') {
      _runStartTime ??= DateTime.now();
    } else if (state == 'IDLE' || state == 'ARMED') {
      // no run pending
      _runStartTime = null;
    }
  }

  void _handleRunBufferEvent(RunBufferEvent event) {
    if (event is RunSummaryEvent) {
      _beginRunBuffer(event);
    } else if (event is RunSamplesEvent) {
      _appendRunSamples(event);
    } else if (event is RunBufferResetEvent) {
      _cancelBufferReception(clearRunStartTime: true);
    }
  }

  void _beginRunBuffer(RunSummaryEvent summary) {
    _cancelBufferReception(clearRunStartTime: false);

    _bufferReception = _RunBufferReception(
      summary: summary,
      startTime: _runStartTime ?? DateTime.now(),
    );
    _restartBufferTimeout();

    if (summary.sampleCount <= 0) {
      unawaited(_finalizeBufferReception(complete: false));
    }
  }

  void _appendRunSamples(RunSamplesEvent event) {
    final reception = _bufferReception;
    if (reception == null ||
        event.total != reception.summary.sampleCount ||
        event.samples.isEmpty ||
        event.start < 0 ||
        event.start >= reception.summary.sampleCount) {
      return;
    }

    if (!reception.addChunk(event)) {
      return;
    }

    _restartBufferTimeout();

    if (reception.isComplete) {
      unawaited(_finalizeBufferReception(complete: true));
    }
  }

  void _restartBufferTimeout() {
    _bufferTimeoutTimer?.cancel();
    _bufferTimeoutTimer = Timer(_bufferTransferTimeout, () {
      unawaited(_finalizeBufferReception(complete: false));
    });
  }

  void _cancelBufferReception({required bool clearRunStartTime}) {
    _bufferTimeoutTimer?.cancel();
    _bufferTimeoutTimer = null;
    _bufferReception = null;

    if (clearRunStartTime) {
      _runStartTime = null;
    }
  }

  Future<void> _finalizeBufferReception({required bool complete}) async {
    final reception = _bufferReception;
    if (reception == null) {
      return;
    }

    _cancelBufferReception(clearRunStartTime: true);

    final loggedRun = analyseRun(
      id: _formatRunId(reception.startTime),
      startTime: reception.startTime,
      summary: reception.summary,
      samples: complete ? reception.samplesInOrder() : const [],
    );

    try {
      await _saveRun(loggedRun);
    } catch (error, stackTrace) {
      debugPrint('Failed to save run ${loggedRun.id}: $error');
      debugPrint(stackTrace.toString());
      return;
    }

    _runs
      ..removeWhere((existing) => existing.id == loggedRun.id)
      ..add(loggedRun)
      ..sort((a, b) => b.startTime.compareTo(a.startTime));

    notifyListeners();
  }

  Future<void> _saveRun(LoggedRun run) async {
    await _sqliteService.saveRun(run);
  }

  String _formatRunId(DateTime time) {
    return _runIdFormatter.format(time.toUtc());
  }

  @override
  void dispose() {
    if (_bleListener != null && _bleService != null) {
      _bleService!.removeListener(_bleListener!);
    }
    _runBufferSubscription?.cancel();
    _bufferTimeoutTimer?.cancel();
    unawaited(_sqliteService.closeDatabase());
    super.dispose();
  }
}

class _RunBufferReception {
  _RunBufferReception({required this.summary, required this.startTime});

  final RunSummaryEvent summary;
  final DateTime startTime;
  final Map<int, RunSamplesEvent> _chunksByStart = {};
  final Set<int> _seenSequences = {};

  int get receivedCount => _chunksByStart.values.fold<int>(
    0,
    (count, chunk) => count + chunk.samples.length,
  );

  bool get isComplete => receivedCount >= summary.sampleCount;

  bool addChunk(RunSamplesEvent event) {
    if (_seenSequences.contains(event.seq)) {
      return false;
    }

    _seenSequences.add(event.seq);
    _chunksByStart[event.start] = event;
    return true;
  }

  List<TelemetrySample> samplesInOrder() {
    final starts = _chunksByStart.keys.toList()..sort();
    final samples = <TelemetrySample>[];

    for (final start in starts) {
      samples.addAll(_chunksByStart[start]!.samples);
    }

    if (samples.length > summary.sampleCount) {
      return samples.take(summary.sampleCount).toList();
    }

    return samples;
  }
}

const double _minGradeDistanceMeters = 20;
// arm only below this speed
const double _standstillKmh = 2.0;
const double _startFitSeconds = 0.3;


LoggedRun analyseRun({
  required String id,
  required DateTime startTime,
  required RunSummaryEvent summary,
  required List<TelemetrySample> samples,
}) {
  final speeds = _rebuildFromRawSpeed(samples);
  // Vertical velocity is usable only with a 3D fix otherwise no altitude
  final rebuilt = summary.has3dFix ? _withAltitude(speeds) : speeds;
  final analysisRun = _RunAnalysis(
    targetSpeed: summary.targetSpeed,
    targetDistanceMeters: summary.targetDistanceMeters,
    rolloutEnabled: summary.rolloutEnabled,
    rolloutDistanceMeters: summary.rolloutDistanceMeters,
  );

  for (final sample in rebuilt) {
    analysisRun.addSample(sample);
  }

  final hasCompleteSamples = analysisRun.samples.isNotEmpty;
  final metrics = hasCompleteSamples
      ? RunMetrics(
          zeroTo50: analysisRun.zeroTo50,
          zeroToTarget: analysisRun.zeroToTarget,
          zeroTo60Mph: analysisRun.zeroTo60Mph,
          quarterMileTime: analysisRun.quarterMileTime,
          quarterMileTrapSpeed: analysisRun.quarterMileTrapSpeed,
          rolloutTime: analysisRun.rolloutTime,
          targetDistanceTime: analysisRun.targetDistanceTime,
          targetDistanceTrapSpeed: analysisRun.targetDistanceTrapSpeed,
          elevationChangeMeters: rebuilt.last.altitudeMeters,
          averageGradePercent: _averageGradePercent(rebuilt),
        )
      : RunMetrics(
          zeroToTarget: summary.goalType == RunGoalType.speed
              ? summary.totalTime
              : null,
          targetDistanceTime: summary.goalType == RunGoalType.distance
              ? summary.totalTime
              : null,
        );

  return LoggedRun(
    id: id,
    startTime: startTime,
    goalType: summary.goalType,
    targetSpeed: summary.targetSpeed,
    targetDistanceMeters: summary.targetDistanceMeters,
    rolloutEnabled: summary.rolloutEnabled,
    rolloutDistanceMeters: summary.rolloutDistanceMeters,
    endReason: summary.endReason,
    samplesComplete: hasCompleteSamples,
    maxSpeed: hasCompleteSamples ? analysisRun.maxSpeed : summary.maxSpeed,
    totalTime: hasCompleteSamples
        ? rebuilt.last.elapsedTime
        : summary.totalTime,
    totalDistance: hasCompleteSamples
        ? analysisRun.finalDistance
        : summary.totalDistance,
    rawTotalTime: summary.totalTime,
    rawTotalDistance: summary.totalDistance,
    metrics: metrics,
    samples: List.unmodifiable(rebuilt),
  );
}

/// Replaces the device's Kalman-filtered speed with unfiltered GNSS speed,
/// moves time zero to the moment the vehicle started moving
List<TelemetrySample> _rebuildFromRawSpeed(List<TelemetrySample> samples) {
  if (samples.isEmpty) {
    return samples;
  }

  final raw = samples.map((s) => s.rawSpeedKmh!).toList();
  final speeds = [for (var i = 0; i < raw.length; i++) _centredMedian(raw, i)];
  final start = _motionStartTime(samples, speeds);
  final rebuilt = <TelemetrySample>[];
  var distance = 0.0;

  for (var i = 0; i < samples.length; i++) {
    final time = samples[i].elapsedTime - start;
    if (time < 0) {
      continue; // Recorded before the vehicle moved.
    }
    if (rebuilt.isEmpty && time > 0) {
      rebuilt.add(
        TelemetrySample(
          elapsedTime: 0,
          speedKmh: 0,
          distanceMeters: 0,
          acceleration: 0,
          confidence: samples[i].confidence,
          velDownMs: samples[i].velDownMs,
        ),
      );
    }
    if (rebuilt.isNotEmpty) {
      final previous = rebuilt.last;
      distance +=
          ((previous.speedKmh + speeds[i]) / 2 / 3.6) *
          (time - previous.elapsedTime);
    }
    rebuilt.add(
      TelemetrySample(
        elapsedTime: time,
        speedKmh: speeds[i],
        distanceMeters: distance,
        acceleration: samples[i].acceleration,
        confidence: samples[i].confidence,
        rawSpeedKmh: samples[i].rawSpeedKmh,
        velDownMs: samples[i].velDownMs,
      ),
    );
  }

  return rebuilt;
}

double _motionStartTime(List<TelemetrySample> samples, List<double> speeds) {
  if (speeds.first >= _standstillKmh) {
    return 0;
  }

  final first = samples.first.elapsedTime;
  final times = <double>[];
  final fitSpeeds = <double>[];
  for (var i = 0; i < samples.length; i++) {
    if (samples[i].elapsedTime - first > _startFitSeconds) {
      break;
    }
    times.add(samples[i].elapsedTime);
    fitSpeeds.add(speeds[i]);
  }
  if (times.length < 3) {
    return 0;
  }

  final meanTime = times.reduce((a, b) => a + b) / times.length;
  final meanSpeed = fitSpeeds.reduce((a, b) => a + b) / fitSpeeds.length;
  var covariance = 0.0;
  var variance = 0.0;
  for (var i = 0; i < times.length; i++) {
    covariance += (times[i] - meanTime) * (fitSpeeds[i] - meanSpeed);
    variance += (times[i] - meanTime) * (times[i] - meanTime);
  }
  final slope = covariance / variance;
  if (slope <= 0) {
    return 0;
  }
  return meanTime - meanSpeed / slope;
}

/// integrate GNSS down velocity into altitude relative to the first
List<TelemetrySample> _withAltitude(List<TelemetrySample> samples) {
  if (samples.isEmpty) {
    return samples;
  }

  final result = <TelemetrySample>[samples.first.withAltitude(0)];
  var altitude = 0.0;

  for (var i = 1; i < samples.length; i++) {
    final dt = samples[i].elapsedTime - samples[i - 1].elapsedTime;
    altitude -= (samples[i - 1].velDownMs! + samples[i].velDownMs!) / 2 * dt;
    result.add(samples[i].withAltitude(altitude));
  }

  return result;
}

/// unstable low-speed points have little weight.
double? _averageGradePercent(List<TelemetrySample> samples) {
  final elevation = samples.last.altitudeMeters;
  final distance = samples.last.distanceMeters - samples.first.distanceMeters;
  if (elevation == null || distance < _minGradeDistanceMeters) {
    return null;
  }
  return 100 * elevation / distance;
}

double _centredMedian(List<double> values, int index) {
  if (index == 0 || index == values.length - 1) {
    return values[index];
  }
  final window = [values[index - 1], values[index], values[index + 1]]..sort();
  return window[1];
}

class _RunAnalysis {
  static const double _epsilon = 1e-9;

  _RunAnalysis({
    required this.targetSpeed,
    required this.targetDistanceMeters,
    required this.rolloutEnabled,
    required this.rolloutDistanceMeters,
  });

  final double targetSpeed;
  final double? targetDistanceMeters;
  final bool rolloutEnabled;
  final double rolloutDistanceMeters;
  final List<TelemetrySample> samples = [];
  double maxSpeed = 0;
  double finalDistance = 0;
  double? rolloutTime;
  double? zeroTo50;
  double? zeroToTarget;
  double? zeroTo60Mph;
  double? quarterMileTime;
  double? quarterMileTrapSpeed;
  double? targetDistanceTime;
  double? targetDistanceTrapSpeed;
  double? _rawZeroTo50;
  double? _rawZeroToTarget;
  double? _rawZeroTo60Mph;
  double? _rawQuarterMileTime;
  double? _rawTargetDistanceTime;

  void addSample(TelemetrySample sample) {
    if (samples.isNotEmpty &&
        (sample.elapsedTime - samples.last.elapsedTime).abs() < 0.0001) {
      return;
    }

    final previous = samples.isNotEmpty ? samples.last : null;

    samples.add(sample);

    maxSpeed = sample.speedKmh > maxSpeed ? sample.speedKmh : maxSpeed;
    finalDistance = sample.distanceMeters;

    if (rolloutEnabled && rolloutTime == null) {
      final rolloutCrossing = _resolveDistanceCrossing(
        previous: previous,
        current: sample,
        thresholdDistance: rolloutDistanceMeters,
      );
      rolloutTime = rolloutCrossing?.crossingTime;
    }

    _rawZeroTo50 ??= _resolveSpeedCrossingTime(
      previous: previous,
      current: sample,
      thresholdSpeed: 50.0,
    );

    _rawZeroToTarget ??= _resolveSpeedCrossingTime(
      previous: previous,
      current: sample,
      thresholdSpeed: targetSpeed,
    );

    _rawZeroTo60Mph ??= _resolveSpeedCrossingTime(
      previous: previous,
      current: sample,
      thresholdSpeed: 96.56,
    );

    if (_rawQuarterMileTime == null) {
      final quarterMileCrossing = _resolveDistanceCrossing(
        previous: previous,
        current: sample,
        thresholdDistance: _rolloutAdjustedDistance(
          LoggedRun.quarterMileMeters,
        ),
      );

      if (quarterMileCrossing != null) {
        _rawQuarterMileTime = quarterMileCrossing.crossingTime;
        quarterMileTrapSpeed = quarterMileCrossing.interpolatedSpeed;
      }
    }

    final configuredTargetDistance = targetDistanceMeters;
    if (configuredTargetDistance != null && _rawTargetDistanceTime == null) {
      final targetDistanceCrossing = _resolveDistanceCrossing(
        previous: previous,
        current: sample,
        thresholdDistance: _rolloutAdjustedDistance(configuredTargetDistance),
      );

      if (targetDistanceCrossing != null) {
        _rawTargetDistanceTime = targetDistanceCrossing.crossingTime;
        targetDistanceTrapSpeed = targetDistanceCrossing.interpolatedSpeed;
      }
    }

    _refreshAdjustedMetrics();
  }

  void _refreshAdjustedMetrics() {
    zeroTo50 = _adjustForRollout(_rawZeroTo50);
    zeroToTarget = _adjustForRollout(_rawZeroToTarget);
    zeroTo60Mph = _adjustForRollout(_rawZeroTo60Mph);
    quarterMileTime = _adjustForRollout(_rawQuarterMileTime);
    targetDistanceTime = _adjustForRollout(_rawTargetDistanceTime);
  }

  double _rolloutAdjustedDistance(double distanceMeters) {
    return rolloutEnabled
        ? distanceMeters + rolloutDistanceMeters
        : distanceMeters;
  }

  double? _adjustForRollout(double? rawTime) {
    if (rawTime == null) {
      return null;
    }

    if (!rolloutEnabled || rolloutTime == null) {
      return rawTime;
    }

    return math.max(0.0, rawTime - rolloutTime!);
  }

  double? _resolveSpeedCrossingTime({
    required TelemetrySample? previous,
    required TelemetrySample current,
    required double thresholdSpeed,
  }) {
    if (current.speedKmh + _epsilon < thresholdSpeed) {
      return null;
    }

    if (previous == null || previous.speedKmh + _epsilon >= thresholdSpeed) {
      return current.elapsedTime;
    }

    return _interpolateTimeForThreshold(
          x0: previous.elapsedTime,
          y0: previous.speedKmh,
          x1: current.elapsedTime,
          y1: current.speedKmh,
          target: thresholdSpeed,
        ) ??
        current.elapsedTime;
  }

  _DistanceCrossing? _resolveDistanceCrossing({
    required TelemetrySample? previous,
    required TelemetrySample current,
    required double thresholdDistance,
  }) {
    if (current.distanceMeters + _epsilon < thresholdDistance) {
      return null;
    }

    if (previous == null ||
        previous.distanceMeters + _epsilon >= thresholdDistance) {
      return _DistanceCrossing(
        crossingTime: current.elapsedTime,
        interpolatedSpeed: current.speedKmh,
      );
    }

    final ratio = _interpolationRatio(
      startValue: previous.distanceMeters,
      endValue: current.distanceMeters,
      targetValue: thresholdDistance,
    );

    if (ratio == null) {
      return _DistanceCrossing(
        crossingTime: current.elapsedTime,
        interpolatedSpeed: current.speedKmh,
      );
    }

    return _DistanceCrossing(
      crossingTime: _lerp(previous.elapsedTime, current.elapsedTime, ratio),
      interpolatedSpeed: _lerp(previous.speedKmh, current.speedKmh, ratio),
    );
  }

  double? _interpolateTimeForThreshold({
    required double x0,
    required double y0,
    required double x1,
    required double y1,
    required double target,
  }) {
    final ratio = _interpolationRatio(
      startValue: y0,
      endValue: y1,
      targetValue: target,
    );

    if (ratio == null) {
      return null;
    }

    return _lerp(x0, x1, ratio);
  }

  double? _interpolationRatio({
    required double startValue,
    required double endValue,
    required double targetValue,
  }) {
    final delta = endValue - startValue;
    if (delta.abs() < _epsilon) {
      return null;
    }

    final ratio = (targetValue - startValue) / delta;
    return ratio.clamp(0.0, 1.0).toDouble();
  }

  double _lerp(double start, double end, double ratio) {
    return start + ((end - start) * ratio);
  }
}

class _DistanceCrossing {
  _DistanceCrossing({
    required this.crossingTime,
    required this.interpolatedSpeed,
  });

  final double crossingTime;
  final double interpolatedSpeed;
}
