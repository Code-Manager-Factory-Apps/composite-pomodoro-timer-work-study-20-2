package com.ahmed.composite_pomodoro

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles notification action buttons (Pause, Resume, Stop, Dismiss)
 * directly in the background and synchronizes state with TimerStore and Flutter.
 */
class TimerActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        val id = intent.getStringExtra(EXTRA_TIMER_ID) ?: return
        val now = System.currentTimeMillis()

        when (action) {
            ACTION_PAUSE -> handlePause(context, id, now)
            ACTION_RESUME -> handleResume(context, id, now)
            ACTION_STOP -> handleStop(context, id, now)
            ACTION_DISMISS -> handleDismiss(context, id, now)
        }
    }

    private fun handlePause(context: Context, id: String, now: Long) {
        val existing = TimerStore.getTimer(context, id) ?: return
        if (existing.status != TimerStore.STATUS_RUNNING) return

        val remainingMs = (existing.endAtEpochMs - now).coerceAtLeast(0L)
        TimerAlarmReceiver.cancelAlarm(context, id)

        val updated = existing.copy(
            status = TimerStore.STATUS_PAUSED,
            remainingMs = remainingMs,
            updatedAtEpochMs = now,
        )
        TimerStore.saveTimer(context, updated)
        TimerForegroundService.syncService(context)

        MainActivity.emitNativeEvent(
            mapOf(
                "id" to id,
                "action" to "pause",
                "remainingMs" to remainingMs,
                "endAtEpochMs" to 0L,
                "completedAtEpochMs" to 0L,
            ),
        )
    }

    private fun handleResume(context: Context, id: String, now: Long) {
        val existing = TimerStore.getTimer(context, id) ?: return
        if (existing.status != TimerStore.STATUS_PAUSED) return

        val remainingMs = existing.remainingMs.coerceAtLeast(1000L)
        val endAtEpochMs = now + remainingMs

        val updated = existing.copy(
            status = TimerStore.STATUS_RUNNING,
            endAtEpochMs = endAtEpochMs,
            remainingMs = 0L,
            updatedAtEpochMs = now,
        )
        TimerStore.saveTimer(context, updated)
        TimerAlarmReceiver.scheduleAlarm(context, updated)
        TimerForegroundService.syncService(context)

        MainActivity.emitNativeEvent(
            mapOf(
                "id" to id,
                "action" to "resume",
                "remainingMs" to remainingMs,
                "endAtEpochMs" to endAtEpochMs,
                "completedAtEpochMs" to 0L,
            ),
        )
    }

    private fun handleStop(context: Context, id: String, now: Long) {
        TimerAlarmReceiver.cancelAlarm(context, id)
        TimerAlarmSoundService.stopForTimer(context, id)
        TimerStore.removeTimer(context, id)

        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(TimerStore.notificationIdFor(id))
        manager.cancel(TimerStore.alarmNotificationIdFor(id))

        TimerForegroundService.syncService(context)

        MainActivity.emitNativeEvent(
            mapOf(
                "id" to id,
                "action" to "stop",
                "remainingMs" to 0L,
                "endAtEpochMs" to 0L,
                "completedAtEpochMs" to 0L,
            ),
        )
    }

    private fun handleDismiss(context: Context, id: String, now: Long) {
        TimerAlarmSoundService.stopForTimer(context, id)
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel(TimerStore.alarmNotificationIdFor(id))

        val existing = TimerStore.getTimer(context, id)
        if (existing != null && existing.status == TimerStore.STATUS_RINGING) {
            TimerStore.removeTimer(context, id)
        }

        MainActivity.emitNativeEvent(
            mapOf(
                "id" to id,
                "action" to "dismiss",
                "remainingMs" to 0L,
                "endAtEpochMs" to 0L,
                "completedAtEpochMs" to (existing?.completedAtEpochMs ?: now),
            ),
        )
    }

    companion object {
        const val ACTION_PAUSE = "com.ahmed.composite_pomodoro.ACTION_PAUSE"
        const val ACTION_RESUME = "com.ahmed.composite_pomodoro.ACTION_RESUME"
        const val ACTION_STOP = "com.ahmed.composite_pomodoro.ACTION_STOP"
        const val ACTION_DISMISS = "com.ahmed.composite_pomodoro.ACTION_DISMISS"
        const val EXTRA_TIMER_ID = "timer_id"
    }
}
