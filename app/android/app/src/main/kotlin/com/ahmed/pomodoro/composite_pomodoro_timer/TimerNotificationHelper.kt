package com.ahmed.pomodoro.composite_pomodoro_timer

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build

object TimerNotificationHelper {

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        val ongoingChannel = NotificationChannel(
            TimerConstants.ONGOING_CHANNEL_ID,
            "Active Timer",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "Shows the active timer countdown with Pause and Stop controls."
            setShowBadge(false)
            setSound(null, null)
            enableVibration(false)
        }

        val completionChannel = NotificationChannel(
            TimerConstants.COMPLETION_CHANNEL_ID,
            "Timer Completion Alarm",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "Loud alarm notification when a timer finishes."
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            // Audio and vibration are driven on USAGE_ALARM by CompletionAlarmService.
            setSound(null, null)
            enableVibration(false)
            setBypassDnd(true)
        }

        manager.createNotificationChannel(ongoingChannel)
        manager.createNotificationChannel(completionChannel)
    }

    fun showOngoingNotification(context: Context, snapshot: NativeTimerSnapshot) {
        if (snapshot.status != "running" && snapshot.status != "paused") {
            cancelOngoingNotification(context)
            return
        }
        ensureChannels(context)
        val manager = context.getSystemService(NotificationManager::class.java) ?: return

        val title = CompletionCopy.ongoingTitle(snapshot.category, snapshot.phase)
        val builder = newBuilder(context, TimerConstants.ONGOING_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(title)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentIntent(launchAppPendingIntent(context, 4100))

        if (snapshot.status == "running") {
            val targetWallClock = System.currentTimeMillis() + snapshot.remainingMs.coerceAtLeast(0L)
            builder
                .setContentText("Running")
                .setWhen(targetWallClock)
                .setShowWhen(true)
                .setUsesChronometer(true)
                .setChronometerCountDown(true)
            builder.addAction(
                buildAction(
                    context = context,
                    iconRes = android.R.drawable.ic_media_pause,
                    title = "Pause",
                    action = TimerConstants.ACTION_PAUSE,
                    requestCode = 4111,
                    snapshot = snapshot,
                ),
            )
        } else {
            val formatted = formatDuration(snapshot.remainingMs)
            builder
                .setContentText("Paused — $formatted remaining")
                .setShowWhen(false)
                .setUsesChronometer(false)
            builder.addAction(
                buildAction(
                    context = context,
                    iconRes = android.R.drawable.ic_media_play,
                    title = "Resume",
                    action = TimerConstants.ACTION_RESUME,
                    requestCode = 4112,
                    snapshot = snapshot,
                ),
            )
        }

        builder.addAction(
            buildAction(
                context = context,
                iconRes = android.R.drawable.ic_menu_close_clear_cancel,
                title = "Stop",
                action = TimerConstants.ACTION_STOP,
                requestCode = 4113,
                snapshot = snapshot,
            ),
        )

        manager.notify(TimerConstants.ONGOING_NOTIFICATION_ID, builder.build())
    }

    fun cancelOngoingNotification(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.cancel(TimerConstants.ONGOING_NOTIFICATION_ID)
    }

    fun buildCompletionNotification(
        context: Context,
        category: String,
        phase: String,
        timerId: String,
        generation: Long,
    ): Notification {
        ensureChannels(context)
        val copy = CompletionCopy.forCompletion(category, phase)
        val launchIntent = launchAppPendingIntent(context, 4200)
        val dismissIntent = actionPendingIntent(
            context = context,
            action = TimerConstants.ACTION_DISMISS,
            requestCode = 4201,
            timerId = timerId,
            generation = generation,
        )

        val builder = newBuilder(context, TimerConstants.COMPLETION_CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(copy.title)
            .setContentText(copy.body)
            .setStyle(Notification.BigTextStyle().bigText(copy.body))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(launchIntent)
            .setFullScreenIntent(launchIntent, true)
            .setDeleteIntent(dismissIntent)
            .addAction(
                Notification.Action.Builder(
                    Icon.createWithResource(context, android.R.drawable.ic_menu_close_clear_cancel),
                    "Dismiss",
                    dismissIntent,
                ).build(),
            )

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_MAX)
        }
        return builder.build()
    }

    fun cancelCompletionNotification(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        manager.cancel(TimerConstants.COMPLETION_NOTIFICATION_ID)
    }

    private fun newBuilder(context: Context, channelId: String): Notification.Builder {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
    }

    private fun buildAction(
        context: Context,
        iconRes: Int,
        title: String,
        action: String,
        requestCode: Int,
        snapshot: NativeTimerSnapshot,
    ): Notification.Action {
        val pi = actionPendingIntent(
            context = context,
            action = action,
            requestCode = requestCode,
            timerId = snapshot.timerId,
            generation = snapshot.generation,
        )
        return Notification.Action.Builder(
            Icon.createWithResource(context, iconRes),
            title,
            pi,
        ).build()
    }

    private fun actionPendingIntent(
        context: Context,
        action: String,
        requestCode: Int,
        timerId: String,
        generation: Long,
    ): PendingIntent {
        val intent = Intent(context, TimerAlarmReceiver::class.java).apply {
            this.action = action
            putExtra(TimerConstants.EXTRA_TIMER_ID, timerId)
            putExtra(TimerConstants.EXTRA_GENERATION, generation)
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun launchAppPendingIntent(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun formatDuration(millis: Long): String {
        val totalSeconds = ((millis + 999L) / 1000L).coerceAtLeast(0L)
        val minutes = totalSeconds / 60L
        val seconds = totalSeconds % 60L
        return "%02d:%02d".format(minutes, seconds)
    }
}
