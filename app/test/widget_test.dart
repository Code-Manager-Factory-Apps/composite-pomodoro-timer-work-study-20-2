import 'package:composite_pomodoro/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('CompositePomodoroApp launches cleanly', (tester) async {
    await tester.pumpWidget(const CompositePomodoroApp());
    await tester.pumpAndSettle();

    expect(find.text('Composite Pomodoro'), findsOneWidget);
    expect(find.text('Work Pomodoro'), findsWidgets);
  });
}
