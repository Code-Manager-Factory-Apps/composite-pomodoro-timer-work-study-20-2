import 'package:composite_pomodoro/app.dart';
import 'package:composite_pomodoro/screens/history_screen.dart';
import 'package:composite_pomodoro/screens/settings_screen.dart';
import 'package:composite_pomodoro/services/app_coordinator.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PomodoroEntryPoint());
}

/// Production entry widget. Its coordinator always connects the real timer
/// controller to persisted storage before exposing the app's screens.
class PomodoroEntryPoint extends StatefulWidget {
  const PomodoroEntryPoint({super.key, this.coordinator});
  final AppCoordinator? coordinator;

  @override
  State<PomodoroEntryPoint> createState() => _PomodoroEntryPointState();
}

class _PomodoroEntryPointState extends State<PomodoroEntryPoint> {
  late final AppCoordinator _coordinator =
      widget.coordinator ?? AppCoordinator();
  late final Future<void> _ready = _coordinator.initialize();
  bool get _ownsCoordinator => widget.coordinator == null;

  @override
  void dispose() {
    if (_ownsCoordinator) _coordinator.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _ready,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return MaterialApp(
          home: Scaffold(
            body: Center(
              child: Text('Could not restore timers: ${snapshot.error}'),
            ),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return const MaterialApp(
          home: Scaffold(body: Center(child: CircularProgressIndicator())),
        );
      }
      return AnimatedBuilder(
        animation: _coordinator,
        builder: (context, _) => KeyedSubtree(
          key: const Key('live_timer_entry'),
          child: CompositePomodoroApp(
            timersBinding: _coordinator.timersBinding,
            historyBuilder: (_) => HistoryScreen(
              key: const Key('live_history_screen'),
              binding: _coordinator.historyBinding,
            ),
            settingsBuilder: (_) => SettingsScreen(
              key: const Key('live_settings_screen'),
              binding: _coordinator.settingsBinding,
            ),
            onResumeReconcile: _coordinator.onResume,
            themeMode: _coordinator.themeMode,
          ),
        ),
      );
    },
  );
}
