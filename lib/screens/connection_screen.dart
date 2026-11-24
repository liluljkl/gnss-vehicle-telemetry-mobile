import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shimmer/shimmer.dart';
import '../services/ble_service.dart';
import '../widgets/speed_display/speed_display_visual_theme.dart';
import 'run_history_screen.dart';

class ConnectionScreen extends StatefulWidget {
  const ConnectionScreen({super.key});

  @override
  State<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends State<ConnectionScreen> {
  late final Widget _animatedBluetoothIcon;

  @override
  void initState() {
    super.initState();
    // scanning automatically
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BleService>().startScan();
    });

    _animatedBluetoothIcon = Consumer<BleService>(
      builder: (context, bleService, child) {
        final visual = SpeedDisplayVisualTheme.of(context);
        return Icon(
              bleService.connectionStatus == ConnectionStatus.reconnecting
                  ? Icons.bluetooth_searching
                  : Icons.bluetooth,
              size: 80,
              color:
                  bleService.connectionStatus == ConnectionStatus.reconnecting
                  ? visual.stateReady
                  : visual.textMedium,
            )
            .animate(onPlay: (controller) => controller.repeat())
            .shimmer(duration: 2000.ms);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bleService = context.watch<BleService>();
    final theme = Theme.of(context);
    final visual = SpeedDisplayVisualTheme.of(context);

    return Scaffold(
      backgroundColor: visual.canvas,
      body: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  visual.surfaceSecondary.withValues(alpha: 0.16),
                  visual.canvas,
                ],
              ),
            ),
            child: SafeArea(
              child: Column(
                children: [
                  // Header
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Align(
                          alignment: Alignment.topRight,
                          child: TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => const RunHistoryScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.history),
                            label: const Text('Saved Runs'),
                            style: TextButton.styleFrom(
                              foregroundColor: visual.textMedium,
                            ),
                          ),
                        ),
                        _animatedBluetoothIcon,
                        const SizedBox(height: 16),
                        Text(
                          'GNSS Speed Tracker',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            color: visual.textStrong,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _getHeaderText(bleService.connectionStatus),
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: visual.textMedium,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Device list
                  Expanded(
                    child:
                        (bleService.setupStatus == BleSetupStatus.checking ||
                                bleService.isScanning) &&
                            bleService.scanResults.isEmpty
                        ? _buildLoadingState(
                            theme,
                            bleService.setupMessage ??
                                'Scanning for devices...',
                          )
                        : bleService.scanResults.isEmpty &&
                              bleService.connectionStatus !=
                                  ConnectionStatus.reconnecting
                        ? _buildEmptyState(theme, bleService)
                        : _buildDeviceList(bleService, theme),
                  ),

                  // Refresh button
                  Padding(
                    padding: const EdgeInsets.all(24.0),
                    child: ElevatedButton.icon(
                      onPressed:
                          bleService.isScanning ||
                              bleService.setupStatus ==
                                  BleSetupStatus.checking ||
                              bleService.connectionStatus ==
                                  ConnectionStatus.reconnecting
                          ? null
                          : () => bleService.startScan(),
                      icon: const Icon(Icons.refresh),
                      label: Text(_getScanButtonLabel(bleService)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: visual.surfaceRaised,
                        foregroundColor: visual.stateReady,
                        disabledBackgroundColor: visual.surfacePrimary,
                        disabledForegroundColor: visual.textMuted,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 32,
                          vertical: 16,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (bleService.connectionStatus == ConnectionStatus.reconnecting)
            _buildReconnectingOverlay(theme),
        ],
      ),
    );
  }

  String _getHeaderText(ConnectionStatus status) {
    switch (status) {
      case ConnectionStatus.disconnected:
        return 'Searching for ESP32...';
      case ConnectionStatus.connecting:
        return 'Connecting...';
      case ConnectionStatus.reconnecting:
        return 'Connection lost. Reconnecting...';
      case ConnectionStatus.connected:
        return 'Connected';
    }
  }

  String _getScanButtonLabel(BleService bleService) {
    if (bleService.isScanning) return 'Scanning...';
    if (bleService.setupStatus == BleSetupStatus.checking) {
      return 'Checking Bluetooth...';
    }
    if (bleService.setupStatus == BleSetupStatus.bluetoothOff) {
      return 'Turn On Bluetooth';
    }
    if (bleService.setupStatus == BleSetupStatus.permissionsDenied) {
      return 'Grant Permissions';
    }
    return 'Scan Again';
  }

  Widget _buildReconnectingOverlay(ThemeData theme) {
    return Container(
      color: Colors.black.withValues(alpha: 0.7),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(
              'Connection Lost. Reconnecting...',
              style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoadingState(ThemeData theme, String message) {
    final visual = SpeedDisplayVisualTheme.of(context);

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 60,
            height: 60,
            child: CircularProgressIndicator(
              strokeWidth: 6,
              color: visual.stateReady,
            ),
          ),
          const SizedBox(height: 24),
          Shimmer.fromColors(
            baseColor: visual.textMuted.withValues(alpha: 0.45),
            highlightColor: visual.textStrong.withValues(alpha: 0.78),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                color: visual.textStrong,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(ThemeData theme, BleService bleService) {
    final visual = SpeedDisplayVisualTheme.of(context);

    final title = switch (bleService.setupStatus) {
      BleSetupStatus.unsupported => 'Bluetooth unavailable',
      BleSetupStatus.permissionsDenied => 'Permission needed',
      BleSetupStatus.bluetoothOff => 'Bluetooth is off',
      _ => 'No devices found',
    };
    final message =
        bleService.setupMessage ??
        'Make sure your ESP32 is powered on\nand Bluetooth is enabled';
    final icon = switch (bleService.setupStatus) {
      BleSetupStatus.permissionsDenied => Icons.lock_outline,
      BleSetupStatus.bluetoothOff ||
      BleSetupStatus.unsupported => Icons.bluetooth_disabled,
      _ => Icons.bluetooth_disabled,
    };

    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 80, color: visual.textMuted),
          const SizedBox(height: 16),
          Text(
            title,
            style: theme.textTheme.titleLarge?.copyWith(
              color: visual.textStrong,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: visual.textMuted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDeviceList(BleService bleService, ThemeData theme) {
    final visual = SpeedDisplayVisualTheme.of(context);

    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: bleService.scanResults.length,
      itemBuilder: (context, index) {
        final result = bleService.scanResults[index];
        final device = result.device;
        final deviceName = device.platformName.isNotEmpty
            ? device.platformName
            : 'Unknown Device';

        return RepaintBoundary(
          child:
              Card(
                    margin: const EdgeInsets.symmetric(vertical: 8),
                    color: visual.surfacePrimary,
                    child: ListTile(
                      leading: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: visual.surfaceRaised,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(Icons.bluetooth, color: visual.textMedium),
                      ),
                      title: Text(
                        deviceName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: visual.textStrong,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            device.remoteId.toString(),
                            style: TextStyle(color: visual.textMuted),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Icon(
                                Icons.signal_cellular_alt,
                                size: 16,
                                color: _getRssiColor(result.rssi),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${result.rssi} dBm',
                                style: TextStyle(
                                  color: _getRssiColor(result.rssi),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      trailing: ElevatedButton(
                        onPressed:
                            bleService.connectionStatus ==
                                    ConnectionStatus.connecting ||
                                bleService.connectionStatus ==
                                    ConnectionStatus.reconnecting
                            ? null
                            : () => _connectToDevice(device, bleService),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: visual.surfaceRaised,
                          foregroundColor: visual.stateTiming,
                        ),
                        child:
                            bleService.connectionStatus ==
                                ConnectionStatus.connecting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text('Connect'),
                      ),
                    ),
                  )
                  .animate()
                  .fadeIn(duration: 300.ms, delay: (50 * index).ms)
                  .slideX(begin: 0.2, end: 0),
        );
      },
    );
  }

  Color _getRssiColor(int rssi) {
    if (rssi > -60) return Colors.green;
    if (rssi > -70) return Colors.orange;
    return Colors.red;
  }

  Future<void> _connectToDevice(device, BleService bleService) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(24.0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Connecting...'),
                SizedBox(height: 8),
                Text('Enter the PIN from the tracker if asked.'),
              ],
            ),
          ),
        ),
      ),
    );

    bool success = false;
    try {
      success = await bleService
          .connectToDevice(device)
          .timeout(
            const Duration(seconds: 31 + BleService.pairingTimeoutSeconds + 5),
          );
    } on TimeoutException {
      success = false;
      await bleService.disconnect();
    }

    if (mounted) {
      Navigator.of(context).pop();

      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              bleService.lastConnectionError ?? 'Failed to connect to device',
            ),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
