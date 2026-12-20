import 'package:material_ui/material_ui.dart';

import '../../bootstrap/contracts.dart';
import 'data_transfer.dart';
import 'portable_data.dart';
import 'settings_validation.dart';

/// Settings and local data management screen for Pomodoro rhythm,
/// daily targets, and portable JSON export/import.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.storage,
    required this.settings,
    required this.onSaved,
    this.dataTransfer,
  });

  final StorageAdapter storage;
  final Future<TimerSettings> settings;
  final VoidCallback onSaved;
  final DataTransferPort? dataTransfer;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _focus = TextEditingController();
  final _short = TextEditingController();
  final _long = TextEditingController();
  final _work = TextEditingController();
  final _study = TextEditingController();

  bool _loaded = false;
  bool _busy = false;
  Map<SettingsField, String> _fieldErrors = const {};
  String? _statusMessage;
  bool _statusIsError = false;

  DataTransferPort get _transfer =>
      widget.dataTransfer ?? StorageBackedDataTransfer(storage: widget.storage);

  @override
  void dispose() {
    _focus.dispose();
    _short.dispose();
    _long.dispose();
    _work.dispose();
    _study.dispose();
    super.dispose();
  }

  void _populateFields(TimerSettings settings) {
    _focus.text = '${settings.focusMinutes}';
    _short.text = '${settings.shortBreakMinutes}';
    _long.text = '${settings.longBreakMinutes}';
    _work.text = '${settings.workTarget}';
    _study.text = '${settings.studyTarget}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TimerSettings>(
    future: widget.settings,
    builder: (context, result) {
      if (result.hasData && !_loaded) {
        _loaded = true;
        _populateFields(result.data!);
      }
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Settings', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Shape your focus rhythm to fit the day.',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 22),
            if (_statusMessage != null) ...[
              _StatusBanner(
                message: _statusMessage!,
                isError: _statusIsError,
              ),
              const SizedBox(height: 16),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Timer rhythm & daily targets',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Changes apply to newly started timers.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    _NumberField(
                      label: 'Focus length (minutes)',
                      controller: _focus,
                      errorText: _fieldErrors[SettingsField.focusMinutes],
                      textInputAction: TextInputAction.next,
                    ),
                    _NumberField(
                      label: 'Short break (minutes)',
                      controller: _short,
                      errorText: _fieldErrors[SettingsField.shortBreakMinutes],
                      textInputAction: TextInputAction.next,
                    ),
                    _NumberField(
                      label: 'Long break (minutes)',
                      controller: _long,
                      errorText: _fieldErrors[SettingsField.longBreakMinutes],
                      textInputAction: TextInputAction.next,
                    ),
                    _NumberField(
                      label: 'Work target per day',
                      controller: _work,
                      errorText: _fieldErrors[SettingsField.workTarget],
                      textInputAction: TextInputAction.next,
                    ),
                    _NumberField(
                      label: 'Study target per day',
                      controller: _study,
                      errorText: _fieldErrors[SettingsField.studyTarget],
                      textInputAction: TextInputAction.done,
                    ),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: _loaded && !_busy ? _save : null,
                      child: const Text('Save settings'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Data management',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Export your settings and completed sessions as portable JSON, or restore from a backup file.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _exportData,
                          icon: const Icon(Icons.upload_file_outlined),
                          label: const Text('Export data'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _busy ? null : _importData,
                          icon: const Icon(Icons.download_outlined),
                          label: const Text('Import data'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  void _setStatus(String message, {required bool isError}) {
    setState(() {
      _statusMessage = message;
      _statusIsError = isError;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _save() async {
    final result = SettingsValidator.validateAll(
      focus: _focus.text,
      shortBreak: _short.text,
      longBreak: _long.text,
      workTarget: _work.text,
      studyTarget: _study.text,
    );

    switch (result) {
      case SettingsValidationFailure(:final fieldErrors):
        setState(() => _fieldErrors = fieldErrors);
        _setStatus(
          'Enter a whole number from ${SettingsValidator.minValue} to ${SettingsValidator.maxValue}.',
          isError: true,
        );
      case SettingsValidationSuccess(:final settings):
        setState(() {
          _fieldErrors = const {};
          _busy = true;
        });
        try {
          await widget.storage.writeSettings(settings);
          widget.onSaved();
          if (mounted) {
            _setStatus(
              'Settings saved. Changes apply to newly started timers.',
              isError: false,
            );
          }
        } finally {
          if (mounted) {
            setState(() => _busy = false);
          }
        }
    }
  }

  Future<void> _exportData() async {
    setState(() => _busy = true);
    try {
      final result = await _transfer.exportData();
      if (!mounted) return;
      switch (result) {
        case ExportSuccess(:final sessionCount):
          _setStatus(
            'Exported $sessionCount sessions and settings.',
            isError: false,
          );
        case ExportCancelled():
          break;
        case ExportFailure(:final message):
          _setStatus(message, isError: true);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _importData() async {
    setState(() => _busy = true);
    ImportPickResult pickResult;
    try {
      pickResult = await _transfer.pickImportData();
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
    if (!mounted) return;

    switch (pickResult) {
      case ImportPickCancelled():
        return;
      case ImportPickError(:final message):
        _setStatus('Import failed: $message', isError: true);
      case ImportPickReady(:final preview):
        final confirmed = await _showImportConfirmationDialog(preview);
        if (!confirmed || !mounted) return;
        setState(() => _busy = true);
        try {
          final commitResult = await _transfer.commitImport(preview);
          if (!mounted) return;
          switch (commitResult) {
            case ImportCommitSuccess(:final importedSessionsCount):
              _populateFields(preview.settings);
              _fieldErrors = const {};
              widget.onSaved();
              _setStatus(
                'Imported $importedSessionsCount new sessions and updated settings.',
                isError: false,
              );
            case ImportCommitFailure(:final message):
              _setStatus(message, isError: true);
          }
        } finally {
          if (mounted) {
            setState(() => _busy = false);
          }
        }
    }
  }

  Future<bool> _showImportConfirmationDialog(ImportPreview preview) async {
    final s = preview.settings;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Import confirmation'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Settings: ${s.focusMinutes} min focus, '
              '${s.shortBreakMinutes} min short break, '
              '${s.longBreakMinutes} min long break.',
            ),
            const SizedBox(height: 6),
            Text('Daily targets: Work ${s.workTarget}, Study ${s.studyTarget}.'),
            const SizedBox(height: 6),
            Text(
              'Sessions: ${preview.newSessionsCount} new to add '
              '(${preview.duplicateSessionsCount} already saved).',
            ),
            const SizedBox(height: 10),
            const Text(
              'Active timers and pending alarms on this device will not be changed.',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm import'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({
    required this.label,
    required this.controller,
    required this.errorText,
    required this.textInputAction,
  });

  final String label;
  final TextEditingController controller;
  final String? errorText;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      label: label,
      child: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        textInputAction: textInputAction,
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          border: const OutlineInputBorder(),
        ),
      ),
    ),
  );
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = isError
        ? scheme.errorContainer
        : scheme.secondaryContainer;
    final foreground = isError
        ? scheme.onErrorContainer
        : scheme.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      label: isError ? 'Validation error: $message' : message,
      child: Card(
        color: background,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.check_circle_outline,
                color: foreground,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(message, style: TextStyle(color: foreground)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
