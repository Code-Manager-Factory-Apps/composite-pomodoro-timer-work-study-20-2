import 'package:material_ui/material_ui.dart';

import 'contracts.dart';

class TimerHomeScreen extends StatelessWidget {
  const TimerHomeScreen({
    super.key,
    required this.timer,
    required this.settings,
    required this.onCompletedOrStopped,
  });

  final TimerPort timer;
  final Future<TimerSettings> settings;
  final VoidCallback onCompletedOrStopped;

  @override
  Widget build(BuildContext context) => FutureBuilder<TimerSettings>(
    future: settings,
    builder: (context, result) {
      final config = result.data ?? const TimerSettings();
      return ValueListenableBuilder<TimerSnapshot>(
        valueListenable: timer.snapshot,
        builder: (context, snapshot, _) => _Page(
          title: 'Make room to focus',
          subtitle: 'A calmer rhythm for the work in front of you.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _CountdownCard(snapshot: snapshot, timer: timer),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth > 680 ? 3 : 1;
                  return GridView.count(
                    crossAxisCount: columns,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: columns == 1 ? 2.2 : 1.15,
                    children: [
                      _StartCard(
                        title: 'Work',
                        detail: '${config.focusMinutes} min focus',
                        icon: Icons.work_outline,
                        color: const Color(0xffe6eee8),
                        onStart: () => timer.start(TimerCategory.work, config),
                      ),
                      _StartCard(
                        title: 'Study',
                        detail: '${config.focusMinutes} min focus',
                        icon: Icons.menu_book_outlined,
                        color: const Color(0xffece9f3),
                        onStart: () => timer.start(TimerCategory.study, config),
                      ),
                      _StartCard(
                        title: 'Screen break',
                        detail: '20 min, then rest your eyes',
                        icon: Icons.visibility_outlined,
                        color: const Color(0xfff2eadc),
                        onStart: () =>
                            timer.start(TimerCategory.screenBreak, config),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 20),
              _ProgressCard(settings: config),
            ],
          ),
        ),
      );
    },
  );
}

class _CountdownCard extends StatelessWidget {
  const _CountdownCard({required this.snapshot, required this.timer});

  final TimerSnapshot snapshot;
  final TimerPort timer;

  @override
  Widget build(BuildContext context) {
    final running = snapshot.status == TimerStatus.running;
    final paused = snapshot.status == TimerStatus.paused;
    final label = running || paused
        ? _categoryName(snapshot.category)
        : 'Ready when you are';
    final remaining = snapshot.remaining;
    final clock =
        '${remaining.inMinutes.remainder(60).toString().padLeft(2, '0')}'
        ':${remaining.inSeconds.remainder(60).toString().padLeft(2, '0')}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Text(label, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Text(
              running || paused ? clock : '25:00',
              style: Theme.of(context).textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w300,
                fontFeatures: const [],
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 12),
            if (running || paused)
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.tonalIcon(
                    onPressed: () => paused ? timer.resume() : timer.pause(),
                    icon: Icon(paused ? Icons.play_arrow : Icons.pause),
                    label: Text(paused ? 'Resume' : 'Pause'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await timer.stop();
                    },
                    icon: const Icon(Icons.stop),
                    label: const Text('Stop'),
                  ),
                ],
              )
            else
              const Text('Choose a focus area below to begin.'),
          ],
        ),
      ),
    );
  }
}

class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.title,
    required this.detail,
    required this.icon,
    required this.color,
    required this.onStart,
  });

  final String title;
  final String detail;
  final IconData icon;
  final Color color;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: color,
                child: Icon(icon, color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          Text(detail, style: Theme.of(context).textTheme.bodyMedium),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonal(
              onPressed: onStart,
              child: const Text('Start'),
            ),
          ),
        ],
      ),
    ),
  );
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({required this.settings});
  final TimerSettings settings;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text("Today's focus", style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Target(
                  label: 'Work',
                  completed: 0,
                  target: settings.workTarget,
                ),
              ),
              Expanded(
                child: _Target(
                  label: 'Study',
                  completed: 0,
                  target: settings.studyTarget,
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _Target extends StatelessWidget {
  const _Target({
    required this.label,
    required this.completed,
    required this.target,
  });
  final String label;
  final int completed;
  final int target;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('$label  $completed/$target'),
      const SizedBox(height: 8),
      LinearProgressIndicator(
        value: target == 0 ? 0 : (completed / target).clamp(0, 1),
      ),
    ],
  );
}

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({
    super.key,
    required this.sessions,
    required this.settings,
  });
  final Future<List<SessionRecord>> sessions;
  final Future<TimerSettings> settings;

  @override
  Widget build(BuildContext context) => FutureBuilder<List<SessionRecord>>(
    future: sessions,
    builder: (context, result) {
      final records = result.data ?? const <SessionRecord>[];
      return _Page(
        title: 'Your rhythm',
        subtitle: 'Completed sessions, gathered in one place.',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FutureBuilder<TimerSettings>(
              future: settings,
              builder: (context, settingsResult) => _ProgressCard(
                settings: settingsResult.data ?? const TimerSettings(),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: records.isEmpty
                    ? const Text('Your completed sessions will appear here.')
                    : Column(
                        children: records
                            .map(
                              (record) => ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: const Icon(Icons.check_circle_outline),
                                title: Text(_categoryName(record.category)),
                                subtitle: Text(_dayLabel(record.creditedDay)),
                              ),
                            )
                            .toList(),
                      ),
              ),
            ),
            const SizedBox(height: 16),
            const _WeekCard(),
          ],
        ),
      );
    },
  );
}

class _WeekCard extends StatelessWidget {
  const _WeekCard();

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Last 7 days', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const Text('Work     0 sessions   ·   Study     0 sessions'),
          const SizedBox(height: 6),
          const Text('Screen breaks     0'),
        ],
      ),
    ),
  );
}

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.storage,
    required this.settings,
    required this.onSaved,
  });

  final StorageAdapter storage;
  final Future<TimerSettings> settings;
  final VoidCallback onSaved;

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

  @override
  void dispose() {
    _focus.dispose();
    _short.dispose();
    _long.dispose();
    _work.dispose();
    _study.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<TimerSettings>(
    future: widget.settings,
    builder: (context, result) {
      if (result.hasData && !_loaded) {
        _loaded = true;
        _focus.text = '${result.data!.focusMinutes}';
        _short.text = '${result.data!.shortBreakMinutes}';
        _long.text = '${result.data!.longBreakMinutes}';
        _work.text = '${result.data!.workTarget}';
        _study.text = '${result.data!.studyTarget}';
      }
      return _Page(
        title: 'Settings',
        subtitle: 'Shape your focus rhythm to fit the day.',
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NumberField(
                  label: 'Focus length (minutes)',
                  controller: _focus,
                ),
                _NumberField(
                  label: 'Short break (minutes)',
                  controller: _short,
                ),
                _NumberField(label: 'Long break (minutes)', controller: _long),
                _NumberField(label: 'Work target per day', controller: _work),
                _NumberField(label: 'Study target per day', controller: _study),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _loaded ? _save : null,
                  child: const Text('Save settings'),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );

  Future<void> _save() async {
    final values = [
      _focus,
      _short,
      _long,
      _work,
      _study,
    ].map((controller) => int.tryParse(controller.text)).toList();
    if (values.any((value) => value == null || value < 1 || value > 240)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a whole number from 1 to 240.')),
      );
      return;
    }
    await widget.storage.writeSettings(
      TimerSettings(
        focusMinutes: values[0]!,
        shortBreakMinutes: values[1]!,
        longBreakMinutes: values[2]!,
        workTarget: values[3]!,
        studyTarget: values[4]!,
      ),
    );
    widget.onSaved();
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Settings saved.')));
    }
  }
}

class _NumberField extends StatelessWidget {
  const _NumberField({required this.label, required this.controller});
  final String label;
  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
    ),
  );
}

class _Page extends StatelessWidget {
  const _Page({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(subtitle, style: Theme.of(context).textTheme.bodyLarge),
        const SizedBox(height: 22),
        child,
      ],
    ),
  );
}

String _categoryName(TimerCategory category) => switch (category) {
  TimerCategory.work => 'Work',
  TimerCategory.study => 'Study',
  TimerCategory.screenBreak => 'Screen break',
};

String _dayLabel(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';
