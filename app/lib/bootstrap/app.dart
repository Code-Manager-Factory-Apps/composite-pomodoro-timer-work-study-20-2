import 'package:material_ui/material_ui.dart';

import 'contracts.dart';
import 'dependencies.dart';
import 'screens.dart';

class CompositePomodoroApp extends StatelessWidget {
  const CompositePomodoroApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Focus Timer',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xff496c5b),
        brightness: Brightness.light,
        surface: const Color(0xfffbfaf7),
      ),
      scaffoldBackgroundColor: const Color(0xfff5f4ef),
      cardTheme: const CardThemeData(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: Color(0xfffbfaf7),
      ),
    ),
    home: AppShell(dependencies: dependencies),
  );
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _destination = 0;
  late Future<TimerSettings> _settings;
  late Future<List<SessionRecord>> _sessions;

  @override
  void initState() {
    super.initState();
    _settings = widget.dependencies.storage.readSettings();
    _sessions = widget.dependencies.storage.readSessions();
    widget.dependencies.timer.reconcile();
  }

  void _refreshData() {
    setState(() {
      _settings = widget.dependencies.storage.readSettings();
      _sessions = widget.dependencies.storage.readSessions();
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final pages = [
      TimerHomeScreen(
        timer: widget.dependencies.timer,
        settings: _settings,
        onCompletedOrStopped: _refreshData,
      ),
      HistoryScreen(sessions: _sessions, settings: _settings),
      SettingsScreen(
        storage: widget.dependencies.storage,
        settings: _settings,
        onSaved: _refreshData,
      ),
    ];
    final body = IndexedStack(index: _destination, children: pages);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: wide
                ? Row(
                    children: [
                      NavigationRail(
                        selectedIndex: _destination,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (index) =>
                            setState(() => _destination = index),
                        destinations: _railDestinations,
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(child: body),
                    ],
                  )
                : body,
          ),
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : NavigationBar(
              selectedIndex: _destination,
              onDestinationSelected: (index) =>
                  setState(() => _destination = index),
              destinations: _destinations,
            ),
    );
  }
}

const _destinations = [
  NavigationDestination(
    icon: Icon(Icons.timer_outlined),
    selectedIcon: Icon(Icons.timer),
    label: 'Timer',
  ),
  NavigationDestination(
    icon: Icon(Icons.calendar_month_outlined),
    selectedIcon: Icon(Icons.calendar_month),
    label: 'History',
  ),
  NavigationDestination(icon: Icon(Icons.tune), label: 'Settings'),
];

const _railDestinations = [
  NavigationRailDestination(
    icon: Icon(Icons.timer_outlined),
    selectedIcon: Icon(Icons.timer),
    label: Text('Timer'),
  ),
  NavigationRailDestination(
    icon: Icon(Icons.calendar_month_outlined),
    selectedIcon: Icon(Icons.calendar_month),
    label: Text('History'),
  ),
  NavigationRailDestination(
    icon: Icon(Icons.tune),
    selectedIcon: Icon(Icons.tune),
    label: Text('Settings'),
  ),
];
