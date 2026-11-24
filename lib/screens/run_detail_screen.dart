import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/logged_run.dart';
import '../models/telemetry_sample.dart';

class RunDetailScreen extends StatelessWidget {
  const RunDetailScreen({required this.run, super.key});

  final LoggedRun run;

  // cache DateFormat as a static variable to avoid recreation
  static final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_dateFormatter.format(run.startTime.toLocal())),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _SummaryGrid(run: run),
            if (run.slopeAcceptable != null) ...[
              const SizedBox(height: 16),
              _SlopeNotice(run: run),
            ],
            const SizedBox(height: 24),
            _AccelerationChart(run: run),
            const SizedBox(height: 24),
            _SamplesTable(run: run),
          ],
        ),
      ),
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.run});

  final LoggedRun run;

  @override
  Widget build(BuildContext context) {
    final targetDistance = run.targetDistanceMeters;
    final tiles = <_SummaryTile>[
      _SummaryTile(
        label: 'Goal',
        value: run.goalType == RunGoalType.distance
            ? '${targetDistance?.toStringAsFixed(3) ?? 'N/A'} m'
            : '${run.targetSpeed.toStringAsFixed(0)} km/h',
      ),
      _SummaryTile(
        label: 'Rollout',
        value: run.rolloutEnabled
            ? '${run.rolloutDistanceMeters.toStringAsFixed(4)} m'
            : 'Off',
      ),
      _SummaryTile(
        label: 'Max Speed',
        value: '${run.maxSpeed.toStringAsFixed(1)} km/h',
      ),
      _SummaryTile(
        label: 'Total Time',
        value: '${run.totalTime.toStringAsFixed(2)} s',
      ),
      _SummaryTile(
        label: 'Distance',
        value: '${(run.totalDistance / 1000).toStringAsFixed(3)} km',
      ),
      if (run.goalType == RunGoalType.distance)
        _SummaryTile(
          label: 'Distance Time',
          value: formatMetric(run.metrics.targetDistanceTime),
        ),
      if (run.goalType == RunGoalType.distance)
        _SummaryTile(
          label: 'Distance Trap',
          value: run.metrics.targetDistanceTrapSpeed == null
              ? '—'
              : '${run.metrics.targetDistanceTrapSpeed!.toStringAsFixed(1)} km/h',
        ),
      _SummaryTile(
        label: '0-50 km/h',
        value: formatMetric(run.metrics.zeroTo50),
      ),
      _SummaryTile(
        label: '0-${run.targetSpeed.toStringAsFixed(0)} km/h',
        value: formatMetric(run.metrics.zeroToTarget),
      ),
      _SummaryTile(
        label: '0-60 mph',
        value: formatMetric(run.metrics.zeroTo60Mph),
      ),
      if (run.metrics.rolloutTime != null)
        _SummaryTile(
          label: '1 ft Rollout',
          value: formatMetric(run.metrics.rolloutTime),
        ),
      _SummaryTile(
        label: '1/4 Mile',
        value: formatMetric(run.metrics.quarterMileTime),
      ),
      _SummaryTile(
        label: 'Trap Speed',
        value: run.metrics.quarterMileTrapSpeed == null
            ? '—'
            : '${run.metrics.quarterMileTrapSpeed!.toStringAsFixed(1)} km/h',
      ),
      if (run.metrics.elevationChangeMeters != null)
        _SummaryTile(
          label: 'Elevation Change',
          value: '${run.metrics.elevationChangeMeters!.toStringAsFixed(2)} m',
        ),
      if (run.metrics.averageGradePercent != null)
        _SummaryTile(
          label: 'Average Grade',
          value: '${run.metrics.averageGradePercent!.toStringAsFixed(2)} %',
        ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 12.0;
        final screenWidth = constraints.maxWidth;
        final columns = screenWidth >= 900
            ? 3
            : screenWidth >= 320
            ? 2
            : 1;
        final effectiveColumns = columns <= 0 ? 1 : columns;
        final itemWidth = effectiveColumns == 1
            ? screenWidth
            : (screenWidth - spacing * (effectiveColumns - 1)) /
                  effectiveColumns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: tiles
              .map((tile) => SizedBox(width: itemWidth, child: tile))
              .toList(),
        );
      },
    );
  }

  String formatMetric(double? value) {
    if (value == null) return '—';
    return '${value.toStringAsFixed(2)} s';
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 12),
          Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}

class _SlopeNotice extends StatelessWidget {
  const _SlopeNotice({required this.run});

  final LoggedRun run;

  @override
  Widget build(BuildContext context) {
    final ok = run.slopeAcceptable!;
    final grade = run.metrics.averageGradePercent!.toStringAsFixed(2);
    final limit = LoggedRun.maxAcceptableGradePercent.toStringAsFixed(1);
    final color = ok ? Colors.green : Colors.orange;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Row(
        children: [
          Icon(ok ? Icons.check_circle : Icons.warning_amber, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              ok
                  ? 'Road grade $grade % is within ±$limit %. Result is comparable.'
                  : 'Road grade $grade % exceeds ±$limit %. Result is not comparable.',
            ),
          ),
        ],
      ),
    );
  }
}

class _AccelerationChart extends StatelessWidget {
  const _AccelerationChart({required this.run});

  final LoggedRun run;

  @override
  Widget build(BuildContext context) {
    if (run.samples.isEmpty) {
      return const SizedBox();
    }

    final spots = _generateOptimizedSpots(run.samples, (s) => s.speedKmh);

    final maxSpeed = run.samples.fold<double>(
      0,
      (prev, sample) => sample.speedKmh > prev ? sample.speedKmh : prev,
    );
    final maxY = _niceSpeedCeiling(maxSpeed);
    final yInterval = _niceSpeedInterval(maxY);

    // Altitude shares the speed axis: it is scaled into 0..maxY and the
    // right axis converts the values back to metres.
    final hasAltitude = run.samples.every((s) => s.altitudeMeters != null);
    final altitudes = hasAltitude
        ? run.samples.map((s) => s.altitudeMeters!).toList()
        : const <double>[];
    final minAltitude = hasAltitude ? altitudes.reduce(math.min) : 0.0;
    final altitudeRange = hasAltitude
        ? math.max(altitudes.reduce(math.max) - minAltitude, 2.0)
        : 1.0;
    double toChartY(double altitude) =>
        (altitude - minAltitude) / altitudeRange * maxY;
    double toAltitude(double chartY) =>
        minAltitude + chartY / maxY * altitudeRange;

    final altitudeColor = Theme.of(context).colorScheme.tertiary;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Acceleration Curve',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (hasAltitude)
              Text(
                'Speed (km/h, left) · Altitude (m, right)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            const SizedBox(height: 16),
            SizedBox(
              height: 240,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: run.rawTotalTime + 0.2,
                  minY: 0,
                  maxY: maxY,
                  gridData: FlGridData(show: true),
                  borderData: FlBorderData(show: true),
                  lineTouchData: LineTouchData(
                    touchTooltipData: LineTouchTooltipData(
                      fitInsideHorizontally: true,
                      fitInsideVertically: true,
                      getTooltipItems: (touchedSpots) => touchedSpots.map((
                        spot,
                      ) {
                        // Bar 0 is speed; bar 1 is altitude scaled onto the
                        // speed axis, so convert it back to metres.
                        final isSpeed = spot.barIndex == 0;
                        final text = isSpeed
                            ? '${spot.x.toStringAsFixed(2)} s\n'
                                  '${spot.y.toStringAsFixed(1)} km/h'
                            : '${toAltitude(spot.y).toStringAsFixed(2)} m';
                        return LineTooltipItem(
                          text,
                          TextStyle(
                            color: spot.bar.color,
                            fontWeight: FontWeight.bold,
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  titlesData: FlTitlesData(
                    leftTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 42,
                        interval: yInterval,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            value.round().toString(),
                            style: Theme.of(context).textTheme.bodySmall,
                            textAlign: TextAlign.right,
                          );
                        },
                      ),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 32,
                        getTitlesWidget: (value, meta) {
                          // The axis ends 0.2 s past the run; skip that
                          // off-interval end label so it does not overlap.
                          if (value == meta.max &&
                              value % meta.appliedInterval != 0) {
                            return const SizedBox.shrink();
                          }
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            child: Text(
                              meta.formattedValue,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          );
                        },
                      ),
                    ),
                    rightTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: hasAltitude,
                        reservedSize: 42,
                        interval: yInterval,
                        getTitlesWidget: (value, meta) {
                          return Text(
                            toAltitude(value).toStringAsFixed(1),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: altitudeColor),
                          );
                        },
                      ),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      spots: spots,
                      isCurved: false,
                      color: Theme.of(context).colorScheme.primary,
                      barWidth: 3,
                      dotData: const FlDotData(show: false),
                    ),
                    if (hasAltitude)
                      LineChartBarData(
                        spots: _generateOptimizedSpots(
                          run.samples,
                          (s) => toChartY(s.altitudeMeters!),
                        ),
                        isCurved: false,
                        color: altitudeColor,
                        barWidth: 2,
                        dashArray: [6, 4],
                        dotData: const FlDotData(show: false),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  double _niceSpeedCeiling(double maxSpeed) {
    final target = math.max(10.0, maxSpeed * 1.12);
    final step = _niceSpeedInterval(target);
    return (target / step).ceil() * step;
  }

  double _niceSpeedInterval(double maxY) {
    if (maxY <= 20) return 5;
    if (maxY <= 60) return 10;
    if (maxY <= 160) return 20;
    return 50;
  }

  // Optimize chart data by reducing points for large datasets
  List<FlSpot> _generateOptimizedSpots(
    List<TelemetrySample> samples,
    double Function(TelemetrySample sample) valueOf,
  ) {
    if (samples.isEmpty) return [];

    if (samples.length <= 200) {
      return samples
          .map((sample) => FlSpot(sample.elapsedTime, valueOf(sample)))
          .toList();
    }

    final step = samples.length / 200;
    final spots = <FlSpot>[];

    final firstSample = samples.first;
    final lastSample = samples.last;

    spots.add(FlSpot(firstSample.elapsedTime, valueOf(firstSample)));

    for (var i = 1; i < samples.length - 1; i++) {
      if (i % step.ceil() == 0) {
        final sample = samples[i];
        spots.add(FlSpot(sample.elapsedTime, valueOf(sample)));
      }
    }

    spots.add(FlSpot(lastSample.elapsedTime, valueOf(lastSample)));

    return spots;
  }
}

class _SamplesTable extends StatelessWidget {
  const _SamplesTable({required this.run});

  final LoggedRun run;

  @override
  Widget build(BuildContext context) {
    if (run.samples.isEmpty) {
      return const SizedBox();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Samples (${run.samples.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            Table(
              columnWidths: const {
                0: FixedColumnWidth(80),
                1: FixedColumnWidth(100),
                2: FixedColumnWidth(100),
              },
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              children: [
                const TableRow(
                  decoration: BoxDecoration(color: Color(0x11000000)),
                  children: [
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text('Time (s)', textAlign: TextAlign.center),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text('Speed (km/h)', textAlign: TextAlign.center),
                    ),
                    Padding(
                      padding: EdgeInsets.symmetric(vertical: 6),
                      child: Text('Distance (m)', textAlign: TextAlign.center),
                    ),
                  ],
                ),
                ...run.samples.map(
                  (sample) => TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          sample.elapsedTime.toStringAsFixed(2),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          sample.speedKmh.toStringAsFixed(1),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          sample.distanceMeters.toStringAsFixed(3),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
