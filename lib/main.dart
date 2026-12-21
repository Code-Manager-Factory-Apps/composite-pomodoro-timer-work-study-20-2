import 'dart:async';

import 'package:composite_pomodoro/app.dart';
import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/services/pomodoro_app_coordinator.dart';
import 'package:material_ui/material_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final coordinator = PomodoroAppCoordinator();
  await coordinator.initialize();
  runApp(_LivePomodoroApp(coordinator: coordinator));
}

class _LivePomodoroApp extends StatelessWidget {
  const _LivePomodoroApp({required this.coordinator});

  final PomodoroAppCoordinator coordinator;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: coordinator,
      builder: (context, _) {
        return CompositePomodoroApp(
          timersBinding: coordinator.timersBinding,
          historyBuilder: (_) =>
              HistoryScreen(binding: coordinator.historyBinding),
          settingsBuilder: (_) =>
              SettingsScreen(binding: coordinator.settingsBinding),
          onResumeReconcile: () => unawaited(coordinator.onAppResumed()),
          themeMode: coordinator.themeMode,
        );
      },
    );
  }
}
