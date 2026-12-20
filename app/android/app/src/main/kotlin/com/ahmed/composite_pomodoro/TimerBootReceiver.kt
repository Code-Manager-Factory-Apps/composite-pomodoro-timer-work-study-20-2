package com.ahmed.composite_pomodoro

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Reschedules active timers and restores ongoing notifications after device reboot.
 * Any timer whose deadline passed while powered off triggers its completion alarm.
 */
class TimerBootReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_LOCKED_BOOT_COMPLETED
        ) {
            return
        }

        val now = System.currentTimeMillis()
        val entries = TimerStore.getAllTimers(context)
        if (entries.isEmpty()) return

        for (entry in entries) {
            if (entry.status != TimerStore.STATUS_RUNNING) continue
            if (entry.endAtEpochMs > now) {
                TimerAlarmReceiver.scheduleAlarm(context, entry)
            } else {
                val completed = entry.copy(
                    status = TimerStore.STATUS_RINGING,
                    remainingMs = 0L,
                    completedAtEpochMs = entry.endAtEpochMs,
                    updatedAtEpochMs = now,
                )
                TimerStore.saveTimer(context, completed)
                TimerAlarmSoundService.startAlarm(
                    context,
                    completed.id,
                    completed.title,
                    completed.isScreenBreak,
                )
            }
        }

        TimerForegroundService.syncService(context)
    }
}
