import 'package:composite_pomodoro_timer/bootstrap/app.dart';
import 'package:composite_pomodoro_timer/bootstrap/contracts.dart';
import 'package:composite_pomodoro_timer/bootstrap/dependencies.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('injects storage and timer and navigates to all destinations', (
    tester,
  ) async {
    final storage = InMemoryStorageAdapter(
      settings: const TimerSettings(workTarget: 8, studyTarget: 5),
    );
    final timer = IdleTimerPort();
    await tester.pumpWidget(
      CompositePomodoroApp(
        dependencies: AppDependencies(storage: storage, timer: timer),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Make room to focus'), findsOneWidget);
    expect(find.text('Work  0/8'), findsOneWidget);
    expect(find.text('Study  0/5'), findsOneWidget);

    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    expect(find.text('Your rhythm'), findsOneWidget);

    await tester.tap(find.text('Settings').last);
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsWidgets);
    expect(find.text('Focus length (minutes)'), findsOneWidget);

    await tester.tap(find.text('Timer').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Start').first);
    await tester.pumpAndSettle();
    expect(timer.snapshot.value.status, TimerStatus.running);
    expect(timer.snapshot.value.category, TimerCategory.work);
  });
}
