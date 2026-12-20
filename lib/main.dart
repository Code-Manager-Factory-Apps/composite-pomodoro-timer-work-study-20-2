import 'dart:async';

import 'package:composite_pomodoro/app.dart';
import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/services/app_coordinator.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final coordinator = AppCoordinator();
  await coordinator.initialize();
  runApp(LiveCompositePomodoroApp(coordinator: coordinator));
}

class LiveCompositePomodoroApp extends StatefulWidget {
  const LiveCompositePomodoroApp({super.key, required this.coordinator});

  final AppCoordinator coordinator;

  @override
  State<LiveCompositePomodoroApp> createState() =>
      _LiveCompositePomodoroAppState();
}

class _LiveCompositePomodoroAppState extends State<LiveCompositePomodoroApp> {
  @override
  void dispose() {
    widget.coordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.coordinator,
      builder: (context, _) {
        return CompositePomodoroApp(
          timersBinding: widget.coordinator.timersBinding,
          historyBuilder: (_) =>
              HistoryScreen(binding: widget.coordinator.historyBinding),
          settingsBuilder: (_) =>
              SettingsScreen(binding: widget.coordinator.settingsBinding),
          onResumeReconcile: () =>
              unawaited(widget.coordinator.onAppResumed()),
          themeMode: widget.coordinator.themeMode,
        );
      },
    );
  }
}
