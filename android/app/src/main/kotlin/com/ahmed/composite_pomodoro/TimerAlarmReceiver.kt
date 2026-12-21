package com.ahmed.composite_pomodoro

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Receives exact alarm broadcasts when a timer reaches its deadline,
 * even if the screen is off, the device is in Doze, or the app was closed.
 */
class TimerAlarmReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        val id = intent?.getStringExtra(EXTRA_TIMER_ID) ?: return
        val now = System.currentTimeMillis()
        val stored = TimerStore.getTimer(context, id)

        val title = intent.getStringExtra(EXTRA_TITLE)
            ?: stored?.title
            ?: TimerForegroundService.defaultTitleFor(id)
        val completionTitle = intent.getStringExtra(EXTRA_COMPLETION_TITLE)
            ?.takeIf { it.isNotBlank() }
            ?: stored?.completionTitle?.takeIf { it.isNotBlank() }
            ?: TimerForegroundService.defaultTitleFor(id)
        val body = intent.getStringExtra(EXTRA_BODY)
            ?: stored?.body
            ?: ""
        val isScreenBreak = intent.getBooleanExtra(
            EXTRA_IS_SCREEN_BREAK,
            stored?.isScreenBreak ?: (id == "screenBreak"),
        )

        val completedEntry = TimerStore.NativeTimerEntry(
            id = id,
            status = TimerStore.STATUS_RINGING,
            title = title,
            body = body,
            completionTitle = completionTitle,
            endAtEpochMs = stored?.endAtEpochMs ?: now,
            remainingMs = 0L,
            isScreenBreak = isScreenBreak,
            completedAtEpochMs = now,
            updatedAtEpochMs = now,
        )
        TimerStore.saveTimer(context, completedEntry)
        TimerForegroundService.syncService(context)
        TimerAlarmSoundService.startAlarm(context, id, completionTitle, isScreenBreak)

        MainActivity.emitNativeEvent(
            mapOf(
                "id" to id,
                "action" to "complete",
                "remainingMs" to 0L,
                "endAtEpochMs" to completedEntry.endAtEpochMs,
                "completedAtEpochMs" to now,
            ),
        )
    }

    companion object {
        private const val EXTRA_TIMER_ID = "timer_id"
        private const val EXTRA_TITLE = "timer_title"
        private const val EXTRA_BODY = "timer_body"
        private const val EXTRA_COMPLETION_TITLE = "timer_completion_title"
        private const val EXTRA_IS_SCREEN_BREAK = "is_screen_break"

        fun scheduleAlarm(context: Context, entry: TimerStore.NativeTimerEntry) {
            val alarmManager = context.getSystemService(AlarmManager::class.java)
            val alarmPendingIntent = buildAlarmPendingIntent(context, entry)

            val showIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val showPendingIntent = PendingIntent.getActivity(
                context,
                TimerStore.requestCodeFor(entry.id, 11),
                showIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                alarmManager.canScheduleExactAlarms()
            } else {
                true
            }

            if (canExact) {
                try {
                    val info = AlarmManager.AlarmClockInfo(entry.endAtEpochMs, showPendingIntent)
                    alarmManager.setAlarmClock(info, alarmPendingIntent)
                    return
                } catch (_: SecurityException) {
                    // Fall through to setExactAndAllowWhileIdle / setAndAllowWhileIdle
                }
            }

            try {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    entry.endAtEpochMs,
                    alarmPendingIntent,
                )
            } catch (_: SecurityException) {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    entry.endAtEpochMs,
                    alarmPendingIntent,
                )
            }
        }

        fun cancelAlarm(context: Context, id: String) {
            val alarmManager = context.getSystemService(AlarmManager::class.java)
            val intent = Intent(context, TimerAlarmReceiver::class.java)
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                TimerStore.requestCodeFor(id, 10),
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
            )
            if (pendingIntent != null) {
                alarmManager.cancel(pendingIntent)
                pendingIntent.cancel()
            }
        }

        private fun buildAlarmPendingIntent(
            context: Context,
            entry: TimerStore.NativeTimerEntry,
        ): PendingIntent {
            val intent = Intent(context, TimerAlarmReceiver::class.java).apply {
                putExtra(EXTRA_TIMER_ID, entry.id)
                putExtra(EXTRA_TITLE, entry.title)
                putExtra(EXTRA_BODY, entry.body)
                putExtra(EXTRA_COMPLETION_TITLE, entry.completionTitle)
                putExtra(EXTRA_IS_SCREEN_BREAK, entry.isScreenBreak)
            }
            return PendingIntent.getBroadcast(
                context,
                TimerStore.requestCodeFor(entry.id, 10),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
