import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

enum PomodoroThemeMode { system, light, dark }

@immutable
class PomodoroSettingsValue {
  const PomodoroSettingsValue({
    this.focusMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.pomodorosBeforeLongBreak = 4,
    this.workDailyTarget = 6,
    this.studyDailyTarget = 6,
    this.screenBreakMinutes = 20,
    this.themeMode = PomodoroThemeMode.system,
  });
  final int focusMinutes,
      shortBreakMinutes,
      longBreakMinutes,
      pomodorosBeforeLongBreak,
      workDailyTarget,
      studyDailyTarget,
      screenBreakMinutes;
  final PomodoroThemeMode themeMode;
  PomodoroSettingsValue copyWith({
    int? focusMinutes,
    int? shortBreakMinutes,
    int? longBreakMinutes,
    int? pomodorosBeforeLongBreak,
    int? workDailyTarget,
    int? studyDailyTarget,
    int? screenBreakMinutes,
    PomodoroThemeMode? themeMode,
  }) => PomodoroSettingsValue(
    focusMinutes: focusMinutes ?? this.focusMinutes,
    shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
    longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes,
    pomodorosBeforeLongBreak:
        pomodorosBeforeLongBreak ?? this.pomodorosBeforeLongBreak,
    workDailyTarget: workDailyTarget ?? this.workDailyTarget,
    studyDailyTarget: studyDailyTarget ?? this.studyDailyTarget,
    screenBreakMinutes: screenBreakMinutes ?? this.screenBreakMinutes,
    themeMode: themeMode ?? this.themeMode,
  );
  Map<String, Object> toJson() => {
    'focusMinutes': focusMinutes,
    'shortBreakMinutes': shortBreakMinutes,
    'longBreakMinutes': longBreakMinutes,
    'pomodorosBeforeLongBreak': pomodorosBeforeLongBreak,
    'workDailyTarget': workDailyTarget,
    'studyDailyTarget': studyDailyTarget,
    'screenBreakMinutes': screenBreakMinutes,
    'themeMode': themeMode.name,
  };
  factory PomodoroSettingsValue.fromJson(Object? value) {
    if (value is! Map<String, dynamic>) {
      throw const FormatException('This is not a supported Pomodoro backup.');
    }
    if (value['schemaVersion'] != 1) {
      throw const FormatException('Unsupported backup version');
    }
    if (value['settings'] is! Map) {
      throw const FormatException('Backup settings must be an object.');
    }
    final rawSettings = Map<String, dynamic>.from(value['settings'] as Map);
    // The local storage exporter uses millisecond fields. The settings-only
    // editor backup uses minute fields and keeps schemaVersion at the root.
    final map = rawSettings.containsKey('focusDurationMs')
        ? <String, dynamic>{
            'focusMinutes': (rawSettings['focusDurationMs'] as int) ~/ 60000,
            'shortBreakMinutes':
                (rawSettings['shortBreakDurationMs'] as int) ~/ 60000,
            'longBreakMinutes':
                (rawSettings['longBreakDurationMs'] as int) ~/ 60000,
            'pomodorosBeforeLongBreak': rawSettings['pomodorosPerLongBreak'],
            'workDailyTarget': rawSettings['workDailyTarget'],
            'studyDailyTarget': rawSettings['studyDailyTarget'],
            'screenBreakMinutes':
                (rawSettings['screenBreakDurationMs'] as int) ~/ 60000,
            'themeMode': 'system',
          }
        : rawSettings;
    int number(String key, int min, int max) {
      final n = map[key];
      if (n is! int || n < min || n > max) {
        throw FormatException('Invalid setting: $key');
      }
      return n;
    }

    final mode = PomodoroThemeMode.values
        .where((e) => e.name == map['themeMode'])
        .firstOrNull;
    if (mode == null) throw const FormatException('Invalid theme mode.');
    return PomodoroSettingsValue(
      focusMinutes: number('focusMinutes', 1, 180),
      shortBreakMinutes: number('shortBreakMinutes', 1, 60),
      longBreakMinutes: number('longBreakMinutes', 1, 90),
      pomodorosBeforeLongBreak: number('pomodorosBeforeLongBreak', 1, 12),
      workDailyTarget: number('workDailyTarget', 1, 30),
      studyDailyTarget: number('studyDailyTarget', 1, 30),
      screenBreakMinutes: number('screenBreakMinutes', 1, 180),
      themeMode: mode,
    );
  }
}

class SettingsScreenBinding {
  const SettingsScreenBinding({
    required this.listenable,
    required this.readSettings,
    required this.saveSettings,
    this.exportBackup,
    this.importBackup,
    this.testBell,
    this.requestAlarmPermissions,
  });
  final Listenable listenable;
  final PomodoroSettingsValue Function() readSettings;
  final Future<void> Function(PomodoroSettingsValue) saveSettings;
  final Future<String> Function()? exportBackup;
  final Future<void> Function(String)? importBackup;
  final Future<void> Function()? testBell, requestAlarmPermissions;
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.binding,
    this.initialSettings = const PomodoroSettingsValue(),
  });
  final SettingsScreenBinding? binding;
  final PomodoroSettingsValue initialSettings;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late PomodoroSettingsValue local;
  final AudioPlayer player = AudioPlayer();
  final TextEditingController importController = TextEditingController();
  @override
  void initState() {
    super.initState();
    local = widget.initialSettings;
    widget.binding?.listenable.addListener(refresh);
  }

  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.binding?.listenable != widget.binding?.listenable) {
      oldWidget.binding?.listenable.removeListener(refresh);
      widget.binding?.listenable.addListener(refresh);
    }
  }

  @override
  void dispose() {
    widget.binding?.listenable.removeListener(refresh);
    player.dispose();
    importController.dispose();
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  PomodoroSettingsValue get settings => widget.binding?.readSettings() ?? local;
  Future<void> save(PomodoroSettingsValue value) async {
    if (widget.binding == null) setState(() => local = value);
    await widget.binding?.saveSettings(value);
  }

  String backup(PomodoroSettingsValue s) => const JsonEncoder.withIndent('  ')
      .convert({
        'app': 'composite-pomodoro-timer',
        'schemaVersion': 1,
        'exportedAt': DateTime.now().toUtc().toIso8601String(),
        'settings': s.toJson(),
      });

  Future<void> export() async {
    final json =
        await (widget.binding?.exportBackup?.call() ??
            Future.value(backup(settings)));
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('JSON backup'),
        content: SizedBox(
          width: 520,
          child: SelectableText(
            json,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Copy JSON'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }

  Future<void> import() async {
    final json = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import JSON backup'),
        content: SizedBox(
          width: 520,
          child: TextField(
            controller: importController,
            minLines: 8,
            maxLines: 16,
            decoration: const InputDecoration(
              hintText: 'Paste a backup JSON file here',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, importController.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (json == null || json.trim().isEmpty || !mounted) return;
    try {
      final restored = PomodoroSettingsValue.fromJson(jsonDecode(json));
      if (widget.binding?.importBackup != null) {
        await widget.binding!.importBackup!(json);
      } else {
        await save(restored);
      }
      if (mounted) message('Backup imported.');
    } on Object catch (error) {
      if (mounted) message('Could not import backup: $error');
    }
  }

  Future<void> testBell() async {
    if (widget.binding?.testBell case final callback?) {
      await callback();
      return;
    }
    try {
      await player.play(AssetSource('audio/loud_bell.wav'));
    } on Object {
      if (mounted) message('Bell playback is unavailable on this device.');
    }
  }

  Future<void> permissions() async {
    if (widget.binding?.requestAlarmPermissions case final callback?) {
      await callback();
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Timer permissions'),
        content: const Text(
          'On Android, allow notifications and exact alarms so timers can keep time accurately and alert you on schedule. If access is disabled, open notification and alarm settings from the device settings app.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          heading(context, 'TIMER DURATIONS'),
          card(context, [
            number(
              context,
              'Focus duration',
              s.focusMinutes,
              1,
              180,
              'min',
              (v) => save(s.copyWith(focusMinutes: v)),
            ),
            number(
              context,
              'Short break',
              s.shortBreakMinutes,
              1,
              60,
              'min',
              (v) => save(s.copyWith(shortBreakMinutes: v)),
            ),
            number(
              context,
              'Long break',
              s.longBreakMinutes,
              1,
              90,
              'min',
              (v) => save(s.copyWith(longBreakMinutes: v)),
            ),
            number(
              context,
              'Pomodoros before long break',
              s.pomodorosBeforeLongBreak,
              1,
              12,
              'sessions',
              (v) => save(s.copyWith(pomodorosBeforeLongBreak: v)),
            ),
            number(
              context,
              'Screen-break duration',
              s.screenBreakMinutes,
              1,
              180,
              'min',
              (v) => save(s.copyWith(screenBreakMinutes: v)),
            ),
          ]),
          const SizedBox(height: 24),
          heading(context, 'DAILY TARGETS'),
          card(context, [
            number(
              context,
              'Work sessions',
              s.workDailyTarget,
              1,
              30,
              'per day',
              (v) => save(s.copyWith(workDailyTarget: v)),
            ),
            number(
              context,
              'Study sessions',
              s.studyDailyTarget,
              1,
              30,
              'per day',
              (v) => save(s.copyWith(studyDailyTarget: v)),
            ),
          ]),
          const SizedBox(height: 24),
          heading(context, 'APPEARANCE'),
          card(context, [
            DropdownButtonFormField<PomodoroThemeMode>(
              initialValue: s.themeMode,
              decoration: const InputDecoration(
                labelText: 'Theme',
                border: InputBorder.none,
              ),
              items: const [
                DropdownMenuItem(
                  value: PomodoroThemeMode.system,
                  child: Text('System'),
                ),
                DropdownMenuItem(
                  value: PomodoroThemeMode.light,
                  child: Text('Light'),
                ),
                DropdownMenuItem(
                  value: PomodoroThemeMode.dark,
                  child: Text('Dark'),
                ),
              ],
              onChanged: (v) {
                if (v != null) save(s.copyWith(themeMode: v));
              },
            ),
          ]),
          const SizedBox(height: 24),
          heading(context, 'ALERTS & BACKUP'),
          card(context, [
            action(
              context,
              Icons.notifications_active_outlined,
              'Timer permissions',
              'Notifications and exact alarms',
              permissions,
            ),
            const Divider(height: 1),
            action(
              context,
              Icons.volume_up_outlined,
              'Test loud bell',
              'Play the timer completion sound',
              testBell,
            ),
            const Divider(height: 1),
            action(
              context,
              Icons.file_upload_outlined,
              'Export JSON backup',
              'Copy your settings backup',
              export,
            ),
            const Divider(height: 1),
            action(
              context,
              Icons.file_download_outlined,
              'Import JSON backup',
              'Restore settings from JSON',
              import,
            ),
          ]),
        ],
      ),
    );
  }

  Widget heading(BuildContext c, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(c).textTheme.labelMedium?.copyWith(letterSpacing: 1.1),
    ),
  );
  Widget card(BuildContext c, List<Widget> children) {
    final p = AppTheme.paletteOf(c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Column(children: children),
    );
  }

  Widget number(
    BuildContext c,
    String title,
    int value,
    int min,
    int max,
    String unit,
    ValueChanged<int> changed,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(title)),
        IconButton(
          tooltip: 'Decrease $title',
          onPressed: value <= min ? null : () => changed(value - 1),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 28,
          child: Text(
            '$value',
            textAlign: TextAlign.center,
            style: AppTheme.numericLabelStyle(c),
          ),
        ),
        IconButton(
          tooltip: 'Increase $title',
          onPressed: value >= max ? null : () => changed(value + 1),
          icon: const Icon(Icons.add_circle_outline),
        ),
        SizedBox(
          width: 66,
          child: Text(unit, style: Theme.of(c).textTheme.labelSmall),
        ),
      ],
    ),
  );
  Widget action(
    BuildContext c,
    IconData icon,
    String title,
    String subtitle,
    VoidCallback tap,
  ) => Material(
    color: Colors.transparent,
    child: ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: tap,
    ),
  );
}
