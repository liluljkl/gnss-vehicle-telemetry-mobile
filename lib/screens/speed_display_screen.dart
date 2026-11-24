import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/logged_run.dart';
import '../services/ble_service.dart';
import '../widgets/speed_display/widget_speedometer.dart';
import '../widgets/speed_display/run_completion_cinematic_overlay.dart';
import '../widgets/speed_display/speed_display_visual_theme.dart';
import '../widgets/speed_display/telemetry_line_field_painter.dart';
import 'run_history_screen.dart';

class SpeedDisplayScreen extends StatefulWidget {
  const SpeedDisplayScreen({super.key});

  @override
  State<SpeedDisplayScreen> createState() => _SpeedDisplayScreenState();
}

class _SpeedDisplayScreenState extends State<SpeedDisplayScreen>
    with TickerProviderStateMixin {
  final TextEditingController _targetSpeedController = TextEditingController();
  final TextEditingController _targetDistanceController =
      TextEditingController();
  static const double _topTileHeight = 40;

  String _lastSystemState = '';
  bool _showGpsDetails = false;
  bool _shouldPulse = false;
  bool _showFinishCinematic = false;
  double _finishMaxSpeed = 0;
  double _finishTime = 0;
  double _finishDistance = 0;
  late final AnimationController _frameSweepController;
  late final AnimationController _backgroundMotionController;

  @override
  void initState() {
    super.initState();
    _frameSweepController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 10000),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            if (!mounted) {
              return;
            }
            _dismissRunCompletionAnimation();
          }
        });
    _backgroundMotionController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 34),
    )..repeat();
  }

  @override
  void dispose() {
    _backgroundMotionController.dispose();
    _frameSweepController.dispose();
    _targetSpeedController.dispose();
    _targetDistanceController.dispose();
    super.dispose();
  }

  void _handleSystemStateTransition(BuildContext context, String systemState) {
    final currentState = systemState.toUpperCase();
    final isRunCompletion =
        _lastSystemState == 'TIMING' && currentState == 'FINISHED';

    if (isRunCompletion) {
      final bleService = context.read<BleService>();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _playRunCompletionAnimation(
            maxSpeed: bleService.maxSpeed,
            elapsedTime: bleService.measuredTime,
            distance: bleService.distance,
          );
        }
      });
    }

    _lastSystemState = currentState;
  }

  void _playRunCompletionAnimation({
    required double maxSpeed,
    required double elapsedTime,
    required double distance,
  }) {
    setState(() {
      _shouldPulse = true;
      _showFinishCinematic = true;
      _finishMaxSpeed = maxSpeed.isFinite ? maxSpeed : 0;
      _finishTime = elapsedTime.isFinite ? elapsedTime : 0;
      _finishDistance = distance.isFinite ? distance : 0;
    });

    _frameSweepController.forward(from: 0);
  }

  void _dismissRunCompletionAnimation() {
    if (!_showFinishCinematic) {
      return;
    }

    setState(() {
      _showFinishCinematic = false;
      _shouldPulse = false;
    });

    _frameSweepController.stop();
    _frameSweepController.reset();
  }

  void _triggerPulse() {
    setState(() {
      _shouldPulse = true;
    });
    Future.delayed(const Duration(milliseconds: 130), () {
      if (mounted) {
        setState(() {
          _shouldPulse = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final visual = SpeedDisplayVisualTheme.of(context);

    return Selector<BleService, ConnectionStatus>(
      selector: (_, bleService) => bleService.connectionStatus,
      builder: (context, connectionStatus, child) {
        if (connectionStatus == ConnectionStatus.disconnected) {
          return _buildDisconnectedState(context, visual);
        }

        return _buildMainScreen(context, visual);
      },
    );
  }

  Widget _buildDisconnectedState(
    BuildContext context,
    SpeedDisplayVisualTheme visual,
  ) {
    return Scaffold(
      backgroundColor: visual.canvas,
      body: Center(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
          decoration: BoxDecoration(
            color: visual.surfacePrimary,
            border: Border.all(color: visual.strokeSoft, width: 1.1),
            boxShadow: [
              BoxShadow(
                color: visual.shadow.withValues(alpha: 0.35),
                blurRadius: 20,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.bluetooth_disabled, size: 54, color: visual.textMuted),
              const SizedBox(height: 18),
              Text(
                'DISCONNECTED',
                style: TextStyle(
                  color: visual.textStrong,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Returning to connection screen...',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: visual.textMedium,
                  fontSize: 13,
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMainScreen(
    BuildContext context,
    SpeedDisplayVisualTheme visual,
  ) {
    return Selector<BleService, String>(
      selector: (_, bleService) => bleService.systemState,
      builder: (context, systemState, child) {
        _handleSystemStateTransition(context, systemState);

        return Scaffold(
          backgroundColor: visual.canvas,
          body: Stack(
            children: [
              Positioned.fill(
                child: DecoratedBox(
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
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _backgroundMotionController,
                    builder: (context, child) {
                      return CustomPaint(
                        painter: TelemetryLineFieldPainter(
                          strokeColor: visual.strokeSoft,
                          phase: _backgroundMotionController.value,
                        ),
                      );
                    },
                  ),
                ),
              ),
              SafeArea(
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Column(
                      children: [
                        Consumer<BleService>(
                          builder: (context, bleService, child) =>
                              _buildTopBar(bleService, visual),
                        ),
                        const SizedBox(height: 14),
                        Consumer<BleService>(
                          builder: (context, bleService, child) =>
                              _buildRunCoreSection(bleService, visual),
                        ),
                        const SizedBox(height: 14),
                        Consumer<BleService>(
                          builder: (context, bleService, child) =>
                              _buildStatsCards(bleService, visual),
                        ),
                        const SizedBox(height: 12),
                      ],
                    ),
                  ),
                ),
              ),
              if (_showFinishCinematic)
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _frameSweepController,
                    builder: (context, child) {
                      return RunCompletionCinematicOverlay(
                        progress: _frameSweepController.value,
                        maxSpeed: _finishMaxSpeed,
                        elapsedTime: _finishTime,
                        distance: _finishDistance,
                        onDismissRequested: _dismissRunCompletionAnimation,
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopBar(BleService bleService, SpeedDisplayVisualTheme visual) {
    final isReconnecting =
        bleService.connectionStatus == ConnectionStatus.reconnecting;
    final showGpsDetails = _showGpsDetails && !isReconnecting;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: _panelDecoration(visual),
      child: Column(
        children: [
          Row(
            children: [
              _buildFrogMotif(visual),
              const SizedBox(width: 8),
              Expanded(
                child: isReconnecting
                    ? _buildReconnectingStatus(visual)
                    : _buildGPSStatus(bleService, visual),
              ),
              const SizedBox(width: 8),
              _buildRunHistoryButton(visual),
              const SizedBox(width: 8),
              _buildDisconnectButton(bleService, visual),
            ],
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            child: showGpsDetails
                ? Padding(
                    key: const ValueKey('gps-details-open'),
                    padding: const EdgeInsets.only(top: 8),
                    child: _buildGpsDetailsDropdown(bleService, visual),
                  )
                : const SizedBox.shrink(key: ValueKey('gps-details-closed')),
          ),
        ],
      ),
    );
  }

  BoxDecoration _panelDecoration(SpeedDisplayVisualTheme visual) {
    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [visual.surfaceSecondary, visual.surfacePrimary],
      ),
      border: Border.all(color: visual.strokeSoft, width: 1.1),
      boxShadow: [
        BoxShadow(
          color: visual.shadow.withValues(alpha: 0.24),
          blurRadius: 18,
          offset: const Offset(0, 8),
        ),
      ],
    );
  }

  Widget _buildFrogMotif(SpeedDisplayVisualTheme visual) {
    return Container(
      width: _topTileHeight,
      height: _topTileHeight,
      decoration: BoxDecoration(
        color: visual.surfaceRaised,
        border: Border.all(color: visual.strokeSoft),
      ),
      child: Padding(
        padding: const EdgeInsets.all(7),
        child: Image.asset(
          RunCompletionCinematicOverlay.frogSilhouetteAssetPath,
          fit: BoxFit.contain,
          color: visual.textMedium,
          colorBlendMode: BlendMode.srcIn,
          errorBuilder: (context, error, stackTrace) {
            return Icon(Icons.pentagon, size: 16, color: visual.textMuted);
          },
        ),
      ),
    );
  }

  Widget _buildGpsDetailsDropdown(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    final fixType = bleService.gpsFixType;
    final confidencePercent = (bleService.confidence * 100).clamp(0, 100);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: visual.surfaceRaised.withValues(alpha: 0.55),
        border: Border.all(color: visual.strokeSoft, width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Fix Type: $fixType (${_fixTypeLabel(fixType)})',
                  style: TextStyle(
                    color: visual.textMedium,
                    fontSize: 11,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Confidence: ${confidencePercent.toStringAsFixed(0)}%',
                  style: TextStyle(
                    color: visual.textMedium,
                    fontSize: 11,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
          Container(width: 1, height: 30, color: visual.strokeHairline),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Tip: use 10+ sats for accurate timing.',
              style: TextStyle(
                color: visual.textMuted,
                fontSize: 10.5,
                letterSpacing: 0.2,
              ),
              maxLines: 3,
            ),
          ),
        ],
      ),
    );
  }

  String _fixTypeLabel(int fixType) {
    switch (fixType) {
      case 2:
        return '2D';
      case 3:
        return '3D';
      case 4:
        return 'GNSS+DR';
      case 5:
        return 'Time';
      case 1:
        return 'DR only';
      default:
        return 'No fix';
    }
  }

  Widget _buildReconnectingStatus(SpeedDisplayVisualTheme visual) {
    return Container(
      height: _topTileHeight,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: visual.surfaceRaised,
        border: Border.all(color: visual.stateReady.withValues(alpha: 0.54)),
      ),
      child: Row(
        children: [
          Icon(Icons.sync, size: 15, color: visual.stateReady)
              .animate(onPlay: (controller) => controller.repeat())
              .rotate(duration: 900.ms, begin: -0.03, end: 0.03),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'RECONNECTING',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: visual.stateReady,
                fontWeight: FontWeight.w700,
                fontSize: 11,
                letterSpacing: 0.9,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGPSStatus(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    final isFixed = bleService.gpsFixed;
    final satCount = bleService.satelliteCount;
    final accent = isFixed ? visual.stateTiming : visual.stateReady;

    return InkWell(
      onTap: () {
        setState(() {
          _showGpsDetails = !_showGpsDetails;
        });
      },
      child: Container(
        height: _topTileHeight,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: visual.surfaceRaised,
          border: Border.all(color: accent.withValues(alpha: 0.52), width: 1),
        ),
        child: Row(
          children: [
            Icon(Icons.satellite_alt, size: 15, color: accent),
            const SizedBox(width: 6),
            Text(
              '$satCount SAT',
              style: TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
                fontSize: 12,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              _showGpsDetails ? Icons.expand_less : Icons.expand_more,
              size: 14,
              color: visual.textMedium,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRunHistoryButton(SpeedDisplayVisualTheme visual) {
    return SizedBox(
      height: _topTileHeight,
      child: InkWell(
        onTap: () {
          Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const RunHistoryScreen()));
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: visual.surfaceRaised,
            border: Border.all(color: visual.strokeSoft, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history, size: 16, color: visual.textMedium),
              const SizedBox(width: 5),
              Text(
                'RUNS',
                style: TextStyle(
                  color: visual.textStrong,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDisconnectButton(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    return InkWell(
      onTap: () {
        setState(() {
          _showGpsDetails = false;
        });
        bleService.disconnect();
      },
      child: Container(
        height: _topTileHeight,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: visual.surfaceRaised,
          border: Border.all(color: visual.strokeSoft, width: 1),
        ),
        child: Icon(
          Icons.bluetooth_disabled,
          size: 15,
          color: visual.textMedium,
        ),
      ),
    );
  }

  Widget _buildRunCoreSection(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    final stateColor = _getStateColor(bleService.systemState, visual);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      decoration: _panelDecoration(visual),
      child: Column(
        children: [
          Row(
            children: [
              Text(
                'LIVE TELEMETRY',
                style: TextStyle(
                  color: visual.textMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 1.4,
                ),
              ),
              const Spacer(),
              _buildSystemBadge(
                text: bleService.systemState.toUpperCase(),
                color: stateColor,
                visual: visual,
              ),
            ],
          ),
          const SizedBox(height: 6),
          WidgetSpeedometer(
            currentSpeed: bleService.currentSpeed,
            targetSpeed: bleService.targetSpeed,
            targetLabel: bleService.goalType == RunGoalType.distance
                ? 'GOAL ${(bleService.targetDistanceMeters ?? LoggedRun.quarterMileMeters).toStringAsFixed(3)} m'
                : null,
            accentColor: bleService.gpsFixed ? visual.stateTiming : stateColor,
          ),
          const SizedBox(height: 12),
          _buildControlButtons(bleService, visual),
        ],
      ),
    );
  }

  Widget _buildSystemBadge({
    required String text,
    required Color color,
    required SpeedDisplayVisualTheme visual,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: visual.surfaceRaised,
        border: Border.all(color: color.withValues(alpha: 0.52), width: 1),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildStatsCards(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    final isDistanceGoal = bleService.goalType == RunGoalType.distance;
    final targetDistance =
        bleService.targetDistanceMeters ?? LoggedRun.quarterMileMeters;
    final rolloutSuffix = bleService.rolloutEnabled ? ' · 1 ft' : '';

    return Column(
      children: [
        InkWell(
          onTap: () => _showGoalDialog(bleService, visual),
          child: _buildMetricRow(
            icon: Icons.edit_rounded,
            label: isDistanceGoal
                ? 'DISTANCE GOAL$rolloutSuffix'
                : 'SPEED GOAL$rolloutSuffix',
            value: isDistanceGoal
                ? '${targetDistance.toStringAsFixed(3)} m'
                : '${bleService.targetSpeed.toStringAsFixed(1)} km/h',
            visual: visual,
            accent: visual.stateReady,
            showChevron: true,
          ),
        ),
        _buildMetricDivider(visual),
        _buildMetricRow(
          icon: Icons.speed,
          label: 'MAX SPEED',
          value: '${bleService.maxSpeed.toStringAsFixed(1)} km/h',
          visual: visual,
          shouldPulse: _shouldPulse,
        ),
        _buildMetricDivider(visual),
        _buildMetricRow(
          icon: Icons.timer_outlined,
          label: 'TIME',
          value: '${bleService.measuredTime.toStringAsFixed(2)} s',
          visual: visual,
          shouldPulse: _shouldPulse,
        ),
        _buildMetricDivider(visual),
        _buildMetricRow(
          icon: Icons.straighten,
          label: 'DISTANCE',
          value: '${bleService.distance.toStringAsFixed(1)} m',
          visual: visual,
          shouldPulse: _shouldPulse,
        ),
      ],
    );
  }

  Widget _buildMetricRow({
    required IconData icon,
    required String label,
    required String value,
    required SpeedDisplayVisualTheme visual,
    Color? accent,
    bool showChevron = false,
    bool shouldPulse = false,
  }) {
    final iconColor = accent ?? visual.textMedium;
    final valueColor = accent ?? visual.textStrong;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AnimatedScale(
            duration: const Duration(milliseconds: 220),
            scale: shouldPulse ? 1.12 : 1,
            curve: Curves.easeOutBack,
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: visual.textMuted,
                    fontSize: 10,
                    letterSpacing: 0.95,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: valueColor,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    letterSpacing: 0.2,
                  ),
                ),
              ],
            ),
          ),
          if (showChevron)
            Icon(Icons.chevron_right, size: 16, color: visual.textMuted),
        ],
      ),
    );
  }

  Widget _buildMetricDivider(SpeedDisplayVisualTheme visual) {
    return Divider(
      height: 1,
      thickness: 1,
      color: visual.strokeHairline.withValues(alpha: 0.7),
    );
  }

  Color _getStateColor(String state, SpeedDisplayVisualTheme visual) {
    switch (state.toLowerCase()) {
      case 'ready':
      case 'armed':
        return visual.stateReady;
      case 'timing':
        return visual.stateTiming;
      case 'finished':
        return visual.stateFinished;
      case 'error':
      case 'fault':
        return visual.stateError;
      case 'idle':
      default:
        return visual.stateIdle;
    }
  }

  Widget _buildControlButtons(
    BleService bleService,
    SpeedDisplayVisualTheme visual,
  ) {
    final isArmed = bleService.isArmed;
    final isTiming = bleService.systemState.toLowerCase() == 'timing';
    final canArm = bleService.gpsFixed && !isTiming;
    final armAccent = isArmed ? visual.stateReady : visual.stateTiming;

    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: canArm ? () => bleService.armSystem() : null,
            icon: Icon(isArmed ? Icons.stop : Icons.play_arrow, size: 20),
            label: Text(isArmed ? 'ARMED' : 'ARM SYSTEM'),
            style: FilledButton.styleFrom(
              backgroundColor: visual.surfaceRaised,
              foregroundColor: armAccent,
              disabledBackgroundColor: visual.surfacePrimary,
              disabledForegroundColor: visual.textMuted,
              side: BorderSide(
                color: armAccent.withValues(alpha: 0.45),
                width: 1,
              ),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: const RoundedRectangleBorder(),
              textStyle: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        OutlinedButton.icon(
          onPressed: () {
            if (isTiming) {
              bleService.stopAndSaveRun();
            } else {
              bleService.resetSystem();
            }
            _triggerPulse();
          },
          style: OutlinedButton.styleFrom(
            foregroundColor: visual.stateError,
            side: BorderSide(color: visual.stateError.withValues(alpha: 0.50)),
            shape: const RoundedRectangleBorder(),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          ),
          icon: Icon(isTiming ? Icons.save_alt : Icons.refresh, size: 22),
          label: Text(isTiming ? 'SAVE' : 'RESET'),
        ),
      ],
    );
  }

  void _showGoalDialog(BleService bleService, SpeedDisplayVisualTheme visual) {
    _targetSpeedController.text = bleService.targetSpeed.toStringAsFixed(0);
    _targetDistanceController.text =
        (bleService.targetDistanceMeters ?? LoggedRun.quarterMileMeters)
            .toStringAsFixed(3);
    var selectedGoalType = bleService.goalType;
    var rolloutEnabled = bleService.rolloutEnabled;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final isSpeed = selectedGoalType == RunGoalType.speed;

          InputDecoration inputDecoration({
            required String label,
            required String suffix,
          }) {
            return InputDecoration(
              labelText: label,
              labelStyle: TextStyle(color: visual.textMuted),
              suffixText: suffix,
              suffixStyle: TextStyle(color: visual.textMuted),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide(color: visual.strokeSoft),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.zero,
                borderSide: BorderSide(
                  color: visual.stateReady.withValues(alpha: 0.75),
                ),
              ),
            );
          }

          return AlertDialog(
            backgroundColor: visual.surfacePrimary,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: visual.strokeSoft),
              borderRadius: BorderRadius.zero,
            ),
            title: Text(
              'Set Goal',
              style: TextStyle(
                color: visual.textStrong,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SegmentedButton<RunGoalType>(
                    segments: const [
                      ButtonSegment(
                        value: RunGoalType.speed,
                        icon: Icon(Icons.speed),
                        label: Text('Speed'),
                      ),
                      ButtonSegment(
                        value: RunGoalType.distance,
                        icon: Icon(Icons.straighten),
                        label: Text('Distance'),
                      ),
                    ],
                    selected: {selectedGoalType},
                    onSelectionChanged: (selection) {
                      setDialogState(() {
                        selectedGoalType = selection.first;
                      });
                    },
                  ),
                  const SizedBox(height: 18),
                  if (isSpeed)
                    TextField(
                      controller: _targetSpeedController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: visual.textStrong),
                      decoration: inputDecoration(
                        label: 'Speed',
                        suffix: 'km/h',
                      ),
                    )
                  else ...[
                    TextField(
                      controller: _targetDistanceController,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: visual.textStrong),
                      decoration: inputDecoration(
                        label: 'Distance',
                        suffix: 'm',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          setDialogState(() {
                            _targetDistanceController.text = LoggedRun
                                .quarterMileMeters
                                .toStringAsFixed(3);
                          });
                        },
                        icon: const Icon(Icons.flag_outlined, size: 18),
                        label: const Text('1/4 mile'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: visual.stateReady,
                          side: BorderSide(
                            color: visual.stateReady.withValues(alpha: 0.45),
                          ),
                          shape: const RoundedRectangleBorder(),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '1 ft rollout',
                      style: TextStyle(color: visual.textStrong),
                    ),
                    value: rolloutEnabled,
                    activeThumbColor: visual.stateReady,
                    onChanged: (value) {
                      setDialogState(() {
                        rolloutEnabled = value;
                      });
                    },
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'Cancel',
                  style: TextStyle(color: visual.textMuted),
                ),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: visual.surfaceRaised,
                  foregroundColor: visual.stateReady,
                  side: BorderSide(
                    color: visual.stateReady.withValues(alpha: 0.45),
                  ),
                  shape: const RoundedRectangleBorder(),
                ),
                onPressed: () async {
                  final success = isSpeed
                      ? await _applySpeedGoal(bleService)
                      : await _applyDistanceGoal(bleService);

                  if (!success) {
                    return;
                  }

                  await bleService.setRolloutEnabled(rolloutEnabled);

                  if (context.mounted) {
                    Navigator.pop(context);
                  }
                },
                child: const Text('Set'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _applySpeedGoal(BleService bleService) {
    final speed = double.tryParse(_targetSpeedController.text);
    if (speed == null || speed <= 0) {
      return Future.value(false);
    }

    return bleService.setTargetSpeed(speed);
  }

  Future<bool> _applyDistanceGoal(BleService bleService) {
    final distance = double.tryParse(_targetDistanceController.text);
    if (distance == null ||
        distance <= LoggedRun.defaultRolloutDistanceMeters) {
      return Future.value(false);
    }

    return bleService.setGoalDistance(distance);
  }
}
