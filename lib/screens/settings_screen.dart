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
  final int focusMinutes, shortBreakMinutes, longBreakMinutes;
  final int pomodorosBeforeLongBreak, workDailyTarget, studyDailyTarget, screenBreakMinutes;
  final PomodoroThemeMode themeMode;

  PomodoroSettingsValue copyWith({int? focusMinutes, int? shortBreakMinutes, int? longBreakMinutes, int? pomodorosBeforeLongBreak, int? workDailyTarget, int? studyDailyTarget, int? screenBreakMinutes, PomodoroThemeMode? themeMode}) => PomodoroSettingsValue(
    focusMinutes: focusMinutes ?? this.focusMinutes, shortBreakMinutes: shortBreakMinutes ?? this.shortBreakMinutes,
    longBreakMinutes: longBreakMinutes ?? this.longBreakMinutes, pomodorosBeforeLongBreak: pomodorosBeforeLongBreak ?? this.pomodorosBeforeLongBreak,
    workDailyTarget: workDailyTarget ?? this.workDailyTarget, studyDailyTarget: studyDailyTarget ?? this.studyDailyTarget,
    screenBreakMinutes: screenBreakMinutes ?? this.screenBreakMinutes, themeMode: themeMode ?? this.themeMode,
  );

  Map<String, Object> toJson() => {
    'focusMinutes': focusMinutes, 'shortBreakMinutes': shortBreakMinutes, 'longBreakMinutes': longBreakMinutes,
    'pomodorosBeforeLongBreak': pomodorosBeforeLongBreak, 'workDailyTarget': workDailyTarget,
    'studyDailyTarget': studyDailyTarget, 'screenBreakMinutes': screenBreakMinutes,
    'themeMode': themeMode.name,
  };

  factory PomodoroSettingsValue.fromJson(Object? value) {
    if (value is! Map<String, dynamic> || value['schemaVersion'] != 1 || value['settings'] is! Map<String, dynamic>) {
      throw const FormatException('This is not a supported Pomodoro backup.');
    }
    final map = value['settings'] as Map<String, dynamic>;
    int number(String key, int fallback, int min, int max) {
      final n = map[key];
      if (n is! int || n < min || n > max) throw FormatException('Invalid setting: $key');
      return n;
    }
    final modeText = map['themeMode'];
    final mode = PomodoroThemeMode.values.where((e) => e.name == modeText).firstOrNull;
    if (mode == null) throw const FormatException('Invalid theme mode.');
    return PomodoroSettingsValue(
      focusMinutes: number('focusMinutes', 25, 1, 180), shortBreakMinutes: number('shortBreakMinutes', 5, 1, 60),
      longBreakMinutes: number('longBreakMinutes', 15, 1, 90), pomodorosBeforeLongBreak: number('pomodorosBeforeLongBreak', 4, 1, 12),
      workDailyTarget: number('workDailyTarget', 6, 1, 30), studyDailyTarget: number('studyDailyTarget', 6, 1, 30),
      screenBreakMinutes: number('screenBreakMinutes', 20, 1, 180), themeMode: mode,
    );
  }
}

/// Controller/repository boundary for settings and local JSON backup flows.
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
  final Future<void> Function(String json)? importBackup;
  final Future<void> Function()? testBell;
  final Future<void> Function()? requestAlarmPermissions;
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.binding, this.initialSettings = const PomodoroSettingsValue()});
  final SettingsScreenBinding? binding;
  final PomodoroSettingsValue initialSettings;
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late PomodoroSettingsValue _local;
  final AudioPlayer _player = AudioPlayer();
  @override
  void initState() { super.initState(); _local = widget.initialSettings; widget.binding?.listenable.addListener(_refresh); }
  @override
  void didUpdateWidget(covariant SettingsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.binding?.listenable != widget.binding?.listenable) {
      oldWidget.binding?.listenable.removeListener(_refresh); widget.binding?.listenable.addListener(_refresh);
    }
  }
  @override
  void dispose() { widget.binding?.listenable.removeListener(_refresh); _player.dispose(); super.dispose(); }
  void _refresh() { if (mounted) setState(() {}); }
  PomodoroSettingsValue get _value => widget.binding?.readSettings() ?? _local;

  Future<void> _save(PomodoroSettingsValue next) async {
    if (widget.binding == null) setState(() => _local = next);
    await widget.binding?.saveSettings(next);
  }

  String _backupJson(PomodoroSettingsValue settings) => const JsonEncoder.withIndent('  ').convert({
    'app': 'composite-pomodoro-timer', 'schemaVersion': 1, 'exportedAt': DateTime.now().toUtc().toIso8601String(),
    'settings': settings.toJson(),
  });

  Future<void> _export() async {
    final json = await (widget.binding?.exportBackup?.call() ?? Future.value(_backupJson(_value)));
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('JSON backup'),
      content: SizedBox(width: 520, child: SelectableText(json, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
      actions: [TextButton(onPressed: () async { await Clipboard.setData(ClipboardData(text: json)); if (context.mounted) Navigator.pop(context); }, child: const Text('Copy JSON')),
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
    ));
  }

  Future<void> _import() async {
    final controller = TextEditingController();
    final json = await showDialog<String>(context: context, builder: (context) => AlertDialog(
      title: const Text('Import JSON backup'),
      content: SizedBox(width: 520, child: TextField(controller: controller, minLines: 8, maxLines: 16,
        decoration: const InputDecoration(hintText: 'Paste a backup JSON file here', border: OutlineInputBorder()))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Import'))],
    ));
    controller.dispose();
    if (json == null || json.trim().isEmpty || !mounted) return;
    try {
      final decoded = jsonDecode(json);
      final settings = PomodoroSettingsValue.fromJson(decoded);
      if (widget.binding?.importBackup != null) {
        await widget.binding!.importBackup!(json);
      } else {
        await _save(settings);
      }
      if (mounted) _message('Backup imported.');
    } on Object catch (error) { if (mounted) _message('Could not import backup: $error'); }
  }

  Future<void> _testBell() async {
    if (widget.binding?.testBell case final callback?) { await callback(); return; }
    try { await _player.play(AssetSource('audio/loud_bell.wav')); }
    on Object { if (mounted) _message('Bell playback is unavailable on this device.'); }
  }

  Future<void> _permissions() async {
    if (widget.binding?.requestAlarmPermissions case final callback?) {
      await callback();
      return;
    }
    if (!mounted) return;
    await showDialog<void>(context: context, builder: (context) => AlertDialog(
      title: const Text('Timer permissions'),
      content: const Text('On Android, allow notifications and exact alarms so timers can keep time accurately and alert you on schedule. Open system notification and alarm settings from the device settings app if access is disabled.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Got it'))],
    ));
  }

  void _message(String value) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));

  @override
  Widget build(BuildContext context) {
    final value = _value;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
        _heading(context, 'TIMER DURATIONS'),
        _card(context, [
          _numberSetting(context, 'Focus duration', value.focusMinutes, 1, 180, 'min', (v) => _save(value.copyWith(focusMinutes: v))),
          _numberSetting(context, 'Short break', value.shortBreakMinutes, 1, 60, 'min', (v) => _save(value.copyWith(shortBreakMinutes: v))),
          _numberSetting(context, 'Long break', value.longBreakMinutes, 1, 90, 'min', (v) => _save(value.copyWith(longBreakMinutes: v))),
          _numberSetting(context, 'Pomodoros before long break', value.pomodorosBeforeLongBreak, 1, 12, 'sessions', (v) => _save(value.copyWith(pomodorosBeforeLongBreak: v))),
          _numberSetting(context, 'Screen-break duration', value.screenBreakMinutes, 1, 180, 'min', (v) => _save(value.copyWith(screenBreakMinutes: v))),
        ]),
        const SizedBox(height: 24), _heading(context, 'DAILY TARGETS'),
        _card(context, [
          _numberSetting(context, 'Work sessions', value.workDailyTarget, 1, 30, 'per day', (v) => _save(value.copyWith(workDailyTarget: v))),
          _numberSetting(context, 'Study sessions', value.studyDailyTarget, 1, 30, 'per day', (v) => _save(value.copyWith(studyDailyTarget: v))),
        ]),
        const SizedBox(height: 24), _heading(context, 'APPEARANCE'),
        _card(context, [
          Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: DropdownButtonFormField<PomodoroThemeMode>(
            value: value.themeMode, decoration: const InputDecoration(labelText: 'Theme', border: InputBorder.none),
            items: const [DropdownMenuItem(value: PomodoroThemeMode.system, child: Text('System')), DropdownMenuItem(value: PomodoroThemeMode.light, child: Text('Light')), DropdownMenuItem(value: PomodoroThemeMode.dark, child: Text('Dark'))],
            onChanged: (mode) { if (mode != null) _save(value.copyWith(themeMode: mode)); },
          )),
        ]),
        const SizedBox(height: 24), _heading(context, 'ALERTS & BACKUP'),
        _card(context, [
          _actionRow(context, icon: Icons.notifications_active_outlined, title: 'Timer permissions', subtitle: 'Notifications and exact alarms', onTap: _permissions),
          const Divider(height: 1),
          _actionRow(context, icon: Icons.volume_up_outlined, title: 'Test loud bell', subtitle: 'Play the timer completion sound', onTap: _testBell),
          const Divider(height: 1),
          _actionRow(context, icon: Icons.file_upload_outlined, title: 'Export JSON backup', subtitle: 'Copy your settings backup', onTap: _export),
          const Divider(height: 1),
          _actionRow(context, icon: Icons.file_download_outlined, title: 'Import JSON backup', subtitle: 'Restore settings from JSON', onTap: _import),
        ]),
      ]),
    );
  }

  Widget _heading(BuildContext context, String title) => Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(title, style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.1)));
  Widget _card(BuildContext context, List<Widget> children) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    decoration: BoxDecoration(color: AppTheme.paletteOf(context).surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppTheme.paletteOf(context).border)),
    child: Column(children: children),
  );
  Widget _numberSetting(BuildContext context, String title, int value, int min, int max, String unit, ValueChanged<int> onChanged) =>
    Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: Row(children: [
      Expanded(child: Text(title)),
      IconButton(tooltip: 'Decrease $title', onPressed: value <= min ? null : () => onChanged(value - 1), icon: const Icon(Icons.remove_circle_outline)),
      SizedBox(width: 28, child: Text('$value', textAlign: TextAlign.center, style: AppTheme.numericLabelStyle(context))),
      IconButton(tooltip: 'Increase $title', onPressed: value >= max ? null : () => onChanged(value + 1), icon: const Icon(Icons.add_circle_outline)),
      SizedBox(width: 66, child: Text(unit, style: Theme.of(context).textTheme.labelSmall)),
    ]));
  Widget _actionRow(BuildContext context, {required IconData icon, required String title, required String subtitle, required VoidCallback onTap}) =>
    ListTile(contentPadding: EdgeInsets.zero, leading: Icon(icon), title: Text(title), subtitle: Text(subtitle), trailing: const Icon(Icons.chevron_right), onTap: onTap);
}
