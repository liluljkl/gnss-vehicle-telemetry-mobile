import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/logged_run.dart';

class CsvExportService {
  /// Lets the user choose where to save the export file.
  /// Returns null if the user cancels.
  Future<String?> pickExportFilePath({
    required String suggestedFileName,
  }) async {
    final fileName = suggestedFileName.toLowerCase().endsWith('.csv')
        ? suggestedFileName
        : '$suggestedFileName.csv';

    // On mobile, save dialogs are not consistently supported across devices.
    // Use directory picker and compose filename for reliable behavior.
    if (Platform.isAndroid || Platform.isIOS) {
      final selectedDirectory = await FilePicker.platform.getDirectoryPath(
        dialogTitle: 'Select export folder',
      );
      if (selectedDirectory == null || selectedDirectory.trim().isEmpty) {
        return null;
      }
      return p.join(selectedDirectory, fileName);
    }

    final defaultDir = await getDefaultExportDirectory();
    final selectedPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export runs as CSV',
      fileName: fileName,
      initialDirectory: defaultDir.path,
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );

    if (selectedPath == null || selectedPath.trim().isEmpty) {
      return null;
    }

    return selectedPath.toLowerCase().endsWith('.csv')
        ? selectedPath
        : '$selectedPath.csv';
  }

  /// exports runs to aspecified path
  Future<String> exportRunsToCsv(List<LoggedRun> runs, String filePath) async {
    final file = File(filePath);

    // check dir
    await file.parent.create(recursive: true);

    final rows = _generateCsvRows(runs);

    // Convert to CSV format
    final csv = const ListToCsvConverter().convert(rows);

    await file.writeAsString(csv);

    return filePath;
  }

  Future<String> exportRunToCsv(LoggedRun run, String filePath) async {
    return exportRunsToCsv([run], filePath);
  }

  // format: runs_YYYY-MM-DD_HH-MM-SS.csv
  String generateFilename({int? runCount}) {
    final now = DateTime.now();
    final formatter = DateFormat('yyyy-MM-dd_HH-mm-ss');
    final timestamp = formatter.format(now);

    if (runCount != null && runCount == 1) {
      return 'run_$timestamp.csv';
    }

    return 'runs_$timestamp.csv';
  }

  /// default export directory
  Future<Directory> getDefaultExportDirectory() async {
    if (Platform.isAndroid || Platform.isIOS) {
      return getApplicationDocumentsDirectory();
    } else {
      final home =
          Platform.environment['HOME'] ??
          Platform.environment['USERPROFILE'] ??
          '';
      return Directory('$home/Downloads');
    }
  }

  String _formatNullable(double? value, {int decimals = 2}) {
    if (value == null) return 'N/A';
    return value.toStringAsFixed(decimals);
  }


  List<List<String>> _generateCsvRows(List<LoggedRun> runs) {
    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');
    final now = dateFormatter.format(DateTime.now());

    final rows = <List<String>>[
      ['GNSS Runs Export', now],
      ['Total Runs', '${runs.length}'],
      [],
      ['Run Summary'],
      [
        'Run ID',
        'Start Time',
        'Goal Type',
        'Target Speed (km/h)',
        'Target Distance (m)',
        'Rollout Enabled',
        'Rollout Distance (m)',
        'End Reason',
        'Samples Complete',
        'Max Speed (km/h)',
        'Total Time (s)',
        'Total Distance (m)',
        'Raw Total Time (s)',
        'Raw Total Distance (m)',
        '0-50 km/h (s)',
        '0-Target km/h (s)',
        '0-60 mph (s)',
        'Rollout Time (s)',
        'Target Distance Time (s)',
        'Target Distance Trap Speed (km/h)',
        '1/4 Mile Time (s)',
        'Trap Speed (km/h)',
        'Elevation Change (m)',
        'Average Grade (%)',
        'Slope OK',
      ],
    ];

    // Summary rows
    for (final run in runs) {
      rows.add([
        run.id,
        dateFormatter.format(run.startTime.toLocal()),
        run.goalType.name,
        run.targetSpeed.toStringAsFixed(1),
        run.targetDistanceMeters?.toStringAsFixed(3) ?? '',
        run.rolloutEnabled ? 'yes' : 'no',
        run.rolloutDistanceMeters.toStringAsFixed(4),
        run.endReason ?? '',
        run.samplesComplete ? 'yes' : 'no',
        run.maxSpeed.toStringAsFixed(2),
        run.totalTime.toStringAsFixed(2),
        run.totalDistance.toStringAsFixed(3),
        run.rawTotalTime.toStringAsFixed(3),
        run.rawTotalDistance.toStringAsFixed(3),
        _formatNullable(run.metrics.zeroTo50),
        _formatNullable(run.metrics.zeroToTarget),
        _formatNullable(run.metrics.zeroTo60Mph),
        _formatNullable(run.metrics.rolloutTime, decimals: 3),
        _formatNullable(run.metrics.targetDistanceTime),
        _formatNullable(run.metrics.targetDistanceTrapSpeed),
        _formatNullable(run.metrics.quarterMileTime),
        _formatNullable(run.metrics.quarterMileTrapSpeed),
        _formatNullable(run.metrics.elevationChangeMeters),
        _formatNullable(run.metrics.averageGradePercent),
        switch (run.slopeAcceptable) {
          true => 'yes',
          false => 'no',
          null => 'N/A',
        },
      ]);
    }

    rows.add([]);
    rows.add(['Telemetry Samples']);
    rows.add([
      'Run ID',
      'Start Time',
      'Sample #',
      'Elapsed Time (s)',
      'Speed (km/h)',
      'Distance (m)',
      'Acceleration (m/s²)',
      'Confidence',
      'Altitude (m)',
    ]);

    // Telemetry rows
    for (final run in runs) {
      for (var i = 0; i < run.samples.length; i++) {
        final sample = run.samples[i];
        rows.add([
          run.id,
          dateFormatter.format(run.startTime.toLocal()),
          '${i + 1}',
          sample.elapsedTime.toStringAsFixed(2),
          sample.speedKmh.toStringAsFixed(2),
          sample.distanceMeters.toStringAsFixed(3),
          sample.acceleration.toStringAsFixed(3),
          _formatNullable(sample.confidence, decimals: 3),
          _formatNullable(sample.altitudeMeters),
        ]);
      }
    }

    return rows;
  }
}
