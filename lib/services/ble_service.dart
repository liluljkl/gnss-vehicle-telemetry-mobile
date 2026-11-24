import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/logged_run.dart';
import '../models/telemetry_sample.dart';

enum ConnectionStatus { disconnected, connecting, connected, reconnecting }

enum BleSetupStatus {
  unknown,
  checking,
  ready,
  unsupported,
  permissionsDenied,
  bluetoothOff,
}

abstract class RunBufferEvent {
  const RunBufferEvent();
}

class RunSummaryEvent extends RunBufferEvent {
  const RunSummaryEvent({
    required this.sampleCount,
    required this.sampleIntervalMs,
    required this.totalTime,
    required this.maxSpeed,
    required this.totalDistance,
    required this.targetSpeed,
    required this.goalType,
    required this.targetDistanceMeters,
    required this.rolloutEnabled,
    required this.rolloutDistanceMeters,
    required this.endReason,
    required this.has3dFix,
  });

  final int sampleCount;
  final int sampleIntervalMs;
  final double totalTime;
  final double maxSpeed;
  final double totalDistance;
  final double targetSpeed;
  final RunGoalType goalType;
  final double? targetDistanceMeters;
  final bool rolloutEnabled;
  final double rolloutDistanceMeters;
  final String? endReason;

  /// false when only 2D fix
  final bool has3dFix;

  /// Parses the device's `run_summary` notification.
  factory RunSummaryEvent.fromJson(Map<String, dynamic> data) {
    return RunSummaryEvent(
      sampleCount: _toIntSafe(data['sampleCount']),
      sampleIntervalMs: _toIntSafe(data['sampleIntervalMs']),
      totalTime: _toDoubleSafe(data['totalTime']),
      maxSpeed: _toDoubleSafe(data['maxSpeed']),
      totalDistance: _toDoubleSafe(data['totalDistance']),
      targetSpeed: _toDoubleSafe(data['targetSpeed']),
      goalType: RunGoalType.fromName(data['goalType']?.toString()),
      targetDistanceMeters: data['targetDistance'] == null
          ? null
          : _toDoubleSafe(data['targetDistance']),
      rolloutEnabled: _toBoolSafe(data['rolloutEnabled']),
      rolloutDistanceMeters: _toDoubleSafe(data['rolloutDistance']),
      endReason: data['endReason']?.toString(),
      has3dFix: _toBoolSafe(data['fix3d']),
    );
  }
}

class RunSamplesEvent extends RunBufferEvent {
  const RunSamplesEvent({
    required this.seq,
    required this.start,
    required this.total,
    required this.samples,
  });

  final int seq;
  final int start;
  final int total;
  final List<TelemetrySample> samples;

  factory RunSamplesEvent.fromJson(Map<String, dynamic> data) {
    final rawSamples = data['samples'];
    final samples = <TelemetrySample>[];
    for (final rawSample in rawSamples is List ? rawSamples : const []) {
      if (rawSample is! List || rawSample.length != 8) {
        continue;
      }

      // index 5 is ESP diagnostic time and is not used by the app.
      samples.add(
        TelemetrySample(
          elapsedTime: _toDoubleSafe(rawSample[0]),
          speedKmh: _toDoubleSafe(rawSample[1]),
          distanceMeters: _toDoubleSafe(rawSample[2]),
          acceleration: _toDoubleSafe(rawSample[3]),
          confidence: _toDoubleSafe(rawSample[4]),
          rawSpeedKmh: _toDoubleSafe(rawSample[6]),
          velDownMs: _toDoubleSafe(rawSample[7]),
        ),
      );
    }

    return RunSamplesEvent(
      seq: _toIntSafe(data['seq']),
      start: _toIntSafe(data['start']),
      total: _toIntSafe(data['total']),
      samples: samples,
    );
  }
}

double _toDoubleSafe(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString()) ?? 0.0;
}

int _toIntSafe(dynamic value) {
  if (value is num) return value.toInt();
  return int.tryParse(value.toString()) ?? 0;
}

bool _toBoolSafe(dynamic value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  final normalized = value?.toString().toLowerCase();
  return normalized == 'true' || normalized == '1' || normalized == 'yes';
}

class RunBufferResetEvent extends RunBufferEvent {
  const RunBufferResetEvent();
}

class _PairingFailedException implements Exception {
  const _PairingFailedException(this.cause);

  final Object cause;

  @override
  String toString() => 'Pairing failed: $cause';
}

class BleService extends ChangeNotifier {
  // BLE UUIDs from ESP32 firmware
  static const String serviceUUID = '4fafc201-1fb5-459e-8fcc-c5c9c331914b';
  static const String dataCharacteristicUUID =
      'beb5483e-36e1-4688-b7f5-ea07361b26a8';
  static const String commandCharacteristicUUID =
      'beb5483f-36e1-4688-b7f5-ea07361b26a8';

  BluetoothDevice? _connectedDevice;
  BluetoothDevice? _lastConnectedDevice;
  StreamSubscription<BluetoothAdapterState>? _adapterStateSubscription;
  StreamSubscription<BluetoothConnectionState>? _connectionStateSubscription;
  BluetoothCharacteristic? _dataCharacteristic;
  BluetoothCharacteristic? _commandCharacteristic;
  StreamSubscription<List<int>>? _dataSubscription;
  StreamSubscription<List<ScanResult>>? _scanSubscription;
  final StreamController<RunBufferEvent> _runBufferEventsController =
      StreamController<RunBufferEvent>.broadcast();

  bool _isConnected = false;
  bool _isScanning = false;
  bool _userInitiatedDisconnect = false;
  bool _isReconnecting = false;
  BluetoothAdapterState _adapterState = BluetoothAdapterState.unknown;
  BleSetupStatus _setupStatus = BleSetupStatus.unknown;
  String? _setupMessage;
  Future<bool>? _setupFuture;
  List<ScanResult> _scanResults = [];
  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  Timer? _reconnectTimer;
  int _reconnectAttempt = 0;
  static const int _maxReconnectAttempts = 5;
  // Time the user has to enter the tracker PIN in the system pairing dialog.
  static const int pairingTimeoutSeconds = 60;
  String? _lastConnectionError;

  // Speed tracker data
  Map<String, dynamic> _speedData = {};
  Map<String, dynamic> _lastNotifiedSpeedData = {};

  // Getters
  bool get isConnected => _isConnected;
  bool get isScanning => _isScanning;
  List<ScanResult> get scanResults => _scanResults;
  Map<String, dynamic> get speedData => _speedData;
  BluetoothDevice? get connectedDevice => _connectedDevice;
  ConnectionStatus get connectionStatus => _connectionStatus;
  BluetoothAdapterState get adapterState => _adapterState;
  BleSetupStatus get setupStatus => _setupStatus;
  String? get setupMessage => _setupMessage;
  String? get lastConnectionError => _lastConnectionError;
  Stream<RunBufferEvent> get runBufferEvents =>
      _runBufferEventsController.stream;

  // Speed data getters with safe fallbacks
  double get currentSpeed => (_speedData['s'] ?? 0.0).toDouble();
  double get maxSpeed => (_speedData['maxSpeed'] ?? 0.0).toDouble();
  double get targetSpeed => (_speedData['targetSpeed'] ?? 0.0).toDouble();
  RunGoalType get goalType =>
      RunGoalType.fromName((_speedData['goalType'] ?? 'speed').toString());
  double? get targetDistanceMeters {
    final value = _speedData['targetDistance'];
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  bool get rolloutEnabled => _toBoolSafe(_speedData['rolloutEnabled']);
  double get rolloutDistanceMeters => _toDoubleSafe(
    _speedData['rolloutDistance'] ?? LoggedRun.defaultRolloutDistanceMeters,
  );
  int get satelliteCount => (_speedData['gps_sats'] ?? 0).toInt();
  int get gpsFixType => (_speedData['gps_fix'] ?? 0).toInt();
  bool get gpsFixed =>
      (_speedData['gps_fix'] ?? 0) >= 2;
  double get confidence => (_speedData['c'] ?? 0.0).toDouble();
  bool get isArmed =>
      (_speedData['st'] ?? '').toString().toUpperCase() == 'ARMED';
  String get systemState => (_speedData['st'] ?? 'unknown').toString();
  double get measuredTime => (_speedData['t'] ?? 0.0).toDouble();
  double get distance => (_speedData['distance'] ?? 0.0).toDouble();

  BleService() {
    _initialize();
  }

  void _initialize() {
    _adapterStateSubscription = FlutterBluePlus.adapterState.listen((state) {
      _adapterState = state;

      if (state != BluetoothAdapterState.on) {
        _cancelReconnect();
        unawaited(
          _cleanupConnection(keepLastDevice: false, clearTelemetry: true),
        );
        _updateConnectionStatus(ConnectionStatus.disconnected);
      }

      if (state == BluetoothAdapterState.on) {
        if (_setupStatus == BleSetupStatus.bluetoothOff) {
          _setSetupStatus(BleSetupStatus.ready);
        } else {
          notifyListeners();
        }
      } else if (state == BluetoothAdapterState.unavailable) {
        _setSetupStatus(
          BleSetupStatus.unsupported,
          'Bluetooth is not available on this device.',
        );
      } else if (state == BluetoothAdapterState.unauthorized) {
        _setSetupStatus(
          BleSetupStatus.permissionsDenied,
          'Allow Bluetooth permissions to scan for your tracker.',
        );
      } else if (_setupStatus == BleSetupStatus.ready) {
        _setSetupStatus(
          BleSetupStatus.bluetoothOff,
          'Turn on Bluetooth to scan for your tracker.',
        );
      }
    });
  }

  void _setSetupStatus(BleSetupStatus status, [String? message]) {
    if (_setupStatus == status && _setupMessage == message) {
      return;
    }

    _setupStatus = status;
    _setupMessage = message;
    notifyListeners();
  }

  bool _isPermissionGranted(PermissionStatus status) {
    return status.isGranted || status.isLimited;
  }

  Future<bool> _requestBlePermissions() async {
    try {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothConnect,
        Permission.location,
      ].request();

      final bluetoothAllowed =
          _isPermissionGranted(statuses[Permission.bluetoothScan]!) &&
          _isPermissionGranted(statuses[Permission.bluetoothConnect]!);
      final locationAllowed = _isPermissionGranted(
        statuses[Permission.location]!,
      );

      if (!bluetoothAllowed || !locationAllowed) {
        _setSetupStatus(
          BleSetupStatus.permissionsDenied,
          'Allow Bluetooth and Location permissions to scan for your tracker.',
        );
        return false;
      }

      return true;
    } catch (e) {
      debugPrint('Error requesting BLE permissions: $e');
      _setSetupStatus(
        BleSetupStatus.permissionsDenied,
        'Allow Bluetooth permissions to scan for your tracker.',
      );
      return false;
    }
  }

  Future<BluetoothAdapterState> _currentAdapterState() async {
    final current = FlutterBluePlus.adapterStateNow;
    if (current != BluetoothAdapterState.unknown) {
      return current;
    }

    try {
      return await FlutterBluePlus.adapterState
          .firstWhere((state) => state != BluetoothAdapterState.unknown)
          .timeout(const Duration(seconds: 3));
    } on TimeoutException {
      return FlutterBluePlus.adapterStateNow;
    }
  }

  Future<bool> ensureReadyForScan() {
    final pendingSetup = _setupFuture;
    if (pendingSetup != null) {
      return pendingSetup;
    }

    final setup = _ensureReadyForScan();
    _setupFuture = setup;
    setup.whenComplete(() => _setupFuture = null);
    return setup;
  }

  Future<bool> _ensureReadyForScan() async {
    _setSetupStatus(
      BleSetupStatus.checking,
      'Checking Bluetooth permissions...',
    );

    if (!await FlutterBluePlus.isSupported) {
      _setSetupStatus(
        BleSetupStatus.unsupported,
        'Bluetooth is not available on this device.',
      );
      return false;
    }

    final permissionsGranted = await _requestBlePermissions();
    if (!permissionsGranted) {
      return false;
    }

    var state = await _currentAdapterState();
    if (state == BluetoothAdapterState.on) {
      _setSetupStatus(BleSetupStatus.ready);
      return true;
    }

    if (defaultTargetPlatform == TargetPlatform.android) {
      _setSetupStatus(
        BleSetupStatus.checking,
        'Waiting for Bluetooth to be turned on...',
      );

      try {
        await FlutterBluePlus.turnOn(timeout: 30);
      } catch (e) {
        debugPrint('Error turning Bluetooth on: $e');
      }

      state = await _currentAdapterState();
      if (state == BluetoothAdapterState.on) {
        _setSetupStatus(BleSetupStatus.ready);
        return true;
      }
    }

    _setSetupStatus(
      BleSetupStatus.bluetoothOff,
      'Turn on Bluetooth to scan for your tracker.',
    );
    return false;
  }

  void _updateConnectionStatus(ConnectionStatus status) {
    _connectionStatus = status;
    _isConnected = status == ConnectionStatus.connected;
    notifyListeners();
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _isReconnecting = false;
    _reconnectAttempt = 0;
  }

  Future<void> _cleanupConnection({
    bool keepLastDevice = true,
    bool clearTelemetry = false,
  }) async {
    await _dataSubscription?.cancel();
    _dataSubscription = null;

    await _connectionStateSubscription?.cancel();
    _connectionStateSubscription = null;

    _dataCharacteristic = null;
    _commandCharacteristic = null;

    if (clearTelemetry) {
      _speedData = {};
    }

    if (!keepLastDevice) {
      _lastConnectedDevice = null;
    }

    _connectedDevice = null;
  }

  void _startReconnectLoop() {
    if (_isReconnecting) {
      return;
    }

    if (_lastConnectedDevice == null) {
      _updateConnectionStatus(ConnectionStatus.disconnected);
      return;
    }

    _isReconnecting = true;
    _reconnectAttempt = 0;
    _scheduleReconnectAttempt();
  }

  void _scheduleReconnectAttempt() {
    if (!_isReconnecting || _lastConnectedDevice == null) {
      return;
    }

    final delaySeconds = math.min(8, 1 << _reconnectAttempt);
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(Duration(seconds: delaySeconds), () async {
      if (!_isReconnecting || _lastConnectedDevice == null) {
        return;
      }

      final success = await connectToDevice(
        _lastConnectedDevice!,
        isReconnect: true,
      );

      if (success) {
        _cancelReconnect();
      } else {
        _reconnectAttempt++;
        if (_reconnectAttempt >= _maxReconnectAttempts) {
          _isReconnecting = false;
          _updateConnectionStatus(ConnectionStatus.disconnected);
        } else {
          _scheduleReconnectAttempt();
        }
      }
    });
  }

  // Start scanning for BLE devices
  Future<void> startScan() async {
    _cancelReconnect();
    _lastConnectedDevice = null;
    if (_connectionStatus == ConnectionStatus.reconnecting) {
      _updateConnectionStatus(ConnectionStatus.disconnected);
    }

    if (_isScanning) return;

    final ready = await ensureReadyForScan();
    if (!ready) {
      _isScanning = false;
      _scanResults.clear();
      notifyListeners();
      return;
    }

    _scanResults.clear();
    _isScanning = true;
    notifyListeners();

    try {
      // cancel then resub
      await _scanSubscription?.cancel();
      _scanSubscription = null;

      // Only devices advertising the tracker service are reported (NFR-06)
      await FlutterBluePlus.startScan(
        withServices: [Guid(serviceUUID)],
        timeout: const Duration(seconds: 10),
        androidUsesFineLocation: true,
      );

      // Listen to scan results
      _scanSubscription = FlutterBluePlus.scanResults.listen((results) {
        final visibleResults = results.toList()
          ..sort((a, b) => b.rssi.compareTo(a.rssi));

        _scanResults = visibleResults;
        notifyListeners();
      });

      // Wait for scan to complete
      await FlutterBluePlus.isScanning.firstWhere(
        (scanning) => scanning == false,
      );
    } catch (e) {
      debugPrint('Error scanning: $e');
      final error = e.toString();
      if (error.contains('Permission')) {
        _setSetupStatus(
          BleSetupStatus.permissionsDenied,
          'Allow Bluetooth and Location permissions to scan for your tracker.',
        );
      } else if (error.contains('Bluetooth must be turned on')) {
        _setSetupStatus(
          BleSetupStatus.bluetoothOff,
          'Turn on Bluetooth to scan for your tracker.',
        );
      }
    } finally {
      _isScanning = false;
      notifyListeners();
    }
  }

  // stop scanning
  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    _isScanning = false;
    notifyListeners();
  }

  // connect to a device
  Future<bool> connectToDevice(
    BluetoothDevice device, {
    bool isReconnect = false,
  }) async {
    if (_isScanning) {
      await stopScan();
    }

    if (isReconnect) {
      _reconnectTimer?.cancel();
    } else {
      _cancelReconnect();
      _updateConnectionStatus(ConnectionStatus.connecting);
    }

    _userInitiatedDisconnect = false;
    _lastConnectionError = null;

    try {
      await device.connect(
        timeout: const Duration(seconds: 15),
        autoConnect: false,
      );
      _connectedDevice = device;
      _lastConnectedDevice = device;

      await _connectionStateSubscription?.cancel();
      _connectionStateSubscription = device.connectionState.listen(
        _onConnectionStateChanged,
      );

      await _ensureBonded(device);

      final services = await device.discoverServices().timeout(
        const Duration(seconds: 10),
      );

      for (final service in services) {
        if (service.uuid.toString().toLowerCase() ==
            serviceUUID.toLowerCase()) {
          for (final characteristic in service.characteristics) {
            final charUuid = characteristic.uuid.toString().toLowerCase();

            if (charUuid == dataCharacteristicUUID.toLowerCase()) {
              _dataCharacteristic = characteristic;
              // iOS pairs on this first encrypted write and waits for the PIN
              final notifyTimeout = defaultTargetPlatform == TargetPlatform.iOS
                  ? const Duration(seconds: pairingTimeoutSeconds)
                  : const Duration(seconds: 6);
              await characteristic
                  .setNotifyValue(true)
                  .timeout(notifyTimeout);
              await _dataSubscription?.cancel();
              _dataSubscription = characteristic.lastValueStream.listen(
                _onDataReceived,
              );
            } else if (charUuid == commandCharacteristicUUID.toLowerCase()) {
              _commandCharacteristic = characteristic;
            }
          }
        }
      }

      if (_dataCharacteristic != null && _commandCharacteristic != null) {
        _cancelReconnect();
        _updateConnectionStatus(ConnectionStatus.connected);
        return true;
      } else {
        try {
          await device.disconnect();
        } catch (e) {
          debugPrint('Error disconnecting after failed service discovery: $e');
        }
        await _cleanupConnection(keepLastDevice: true, clearTelemetry: false);
        if (!isReconnect) {
          _updateConnectionStatus(ConnectionStatus.disconnected);
        }
        return false;
      }
    } on TimeoutException catch (e) {
      debugPrint('Connection timed out: $e');
      try {
        await device.disconnect();
      } catch (_) {
        // ignore disconnect error during timeout recovery
      }
      await _cleanupConnection(keepLastDevice: true, clearTelemetry: false);
      if (!isReconnect) {
        _updateConnectionStatus(ConnectionStatus.disconnected);
      }
      return false;
    } catch (e) {
      debugPrint('Error connecting to device: $e');
      final pairingFailed = e is _PairingFailedException;
      final staleBond = !pairingFailed && _isAuthenticationError(e);
      if (pairingFailed || staleBond) {
        await _stopAfterPairingProblem(device, removeBond: staleBond);
        _lastConnectionError = pairingFailed
            ? 'Pairing failed. Check the PIN on the tracker and try again.'
            : 'The saved pairing is no longer valid. Connect again and enter the tracker PIN.';
        return false;
      }
      await _cleanupConnection(keepLastDevice: true, clearTelemetry: false);
      if (!isReconnect) {
        _updateConnectionStatus(ConnectionStatus.disconnected);
      }
      return false;
    }
  }

  // request and shows the PIN dialog
  Future<void> _ensureBonded(BluetoothDevice device) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return;
    }

    final bondState = await device.bondState.first;
    if (bondState == BluetoothBondState.bonded) {
      return;
    }

    try {
      await device.createBond(timeout: pairingTimeoutSeconds);
    } catch (e) {
      throw _PairingFailedException(e);
    }
  }

  bool _isAuthenticationError(Object error) {
    if (error is FlutterBluePlusException &&
        const {5, 15, 137}.contains(error.code)) {
      return true;
    }
    final text = error.toString().toUpperCase();
    return text.contains('AUTHENTICATION') || text.contains('ENCRYPTION');
  }

  Future<void> _stopAfterPairingProblem(
    BluetoothDevice device, {
    required bool removeBond,
  }) async {
    _userInitiatedDisconnect = true;
    _cancelReconnect();
    await _cleanupConnection(keepLastDevice: false, clearTelemetry: true);
    try {
      await device.disconnect();
    } catch (_) {
    }
    if (removeBond && defaultTargetPlatform == TargetPlatform.android) {
      try {
        await device.removeBond();
      } catch (e) {
        debugPrint('Error removing stale bond: $e');
      }
    }
    _updateConnectionStatus(ConnectionStatus.disconnected);
  }

  Future<void> _onConnectionStateChanged(BluetoothConnectionState state) async {
    if (state == BluetoothConnectionState.disconnected) {
      await _cleanupConnection(keepLastDevice: true, clearTelemetry: false);

      if (_userInitiatedDisconnect) {
        _userInitiatedDisconnect = false;
        _cancelReconnect();
        _updateConnectionStatus(ConnectionStatus.disconnected);
        return;
      }

      _updateConnectionStatus(ConnectionStatus.reconnecting);
      _startReconnectLoop();
    }
  }

  // Handle incoming data from BLE notifications
  void _onDataReceived(List<int> value) {
    try {
      String jsonString = utf8.decode(value);
      if (jsonString.trim().isEmpty) {
        return;
      }

      Map<String, dynamic> data = json.decode(jsonString);
      final type = data['type']?.toString();

      if (type == 'run_summary') {
        _runBufferEventsController.add(RunSummaryEvent.fromJson(data));
        return;
      }

      if (type == 'run_samples') {
        _runBufferEventsController.add(RunSamplesEvent.fromJson(data));
        return;
      }

      _speedData = data;

      // Only notify listeners if meaningful data has changed
      final shouldNotify =
          _lastNotifiedSpeedData.isEmpty ||
          _lastNotifiedSpeedData['s'] != data['s'] ||
          _lastNotifiedSpeedData['st'] != data['st'] ||
          _lastNotifiedSpeedData['gps_fix'] != data['gps_fix'] ||
          _lastNotifiedSpeedData['gps_sats'] != data['gps_sats'] ||
          _lastNotifiedSpeedData['maxSpeed'] != data['maxSpeed'] ||
          _lastNotifiedSpeedData['t'] != data['t'] ||
          _lastNotifiedSpeedData['distance'] != data['distance'] ||
          _lastNotifiedSpeedData['goalType'] != data['goalType'] ||
          _lastNotifiedSpeedData['targetDistance'] != data['targetDistance'] ||
          _lastNotifiedSpeedData['rolloutEnabled'] != data['rolloutEnabled'];

      if (shouldNotify) {
        _lastNotifiedSpeedData = Map.from(data);
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Error parsing data: $e');
    }
  }

  Future<bool> sendCommand(String command) async {
    if (_commandCharacteristic == null || !_isConnected) {
      return false;
    }

    try {
      await _commandCharacteristic!.write(utf8.encode(command));
      return true;
    } catch (e) {
      debugPrint('Error sending command: $e');
      return false;
    }
  }

  Future<bool> armSystem() => sendCommand('ARM');
  Future<bool> stopAndSaveRun() => sendCommand('STOP');
  Future<bool> resetSystem() async {
    final success = await sendCommand('RESET');
    if (success) {
      _runBufferEventsController.add(const RunBufferResetEvent());
    }
    return success;
  }

  Future<bool> setTargetSpeed(double speed) async {
    final success = await sendCommand('GOAL:SPEED:${speed.toStringAsFixed(2)}');
    if (success) {
      _speedData = {
        ..._speedData,
        'targetSpeed': speed,
        'goalType': RunGoalType.speed.name,
      };
      notifyListeners();
    }
    return success;
  }

  Future<bool> setGoalDistance(double distanceMeters) async {
    final success = await sendCommand(
      'GOAL:DIST:${distanceMeters.toStringAsFixed(3)}',
    );
    if (success) {
      _speedData = {
        ..._speedData,
        'goalType': RunGoalType.distance.name,
        'targetDistance': distanceMeters,
      };
      notifyListeners();
    }
    return success;
  }

  Future<bool> setRolloutEnabled(bool enabled) async {
    final success = await sendCommand('ROLLOUT:${enabled ? 1 : 0}');
    if (success) {
      _speedData = {
        ..._speedData,
        'rolloutEnabled': enabled,
        'rolloutDistance': LoggedRun.defaultRolloutDistanceMeters,
      };
      notifyListeners();
    }
    return success;
  }

  // disconnect
  Future<void> disconnect() async {
    _userInitiatedDisconnect = true;
    _cancelReconnect();

    final device = _connectedDevice ?? _lastConnectedDevice;

    await _cleanupConnection(keepLastDevice: false, clearTelemetry: true);

    if (device != null) {
      try {
        await device.disconnect();
      } catch (e) {
        debugPrint('Error disconnecting device: $e');
      }
    }

    _updateConnectionStatus(ConnectionStatus.disconnected);
    _userInitiatedDisconnect = false;
  }

  @override
  void dispose() {
    _adapterStateSubscription?.cancel();
    _scanSubscription?.cancel();
    _runBufferEventsController.close();
    disconnect();
    super.dispose();
  }
}
