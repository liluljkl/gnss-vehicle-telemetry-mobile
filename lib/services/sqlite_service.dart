import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:path/path.dart';

import '../models/logged_run.dart';
import '../models/run_metrics.dart';
import '../models/telemetry_sample.dart';

class SqliteService {
  static const String _dbName = 'gnss_runs.db';
  static const int _dbVersion = 1;

  // table names
  static const String runsTable = 'runs';
  static const String metricsTable = 'run_metrics';
  static const String samplesTable = 'telemetry_samples';

  static Database? _database;

  static const String _dbKeyStorageName = 'gnss_runs_db_key';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  double _toDouble(Object? value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString()) ?? 0.0;
  }

  double? _toNullableDouble(Object? value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  bool _toBool(Object? value) {
    if (value is bool) return value;
    if (value is num) return value != 0;
    final normalized = value?.toString().toLowerCase();
    return normalized == 'true' || normalized == '1' || normalized == 'yes';
  }

  Future<Database> initializeDatabase() async {
    if (_database != null) {
      return _database!;
    }

    final databasePath = await getDatabasesPath();
    final dbPath = join(databasePath, _dbName);
    final dbKey = await _getOrCreateDatabaseKey();

    _database = await openDatabase(
      dbPath,
      password: dbKey,
      version: _dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _createDatabase,
      onDowngrade: onDatabaseDowngradeDelete,
    );

    return _database!;
  }

  Future<String> _getOrCreateDatabaseKey() async {
    final existingKey = await _secureStorage.read(key: _dbKeyStorageName);
    if (existingKey != null && existingKey.isNotEmpty) {
      return existingKey;
    }

    final random = Random.secure();
    final key = List.generate(32, (_) => random.nextInt(256))
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    await _secureStorage.write(key: _dbKeyStorageName, value: key);
    return key;
  }

  Future<void> _createDatabase(Database db, int version) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $runsTable (
        id TEXT PRIMARY KEY,
        startTime TEXT NOT NULL,
        goalType TEXT NOT NULL DEFAULT 'speed',
        targetSpeed REAL NOT NULL,
        targetDistanceMeters REAL,
        rolloutEnabled INTEGER NOT NULL DEFAULT 0,
        rolloutDistanceMeters REAL NOT NULL DEFAULT 0.3048,
        endReason TEXT,
        samplesComplete INTEGER NOT NULL DEFAULT 1,
        maxSpeed REAL NOT NULL,
        totalTime REAL NOT NULL,
        totalDistance REAL NOT NULL,
        rawTotalTime REAL,
        rawTotalDistance REAL
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $metricsTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        runId TEXT NOT NULL UNIQUE,
        zeroTo50 REAL,
        zeroToTarget REAL,
        zeroTo60Mph REAL,
        quarterMileTime REAL,
        quarterMileTrapSpeed REAL,
        rolloutTime REAL,
        targetDistanceTime REAL,
        targetDistanceTrapSpeed REAL,
        elevationChangeMeters REAL,
        averageGradePercent REAL,
        FOREIGN KEY (runId) REFERENCES $runsTable (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS $samplesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        runId TEXT NOT NULL,
        elapsedTime REAL NOT NULL,
        speedKmh REAL NOT NULL,
        distanceMeters REAL NOT NULL,
        acceleration REAL NOT NULL,
        confidence REAL,
        altitudeMeters REAL,
        FOREIGN KEY (runId) REFERENCES $runsTable (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX IF NOT EXISTS idx_samples_runId ON $samplesTable (runId)
    ''');
  }

  /// inserts or update a complete run (all tables)
  Future<void> saveRun(LoggedRun run) async {
    final db = await initializeDatabase();

    await db.transaction((txn) async {
      // dont accumulate duplicate child rows
      await txn.delete(samplesTable, where: 'runId = ?', whereArgs: [run.id]);
      await txn.delete(metricsTable, where: 'runId = ?', whereArgs: [run.id]);

      await txn.insert(runsTable, {
        'id': run.id,
        'startTime': run.startTime.toIso8601String(),
        'goalType': run.goalType.name,
        'targetSpeed': run.targetSpeed,
        'targetDistanceMeters': run.targetDistanceMeters,
        'rolloutEnabled': run.rolloutEnabled ? 1 : 0,
        'rolloutDistanceMeters': run.rolloutDistanceMeters,
        'endReason': run.endReason,
        'samplesComplete': run.samplesComplete ? 1 : 0,
        'maxSpeed': run.maxSpeed,
        'totalTime': run.totalTime,
        'totalDistance': run.totalDistance,
        'rawTotalTime': run.rawTotalTime,
        'rawTotalDistance': run.rawTotalDistance,
      }, conflictAlgorithm: ConflictAlgorithm.replace);


      await txn.insert(metricsTable, {
        'runId': run.id,
        'zeroTo50': run.metrics.zeroTo50,
        'zeroToTarget': run.metrics.zeroToTarget,
        'zeroTo60Mph': run.metrics.zeroTo60Mph,
        'quarterMileTime': run.metrics.quarterMileTime,
        'quarterMileTrapSpeed': run.metrics.quarterMileTrapSpeed,
        'rolloutTime': run.metrics.rolloutTime,
        'targetDistanceTime': run.metrics.targetDistanceTime,
        'targetDistanceTrapSpeed': run.metrics.targetDistanceTrapSpeed,
        'elevationChangeMeters': run.metrics.elevationChangeMeters,
        'averageGradePercent': run.metrics.averageGradePercent,
      }, conflictAlgorithm: ConflictAlgorithm.replace);

      for (final sample in run.samples) {
        await txn.insert(samplesTable, {
          'runId': run.id,
          'elapsedTime': sample.elapsedTime,
          'speedKmh': sample.speedKmh,
          'distanceMeters': sample.distanceMeters,
          'acceleration': sample.acceleration,
          'confidence': sample.confidence,
          'altitudeMeters': sample.altitudeMeters,
        });
      }
    });
  }

  Future<List<LoggedRun>> loadAllRuns() async {
    final db = await initializeDatabase();

    final runsList = await db.query(runsTable);
    final runs = <LoggedRun>[];

    for (final runRow in runsList) {
      final runId = runRow['id'] as String;

      final metricsRows = await db.query(
        metricsTable,
        where: 'runId = ?',
        whereArgs: [runId],
      );

      RunMetrics metrics = RunMetrics();
      if (metricsRows.isNotEmpty) {
        final metricsRow = metricsRows.first;
        metrics = RunMetrics(
          zeroTo50: _toNullableDouble(metricsRow['zeroTo50']),
          zeroToTarget: _toNullableDouble(metricsRow['zeroToTarget']),
          zeroTo60Mph: _toNullableDouble(metricsRow['zeroTo60Mph']),
          quarterMileTime: _toNullableDouble(metricsRow['quarterMileTime']),
          quarterMileTrapSpeed: _toNullableDouble(
            metricsRow['quarterMileTrapSpeed'],
          ),
          rolloutTime: _toNullableDouble(metricsRow['rolloutTime']),
          targetDistanceTime: _toNullableDouble(
            metricsRow['targetDistanceTime'],
          ),
          targetDistanceTrapSpeed: _toNullableDouble(
            metricsRow['targetDistanceTrapSpeed'],
          ),
          elevationChangeMeters: _toNullableDouble(
            metricsRow['elevationChangeMeters'],
          ),
          averageGradePercent: _toNullableDouble(
            metricsRow['averageGradePercent'],
          ),
        );
      }

      final samplesRows = await db.query(
        samplesTable,
        where: 'runId = ?',
        whereArgs: [runId],
      );

      final samples = samplesRows
          .map(
            (row) => TelemetrySample(
              elapsedTime: _toDouble(row['elapsedTime']),
              speedKmh: _toDouble(row['speedKmh']),
              distanceMeters: _toDouble(row['distanceMeters']),
              acceleration: _toDouble(row['acceleration']),
              confidence: _toNullableDouble(row['confidence']),
              altitudeMeters: _toNullableDouble(row['altitudeMeters']),
            ),
          )
          .toList();

      runs.add(
        LoggedRun(
          id: runId,
          startTime: DateTime.parse(runRow['startTime'] as String),
          goalType: RunGoalType.fromName(runRow['goalType']?.toString()),
          targetSpeed: _toDouble(runRow['targetSpeed']),
          targetDistanceMeters: _toNullableDouble(
            runRow['targetDistanceMeters'],
          ),
          rolloutEnabled: _toBool(runRow['rolloutEnabled']),
          rolloutDistanceMeters: _toDouble(runRow['rolloutDistanceMeters']),
          endReason: runRow['endReason'] as String?,
          samplesComplete: _toBool(runRow['samplesComplete']),
          maxSpeed: _toDouble(runRow['maxSpeed']),
          totalTime: _toDouble(runRow['totalTime']),
          totalDistance: _toDouble(runRow['totalDistance']),
          rawTotalTime: _toNullableDouble(runRow['rawTotalTime']),
          rawTotalDistance: _toNullableDouble(runRow['rawTotalDistance']),
          metrics: metrics,
          samples: samples,
        ),
      );
    }

    // Sort by startTime descending (newest first)
    runs.sort((a, b) => b.startTime.compareTo(a.startTime));
    return runs;
  }

  Future<void> deleteRun(String runId) async {
    final db = await initializeDatabase();
    await db.delete(runsTable, where: 'id = ?', whereArgs: [runId]);
  }

  /// deletes multiple runs
  Future<void> deleteRuns(List<String> runIds) async {
    final db = await initializeDatabase();
    for (final runId in runIds) {
      await db.delete(runsTable, where: 'id = ?', whereArgs: [runId]);
    }
  }

  /// Retrieves a single run by ID
  Future<LoggedRun?> getRun(String runId) async {
    final db = await initializeDatabase();

    final runRows = await db.query(
      runsTable,
      where: 'id = ?',
      whereArgs: [runId],
    );

    if (runRows.isEmpty) {
      return null;
    }

    final runRow = runRows.first;

    // Load metrics
    final metricsRows = await db.query(
      metricsTable,
      where: 'runId = ?',
      whereArgs: [runId],
    );

    RunMetrics metrics = RunMetrics();
    if (metricsRows.isNotEmpty) {
      final metricsRow = metricsRows.first;
      metrics = RunMetrics(
        zeroTo50: _toNullableDouble(metricsRow['zeroTo50']),
        zeroToTarget: _toNullableDouble(metricsRow['zeroToTarget']),
        zeroTo60Mph: _toNullableDouble(metricsRow['zeroTo60Mph']),
        quarterMileTime: _toNullableDouble(metricsRow['quarterMileTime']),
        quarterMileTrapSpeed: _toNullableDouble(
          metricsRow['quarterMileTrapSpeed'],
        ),
        rolloutTime: _toNullableDouble(metricsRow['rolloutTime']),
        targetDistanceTime: _toNullableDouble(metricsRow['targetDistanceTime']),
        targetDistanceTrapSpeed: _toNullableDouble(
          metricsRow['targetDistanceTrapSpeed'],
        ),
        elevationChangeMeters: _toNullableDouble(
          metricsRow['elevationChangeMeters'],
        ),
        averageGradePercent: _toNullableDouble(
          metricsRow['averageGradePercent'],
        ),
      );
    }

    // Load samples
    final samplesRows = await db.query(
      samplesTable,
      where: 'runId = ?',
      whereArgs: [runId],
    );

    final samples = samplesRows
        .map(
          (row) => TelemetrySample(
            elapsedTime: _toDouble(row['elapsedTime']),
            speedKmh: _toDouble(row['speedKmh']),
            distanceMeters: _toDouble(row['distanceMeters']),
            acceleration: _toDouble(row['acceleration']),
            confidence: _toNullableDouble(row['confidence']),
            altitudeMeters: _toNullableDouble(row['altitudeMeters']),
          ),
        )
        .toList();

    return LoggedRun(
      id: runId,
      startTime: DateTime.parse(runRow['startTime'] as String),
      goalType: RunGoalType.fromName(runRow['goalType']?.toString()),
      targetSpeed: _toDouble(runRow['targetSpeed']),
      targetDistanceMeters: _toNullableDouble(runRow['targetDistanceMeters']),
      rolloutEnabled: _toBool(runRow['rolloutEnabled']),
      rolloutDistanceMeters: _toDouble(runRow['rolloutDistanceMeters']),
      endReason: runRow['endReason'] as String?,
      samplesComplete: _toBool(runRow['samplesComplete']),
      maxSpeed: _toDouble(runRow['maxSpeed']),
      totalTime: _toDouble(runRow['totalTime']),
      totalDistance: _toDouble(runRow['totalDistance']),
      rawTotalTime: _toNullableDouble(runRow['rawTotalTime']),
      rawTotalDistance: _toNullableDouble(runRow['rawTotalDistance']),
      metrics: metrics,
      samples: samples,
    );
  }

  /// Close DB
  Future<void> closeDatabase() async {
    if (_database != null) {
      await _database!.close();
      _database = null;
    }
  }
}
