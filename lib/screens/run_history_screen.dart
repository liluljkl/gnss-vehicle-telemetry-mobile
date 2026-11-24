import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/logged_run.dart';
import '../services/csv_export_service.dart';
import '../services/run_log_service.dart';
import 'run_detail_screen.dart';

class RunHistoryScreen extends StatefulWidget {
  const RunHistoryScreen({super.key});

  @override
  State<RunHistoryScreen> createState() => _RunHistoryScreenState();
}

class _RunHistoryScreenState extends State<RunHistoryScreen> {
  bool _isSelectionMode = false;
  final Set<String> _selectedRunIds = {};
  final CsvExportService _csvExportService = CsvExportService();

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      if (!_isSelectionMode) {
        _selectedRunIds.clear();
      }
    });
  }

  void _toggleRunSelection(String runId) {
    setState(() {
      if (_selectedRunIds.contains(runId)) {
        _selectedRunIds.remove(runId);
      } else {
        _selectedRunIds.add(runId);
      }
    });
  }

  void _showMessage(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: Duration(seconds: isError ? 3 : 2),
        backgroundColor: isError ? Colors.red : null,
      ),
    );
  }

  Future<void> _deleteSelectedRuns(BuildContext context) async {
    if (_selectedRunIds.isEmpty) return;

    // Extract service reference and message helper before async operation
    final runLogService = context.read<RunLogService>();
    final selectedCount = _selectedRunIds.length;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Runs'),
        content: Text(
          'Are you sure you want to delete $selectedCount run(s)? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    var deletedCount = 0;
    var failedCount = 0;
    for (final runId in _selectedRunIds) {
      try {
        final run = runLogService.runs.firstWhere(
          (r) => r.id == runId,
          orElse: () => throw Exception('Run not found'),
        );
        await runLogService.deleteRun(run);
        deletedCount++;
      } catch (error) {
        debugPrint('Error deleting run $runId: $error');
        failedCount++;
      }
    }

    if (!mounted) return;

    setState(() {
      _selectedRunIds.clear();
      _isSelectionMode = false;
    });

    if (failedCount == 0) {
      _showMessage('Deleted $deletedCount run(s)');
      return;
    }

    _showMessage(
      'Deleted $deletedCount of $selectedCount run(s). Failed: $failedCount.',
      isError: true,
    );
  }

  Future<void> _exportSelectedRuns(BuildContext context) async {
    if (_selectedRunIds.isEmpty) return;

    final runLogService = context.read<RunLogService>();
    final runsToExport = runLogService.runs
        .where((r) => _selectedRunIds.contains(r.id))
        .toList();

    try {
      final filename = _csvExportService.generateFilename(
        runCount: runsToExport.length,
      );
      final filePath = await _csvExportService.pickExportFilePath(
        suggestedFileName: filename,
      );
      if (filePath == null) {
        _showMessage('Export canceled');
        return;
      }

      // Export
      await _csvExportService.exportRunsToCsv(runsToExport, filePath);

      if (!mounted) return;

      setState(() {
        _selectedRunIds.clear();
        _isSelectionMode = false;
      });

      _showMessage('Exported: $filePath');
    } catch (error) {
      if (!mounted) return;
      _showMessage('Export failed: $error', isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: _isSelectionMode
            ? Text('${_selectedRunIds.length} selected')
            : const Text('Saved Runs'),
        actions: [
          if (_isSelectionMode) ...[
            IconButton(
              icon: const Icon(Icons.file_download),
              onPressed: _selectedRunIds.isEmpty
                  ? null
                  : () => _exportSelectedRuns(context),
              tooltip: 'Export Selected',
            ),
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: _selectedRunIds.isEmpty
                  ? null
                  : () => _deleteSelectedRuns(context),
              tooltip: 'Delete Selected',
            ),
            IconButton(
              icon: const Icon(Icons.close),
              onPressed: _toggleSelectionMode,
              tooltip: 'Cancel',
            ),
          ] else
            IconButton(
              icon: const Icon(Icons.checklist),
              onPressed: _toggleSelectionMode,
              tooltip: 'Select Runs',
            ),
        ],
      ),
      body: Consumer<RunLogService>(
        builder: (context, runLogService, child) {
          if (runLogService.isLoading && runLogService.runs.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          if (runLogService.runs.isEmpty) {
            return const _EmptyState();
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: runLogService.runs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final run = runLogService.runs[index];
              return _RunListTile(
                key: ValueKey(run.id),
                run: run,
                isSelectionMode: _isSelectionMode,
                isSelected: _selectedRunIds.contains(run.id),
                onSelectionChanged: (selected) {
                  _toggleRunSelection(run.id);
                },
                onTap: _isSelectionMode
                    ? null
                    : () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => RunDetailScreen(run: run),
                          ),
                        );
                      },
              );
            },
          );
        },
      ),
    );
  }
}

class _RunListTile extends StatelessWidget {
  const _RunListTile({
    super.key,
    required this.run,
    required this.isSelectionMode,
    required this.isSelected,
    required this.onSelectionChanged,
    required this.onTap,
  });

  final LoggedRun run;
  final bool isSelectionMode;
  final bool isSelected;
  final ValueChanged<bool> onSelectionChanged;
  final VoidCallback? onTap;

  static final DateFormat _dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');

  @override
  Widget build(BuildContext context) {
    String formatMetric(double? value, {String unit = 's'}) {
      if (value == null) return '—';
      return '${value.toStringAsFixed(2)} $unit';
    }

    final isDistanceGoal = run.goalType == RunGoalType.distance;
    final goalLabel = isDistanceGoal
        ? '${run.targetDistanceMeters?.toStringAsFixed(3) ?? 'N/A'} m'
        : '0-${run.targetSpeed.toStringAsFixed(0)} km/h';
    final goalValue = isDistanceGoal
        ? formatMetric(run.metrics.targetDistanceTime)
        : formatMetric(run.metrics.zeroToTarget);

    return Card(
      color: isSelected ? Theme.of(context).colorScheme.primaryContainer : null,
      child: InkWell(
        onTap: isSelectionMode ? () => onSelectionChanged(!isSelected) : onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              if (isSelectionMode) ...[
                Checkbox(
                  value: isSelected,
                  onChanged: (value) => onSelectionChanged(value ?? false),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _dateFormatter.format(run.startTime.toLocal()),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        _MetricChip(
                          label: '0-50 km/h',
                          value: formatMetric(run.metrics.zeroTo50),
                        ),
                        _MetricChip(label: goalLabel, value: goalValue),
                        _MetricChip(
                          label: 'Rollout',
                          value: run.rolloutEnabled ? '1 ft' : 'Off',
                        ),
                        _MetricChip(
                          label: '1/4 mile',
                          value: formatMetric(run.metrics.quarterMileTime),
                        ),
                        _MetricChip(
                          label: 'Trap Speed',
                          value: run.metrics.quarterMileTrapSpeed == null
                              ? '—'
                              : '${run.metrics.quarterMileTrapSpeed!.toStringAsFixed(1)} km/h',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.labelSmall),
          const SizedBox(height: 4),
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history,
              size: 72,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            const Text(
              'No runs saved yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Complete a timed run to automatically save it here.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
