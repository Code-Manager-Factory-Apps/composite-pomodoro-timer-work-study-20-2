import 'package:composite_pomodoro/screens/downloads_dialog.dart';
import 'package:composite_pomodoro/screens/timers_screen.dart';
import 'package:composite_pomodoro/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// Root widget for the Composite Pomodoro Timer application.
class CompositePomodoroApp extends StatelessWidget {
  const CompositePomodoroApp({
    super.key,
    this.timersBinding,
    this.historyBuilder,
    this.settingsBuilder,
    this.onResumeReconcile,
    this.themeMode = ThemeMode.system,
  });

  final TimersScreenBinding? timersBinding;
  final WidgetBuilder? historyBuilder;
  final WidgetBuilder? settingsBuilder;
  final VoidCallback? onResumeReconcile;
  final ThemeMode themeMode;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Composite Pomodoro',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      home: CompositeAppShell(
        timersBinding: timersBinding,
        historyBuilder: historyBuilder,
        settingsBuilder: settingsBuilder,
        onResumeReconcile: onResumeReconcile,
      ),
    );
  }
}

/// Responsive application shell with bottom [NavigationBar] on narrow screens,
/// [NavigationRail] on desktop/web, lifecycle resume reconciliation, and a
/// prominent Downloads / Install dialog trigger in the app bar.
class CompositeAppShell extends StatefulWidget {
  const CompositeAppShell({
    super.key,
    this.timersBinding,
    this.historyBuilder,
    this.settingsBuilder,
    this.onResumeReconcile,
  });

  final TimersScreenBinding? timersBinding;
  final WidgetBuilder? historyBuilder;
  final WidgetBuilder? settingsBuilder;
  final VoidCallback? onResumeReconcile;

  @override
  State<CompositeAppShell> createState() => _CompositeAppShellState();
}

class _CompositeAppShellState extends State<CompositeAppShell>
    with WidgetsBindingObserver {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.onResumeReconcile?.call();
    }
  }

  void _openDownloads() {
    showDownloadsDialog(context);
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final theme = Theme.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final isExtendedRail = constraints.maxWidth >= 960;

        final bodyStack = IndexedStack(
          index: _selectedIndex,
          children: [
            TimersScreen(binding: widget.timersBinding),
            widget.historyBuilder?.call(context) ??
                const _DefaultHistoryView(),
            widget.settingsBuilder?.call(context) ??
                _DefaultSettingsView(onOpenDownloads: _openDownloads),
          ],
        );

        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: palette.workAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 10),
                const Flexible(
                  child: Text(
                    'Composite Pomodoro',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: kIsWeb || isWide
                    ? FilledButton.tonalIcon(
                        key: const Key('appbar_downloads_button'),
                        onPressed: _openDownloads,
                        icon: const Icon(
                          Icons.download_for_offline_outlined,
                          size: 18,
                        ),
                        label: const Text('Downloads'),
                      )
                    : IconButton(
                        key: const Key('appbar_downloads_button'),
                        tooltip: 'Downloads & Install',
                        onPressed: _openDownloads,
                        icon: const Icon(Icons.download_for_offline_outlined),
                      ),
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Divider(height: 1, color: palette.border),
            ),
          ),
          body: isWide
              ? Row(
                  children: [
                    NavigationRail(
                      key: const Key('app_navigation_rail'),
                      backgroundColor: palette.surface,
                      selectedIndex: _selectedIndex,
                      extended: isExtendedRail,
                      labelType: isExtendedRail
                          ? NavigationRailLabelType.none
                          : NavigationRailLabelType.all,
                      indicatorColor: palette.surfaceMuted,
                      selectedIconTheme:
                          IconThemeData(color: palette.inkPrimary),
                      unselectedIconTheme:
                          IconThemeData(color: palette.inkSecondary),
                      selectedLabelTextStyle: theme.textTheme.labelLarge,
                      unselectedLabelTextStyle:
                          theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      onDestinationSelected: (index) {
                        setState(() => _selectedIndex = index);
                      },
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.timer_outlined),
                          selectedIcon: Icon(Icons.timer),
                          label: Text('Timers'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.bar_chart_outlined),
                          selectedIcon: Icon(Icons.bar_chart),
                          label: Text('History'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.tune_outlined),
                          selectedIcon: Icon(Icons.tune),
                          label: Text('Settings'),
                        ),
                      ],
                    ),
                    VerticalDivider(width: 1, color: palette.border),
                    Expanded(child: bodyStack),
                  ],
                )
              : bodyStack,
          bottomNavigationBar: isWide
              ? null
              : NavigationBar(
                  key: const Key('app_navigation_bar'),
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: (index) {
                    setState(() => _selectedIndex = index);
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.timer_outlined),
                      selectedIcon: Icon(Icons.timer),
                      label: 'Timers',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.bar_chart_outlined),
                      selectedIcon: Icon(Icons.bar_chart),
                      label: 'History',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.tune_outlined),
                      selectedIcon: Icon(Icons.tune),
                      label: 'Settings',
                    ),
                  ],
                ),
        );
      },
    );
  }
}

class _DefaultHistoryView extends StatelessWidget {
  const _DefaultHistoryView();

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final theme = Theme.of(context);

    return Center(
      key: const Key('history_screen_view'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('History & Daily Targets', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'Daily Work & Study Pomodoro progress and 20-20-20 eye-care breaks.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text("Today's Summary", style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    _SummaryRow(
                      label: 'Work Pomodoro',
                      value: '0 / 6',
                      accent: palette.workAccent,
                    ),
                    const SizedBox(height: 10),
                    _SummaryRow(
                      label: 'Study Pomodoro',
                      value: '0 / 6',
                      accent: palette.studyAccent,
                    ),
                    const SizedBox(height: 10),
                    _SummaryRow(
                      label: 'Screen-break 20-20-20',
                      value: '0 breaks',
                      accent: palette.screenBreakAccent,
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
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.accent,
  });

  final String label;
  final String value;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    );
  }
}

class _DefaultSettingsView extends StatelessWidget {
  const _DefaultSettingsView({required this.onOpenDownloads});

  final VoidCallback onOpenDownloads;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      key: const Key('settings_screen_view'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('Settings', style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              'Pomodoro rhythm, daily targets, and local device options.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 20),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pomodoro Defaults', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 12),
                    const _SettingPreviewRow(
                      label: 'Focus session',
                      value: '25 min',
                    ),
                    const SizedBox(height: 8),
                    const _SettingPreviewRow(
                      label: 'Short break',
                      value: '5 min',
                    ),
                    const SizedBox(height: 8),
                    const _SettingPreviewRow(
                      label: 'Long break (every 4)',
                      value: '15 min',
                    ),
                    const SizedBox(height: 8),
                    const _SettingPreviewRow(
                      label: 'Screen-break (20-20-20)',
                      value: '20 min',
                    ),
                    const SizedBox(height: 8),
                    const _SettingPreviewRow(
                      label: 'Work & Study daily target',
                      value: '6 / day each',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                leading: const Icon(Icons.download_for_offline_outlined),
                title: const Text('Downloads & Install'),
                subtitle: const Text(
                  'Get the Android APK or Desktop release builds',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onOpenDownloads,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingPreviewRow extends StatelessWidget {
  const _SettingPreviewRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyLarge,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          value,
          style: theme.textTheme.titleSmall?.copyWith(
            fontFeatures: AppTheme.tabularFigures,
          ),
        ),
      ],
    );
  }
}
