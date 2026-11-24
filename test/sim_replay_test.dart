// Replays BLE notifications recorded from the firmware running on simulated
// GNSS data through the app's parsing and analysis, and compares the results
// with the true values of the simulated motion.
//
// Generate the recordings first (firmware repository, next to this one):
//   cd ../esp32-s3-gnss-bluetooth-edition/gnss-sim
//   python gnss_sim.py sil
// Another location can be given with the SIM_OUT environment variable.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:gnss_app/models/logged_run.dart';
import 'package:gnss_app/models/telemetry_sample.dart';
import 'package:gnss_app/services/ble_service.dart';
import 'package:gnss_app/services/run_log_service.dart';

final simOut = Directory(
  Platform.environment['SIM_OUT'] ??
      '../esp32-s3-gnss-bluetooth-edition/gnss-sim/out',
);

// Largest accepted difference from the true value. Times are shown to the
// user with 0.01 s resolution (NFR-03).
const timeTolerance = 0.02; // s
const speedTolerance = 0.5; // km/h
const gradeTolerance = 0.2; // percentage points

class Recording {
  Recording(this.name, this.truth, this.notifications);

  final String name;
  final Map<String, dynamic> truth;
  final List<Map<String, dynamic>> notifications;

  static Recording load(File truthFile) {
    final name = truthFile.uri.pathSegments.last.replaceAll('.truth.json', '');
    final lines = File('${simOut.path}/$name.ble.jsonl').readAsLinesSync();
    return Recording(
      name,
      jsonDecode(truthFile.readAsStringSync()) as Map<String, dynamic>,
      [
        for (final line in lines)
          if (line.isNotEmpty)
            (jsonDecode(line) as Map<String, dynamic>)['data']
                as Map<String, dynamic>,
      ],
    );
  }

  /// The saved run, built the way RunLogService builds it.
  LoggedRun? analyse() {
    final summaryJson = notifications
        .where((n) => n['type'] == 'run_summary')
        .firstOrNull;
    if (summaryJson == null) {
      return null;
    }
    final summary = RunSummaryEvent.fromJson(summaryJson);
    final chunks =
        notifications
            .where((n) => n['type'] == 'run_samples')
            .map(RunSamplesEvent.fromJson)
            .toList()
          ..sort((a, b) => a.start.compareTo(b.start));
    final samples = <TelemetrySample>[
      for (final chunk in chunks) ...chunk.samples,
    ];
    expect(samples.length, summary.sampleCount, reason: 'samples received');

    return analyseRun(
      id: name,
      startTime: DateTime.utc(2026),
      summary: summary,
      samples: samples,
    );
  }
}

void main() {
  if (!simOut.existsSync()) {
    test('simulated runs', () {}, skip: 'No recordings in ${simOut.path}');
    return;
  }

  final recordings =
      simOut
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.truth.json'))
          .map(Recording.load)
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));

  final table = StringBuffer('scenario;metric;true;app;error\n');

  for (final recording in recordings) {
    test(recording.name, () {
      final observed = recording.truth['observed'] as String;
      final run = recording.analyse();

      if (observed == 'cancelled' || observed == 'no-run') {
        expect(run, isNull, reason: 'no run may be saved');
        return;
      }

      expect(run, isNotNull);
      expect(run!.endReason, observed);
      expect(run.samplesComplete, isTrue);

      final expected = recording.truth['expected'] as Map<String, dynamic>;
      final actual = run.metrics.toJson();
      final failures = <String>[];
      for (final entry in expected.entries) {
        if (entry.key == 'rolloutTime') {
          continue; // Measured from another zero.
        }
        if (entry.value == null) {
          // Not reached in this run, or no grade without a 3D fix.
          if (entry.key == 'averageGradePercent' && actual[entry.key] != null) {
            failures.add('averageGradePercent given without a 3D fix');
          }
          continue;
        }
        final truthValue = (entry.value as num).toDouble();
        final appValue = (actual[entry.key] as num?)?.toDouble();
        final tolerance = entry.key.endsWith('Speed')
            ? speedTolerance
            : entry.key == 'averageGradePercent'
            ? gradeTolerance
            : timeTolerance;
        final error = appValue == null ? null : appValue - truthValue;

        table.writeln(
          '${recording.name};${entry.key};${truthValue.toStringAsFixed(3)};'
          '${appValue?.toStringAsFixed(3) ?? 'missing'};'
          '${error?.toStringAsFixed(3) ?? ''}',
        );
        if (error == null || error.abs() > tolerance) {
          failures.add(
            '${entry.key}: true ${truthValue.toStringAsFixed(3)}, '
            'app ${appValue?.toStringAsFixed(3)} (tolerance $tolerance)',
          );
        }
      }
      expect(failures, isEmpty);
    });
  }

  tearDownAll(() {
    File('${simOut.path}/app_results.csv').writeAsStringSync(table.toString());
  });
}
