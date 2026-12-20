package com.ahmed.composite_pomodoro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import java.util.Locale

/**
 * Foreground service that maintains persistent ongoing countdown notifications
 * with native OS chronometer countdown and Pause/Resume + Stop actions.
 */
class TimerForegroundService : Service() {

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannel(this)
        refreshNotifications()
        return START_STICKY
    }

    private fun refreshNotifications() {
        val manager = getSystemService(NotificationManager::class.java)
        val activeTimers = TimerStore.getActiveTimers(this)

        // Cancel notifications for any slots that are no longer active (running/paused).
        val activeIds = activeTimers.map { it.id }.toSet()
        for (id in TimerStore.VALID_IDS) {
            if (!activeIds.contains(id)) {
                manager.cancel(TimerStore.notificationIdFor(id))
            }
        }

        if (activeTimers.isEmpty()) {
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf()
            return
        }

        // Prefer a running timer as the primary foreground notification.
        val primary = activeTimers.firstOrNull { it.status == TimerStore.STATUS_RUNNING }
            ?: activeTimers.first()

        startForeground(
            TimerStore.notificationIdFor(primary.id),
            buildNotification(primary),
        )

        for (entry in activeTimers) {
            if (entry.id != primary.id) {
                manager.notify(
                    TimerStore.notificationIdFor(entry.id),
                    buildNotification(entry),
                )
            }
        }
    }

    private fun buildNotification(entry: TimerStore.NativeTimerEntry): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            TimerStore.requestCodeFor(entry.id, 1),
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val isRunning = entry.status == TimerStore.STATUS_RUNNING
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(entry.title.ifEmpty { defaultTitleFor(entry.id) })
            .setContentIntent(contentPendingIntent)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)

        if (isRunning) {
            builder
                .setContentText(entry.body.ifEmpty { "Timer running" })
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
                .setWhen(entry.endAtEpochMs)
                .setShowWhen(true)
                .addAction(
                    android.R.drawable.ic_media_pause,
                    "Pause",
                    actionPendingIntent(entry.id, TimerActionReceiver.ACTION_PAUSE, 2),
                )
        } else {
            val remainingText = formatDuration(entry.remainingMs)
            builder
                .setContentText("Paused · $remainingText remaining")
                .setUsesChronometer(false)
                .setShowWhen(false)
                .addAction(
                    android.R.drawable.ic_media_play,
                    "Resume",
                    actionPendingIntent(entry.id, TimerActionReceiver.ACTION_RESUME, 3),
                )
        }

        builder.addAction(
            android.R.drawable.ic_menu_close_clear_cancel,
            "Stop",
            actionPendingIntent(entry.id, TimerActionReceiver.ACTION_STOP, 4),
        )

        return builder.build()
    }

    private fun actionPendingIntent(id: String, action: String, salt: Int): PendingIntent {
        val intent = Intent(this, TimerActionReceiver::class.java).apply {
            this.action = action
            putExtra(TimerActionReceiver.EXTRA_TIMER_ID, id)
        }
        return PendingIntent.getBroadcast(
            this,
            TimerStore.requestCodeFor(id, salt),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    companion object {
        const val CHANNEL_ID = "timer_ongoing_channel"

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager = context.getSystemService(NotificationManager::class.java)
                if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        "Active Timers",
                        NotificationManager.IMPORTANCE_LOW,
                    ).apply {
                        description = "Shows running and paused Pomodoro and 20-20-20 countdowns."
                        setShowBadge(false)
                    }
                    manager.createNotificationChannel(channel)
                }
            }
        }

        fun syncService(context: Context) {
            val active = TimerStore.getActiveTimers(context)
            val manager = context.getSystemService(NotificationManager::class.java)
            if (active.isEmpty()) {
                for (id in TimerStore.VALID_IDS) {
                    manager.cancel(TimerStore.notificationIdFor(id))
                }
                context.stopService(Intent(context, TimerForegroundService::class.java))
                return
            }

            val intent = Intent(context, TimerForegroundService::class.java)
            ContextCompat.startForegroundService(context, intent)
        }

        fun defaultTitleFor(id: String): String = when (id) {
            "work" -> "Work Pomodoro"
            "study" -> "Study Pomodoro"
            "screenBreak" -> "20-20-20 Screen Break"
            else -> "Timer"
        }

        fun formatDuration(ms: Long): String {
            val totalSeconds = (ms.coerceAtLeast(0L) + 999L) / 1000L
            val minutes = totalSeconds / 60L
            val seconds = totalSeconds % 60L
            return String.format(Locale.US, "%02d:%02d", minutes, seconds)
        }
    }
}
