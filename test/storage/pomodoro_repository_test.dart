import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:composite_pomodoro/models/session_record.dart';
import 'package:composite_pomodoro/models/timer_kind.dart';
import 'package:composite_pomodoro/models/timer_state.dart';
import 'package:composite_pomodoro/storage/pomodoro_repository.dart';
import 'package:composite_pomodoro/storage/tier1_local_storage.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('PomodoroRepository', () {
    late PomodoroRepository repository;

    setUp(() => repository = PomodoroRepository(Tier1LocalStorage()));

    test('provides configured defaults and no screen-break goal', () async {
      final settings = await repository.getSettings();
      expect(settings.focusDuration, const Duration(minutes: 25));
      expect(settings.shortBreakDuration, const Duration(minutes: 5));
      expect(settings.longBreakDuration, const Duration(minutes: 15));
      expect(settings.pomodorosPerLongBreak, 4);
      expect(settings.dailyTargetFor(TimerKind.work), 6);
      expect(settings.dailyTargetFor(TimerKind.study), 6);
      expect(settings.dailyTargetFor(TimerKind.screenBreak), isNull);
      expect(TimerKind.screenBreak.defaultDailyTarget, isNull);
    });

    test(
      'logs a session idempotently and aggregates daily and weekly totals',
      () async {
        final now = DateTime(2026, 12, 20, 12);
        final today = DateTime(now.year, now.month, now.day);
        final session = SessionRecord(
          id: 'work-1',
          kind: TimerKind.work,
          completedAtEpochMs: now.millisecondsSinceEpoch,
          durationSeconds: 1500,
        );
        expect(await repository.recordCompletedSession(session), isTrue);
        expect(await repository.recordCompletedSession(session), isFalse);
        await repository.recordCompletedSession(
          SessionRecord(
            id: 'study-1',
            kind: TimerKind.study,
            completedAtEpochMs: now.millisecondsSinceEpoch,
            durationSeconds: 1500,
          ),
        );
        await repository.recordCompletedSession(
          SessionRecord(
            id: 'old-1',
            kind: TimerKind.work,
            completedAtEpochMs: DateTime(
              2026,
              12,
              14,
              23,
            ).millisecondsSinceEpoch,
            durationSeconds: 1500,
          ),
        );

        expect(await repository.dailyCounts(today), {
          TimerKind.work: 1,
          TimerKind.study: 1,
          TimerKind.screenBreak: 0,
        });
        final week = await repository.weeklyAggregation(today);
        expect(week, hasLength(7));
        expect(week[DateTime(2026, 12, 14)]![TimerKind.work], 1);
        expect(week[today]![TimerKind.work], 1);
        expect(week[today]![TimerKind.study], 1);
      },
    );

    test(
      'persists wall-clock timer deadlines and round-trips JSON backups',
      () async {
        const slot = TimerSlotState(
          kind: TimerKind.study,
          phase: PomodoroPhase.focus,
          status: TimerStatus.running,
          endAtEpochMs: 1800000000123,
          remainingMsWhenPaused: 0,
          activeSessionId: 'study-active',
          cycleCount: 2,
        );
        await repository.saveTimerSlot(slot);
        expect((await repository.getTimerSlots()).single, slot);
        await repository.recordCompletedSession(
          const SessionRecord(
            id: 's1',
            kind: TimerKind.study,
            completedAtEpochMs: 1800000000000,
            durationSeconds: 1500,
          ),
        );
        final backup = await repository.exportJson();

        await repository.saveTimerSlot(
          const TimerSlotState(kind: TimerKind.work),
        );
        await repository.importJson(backup);
        expect((await repository.getTimerSlots()).single, slot);
        expect((await repository.getSessions()).single.id, 's1');
        expect(await repository.exportJson(), backup);
      },
    );

    test(
      'rejects malformed or invalid backup without changing local data',
      () async {
        await repository.recordCompletedSession(
          const SessionRecord(
            id: 'keep',
            kind: TimerKind.work,
            completedAtEpochMs: 1800000000000,
            durationSeconds: 1500,
          ),
        );
        final before = await repository.exportJson();
        expect(() => repository.importJson('{bad json'), throwsFormatException);
        final malformed = jsonDecode(before) as Map<String, dynamic>;
        malformed['timerSlots'] = [
          {'kind': 'not-a-kind'},
        ];
        expect(
          () => repository.importJson(jsonEncode(malformed)),
          throwsFormatException,
        );
        expect(await repository.exportJson(), before);
      },
    );
  });
}
