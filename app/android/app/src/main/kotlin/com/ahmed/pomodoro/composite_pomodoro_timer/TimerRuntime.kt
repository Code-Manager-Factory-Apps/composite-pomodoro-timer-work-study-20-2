package com.ahmed.pomodoro.composite_pomodoro_timer

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import androidx.core.content.ContextCompat

object TimerRuntime {
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var snapshotListener: ((NativeTimerSnapshot) -> Unit)? = null

    fun setSnapshotListener(listener: ((NativeTimerSnapshot) -> Unit)?) {
        snapshotListener = listener
    }

    fun start(
        context: Context,
        timerId: String,
        category: String,
        phase: String,
        durationMs: Long,
    ): NativeTimerSnapshot {
        val appContext = context.applicationContext
        stopCompletionAlarm(appContext)
        val snapshot = TimerJournal.getInstance(appContext).start(
            timerId = timerId,
            category = category,
            phase = phase,
            durationMs = durationMs,
        )
        scheduleExactAlarm(appContext, snapshot)
        TimerNotificationHelper.showOngoingNotification(appContext, snapshot)
        notifyListener(snapshot)
        return snapshot
    }

    fun pause(context: Context): NativeTimerSnapshot {
        val appContext = context.applicationContext
        val snapshot = TimerJournal.getInstance(appContext).pause()
        cancelExactAlarm(appContext)
        if (snapshot.status == "finished") {
            TimerNotificationHelper.cancelOngoingNotification(appContext)
            startCompletionAlarm(appContext, snapshot)
        } else {
            TimerNotificationHelper.showOngoingNotification(appContext, snapshot)
        }
        notifyListener(snapshot)
        return snapshot
    }

    fun resume(context: Context): NativeTimerSnapshot {
        val appContext = context.applicationContext
        val snapshot = TimerJournal.getInstance(appContext).resume()
        if (snapshot.status == "running") {
            scheduleExactAlarm(appContext, snapshot)
            TimerNotificationHelper.showOngoingNotification(appContext, snapshot)
        } else if (snapshot.status == "finished") {
            TimerNotificationHelper.cancelOngoingNotification(appContext)
            startCompletionAlarm(appContext, snapshot)
        }
        notifyListener(snapshot)
        return snapshot
    }

    fun stop(context: Context): NativeTimerSnapshot {
        val appContext = context.applicationContext
        cancelExactAlarm(appContext)
        stopCompletionAlarm(appContext)
        val snapshot = TimerJournal.getInstance(appContext).stop()
        TimerNotificationHelper.cancelOngoingNotification(appContext)
        TimerNotificationHelper.cancelCompletionNotification(appContext)
        notifyListener(snapshot)
        return snapshot
    }

    fun dismissAlarm(context: Context): NativeTimerSnapshot {
        val appContext = context.applicationContext
        stopCompletionAlarm(appContext)
        TimerNotificationHelper.cancelCompletionNotification(appContext)
        val current = TimerJournal.getInstance(appContext).currentSnapshot()
        val result = if (current.status == "finished") {
            TimerJournal.getInstance(appContext).stop()
        } else {
            current
        }
        notifyListener(result)
        return result
    }

    fun handleAlarmExpiry(context: Context, timerId: String, generation: Long) {
        val appContext = context.applicationContext
        val pm = appContext.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val wakeLock = pm?.newWakeLock(
            PowerManager.PARTIAL_WAKE_LOCK,
            "CompositePomodoro:AlarmExpiry",
        )
        wakeLock?.acquire(10_000L)
        try {
            val finished = TimerJournal.getInstance(appContext).expireIfMatching(timerId, generation)
                ?: return
            TimerNotificationHelper.cancelOngoingNotification(appContext)
            startCompletionAlarm(appContext, finished)
            notifyListener(finished)
        } finally {
            if (wakeLock?.isHeld == true) {
                wakeLock.release()
            }
        }
    }

    fun reconcile(context: Context, useUtcFallback: Boolean = false): ReconcileResult {
        val appContext = context.applicationContext
        val result = TimerJournal.getInstance(appContext).reconcile(useUtcFallback = useUtcFallback)
        when (result.snapshot.status) {
            "running" -> {
                scheduleExactAlarm(appContext, result.snapshot)
                TimerNotificationHelper.showOngoingNotification(appContext, result.snapshot)
            }
            "paused" -> {
                cancelExactAlarm(appContext)
                TimerNotificationHelper.showOngoingNotification(appContext, result.snapshot)
            }
            "finished" -> {
                cancelExactAlarm(appContext)
                TimerNotificationHelper.cancelOngoingNotification(appContext)
            }
            else -> {
                cancelExactAlarm(appContext)
                TimerNotificationHelper.cancelOngoingNotification(appContext)
            }
        }
        return result
    }

    fun reconcileOnBootOrTimeChange(context: Context, isBoot: Boolean) {
        val appContext = context.applicationContext
        val result = reconcile(appContext, useUtcFallback = isBoot)
        if (result.snapshot.status == "finished" && result.receipts.isNotEmpty()) {
            startCompletionAlarm(appContext, result.snapshot)
        }
        notifyListener(result.snapshot)
    }

    fun acknowledgeReceipts(context: Context, receiptIds: List<String>) {
        TimerJournal.getInstance(context.applicationContext).acknowledgeReceipts(receiptIds)
    }

    fun checkPermissions(context: Context): PermissionStatus {
        val appContext = context.applicationContext
        val notificationsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                appContext,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            val nm = appContext.getSystemService(NotificationManager::class.java)
            nm?.areNotificationsEnabled() ?: true
        }

        val exactAlarmsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val am = appContext.getSystemService(AlarmManager::class.java)
            am?.canScheduleExactAlarms() ?: false
        } else {
            true
        }

        return PermissionStatus(
            notificationsGranted = notificationsGranted,
            exactAlarmsGranted = exactAlarmsGranted,
        )
    }

    private fun scheduleExactAlarm(context: Context, snapshot: NativeTimerSnapshot) {
        val elapsedDeadline = snapshot.elapsedDeadlineMs ?: return
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        val pi = alarmPendingIntent(context, snapshot.timerId, snapshot.generation)

        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }

        if (canExact) {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                elapsedDeadline,
                pi,
            )
        } else {
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.ELAPSED_REALTIME_WAKEUP,
                elapsedDeadline,
                pi,
            )
        }
    }

    private fun cancelExactAlarm(context: Context) {
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        val pi = alarmPendingIntent(context, "", 0L)
        alarmManager.cancel(pi)
    }

    private fun alarmPendingIntent(
        context: Context,
        timerId: String,
        generation: Long,
    ): PendingIntent {
        val intent = Intent(context, TimerAlarmReceiver::class.java).apply {
            action = TimerConstants.ACTION_EXPIRE
            putExtra(TimerConstants.EXTRA_TIMER_ID, timerId)
            putExtra(TimerConstants.EXTRA_GENERATION, generation)
        }
        return PendingIntent.getBroadcast(
            context,
            4301,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun startCompletionAlarm(context: Context, snapshot: NativeTimerSnapshot) {
        val intent = Intent(context, CompletionAlarmService::class.java).apply {
            putExtra(TimerConstants.EXTRA_CATEGORY, snapshot.category)
            putExtra(TimerConstants.EXTRA_PHASE, snapshot.phase)
            putExtra(TimerConstants.EXTRA_TIMER_ID, snapshot.timerId)
            putExtra(TimerConstants.EXTRA_GENERATION, snapshot.generation)
        }
        ContextCompat.startForegroundService(context, intent)
    }

    private fun stopCompletionAlarm(context: Context) {
        val intent = Intent(context, CompletionAlarmService::class.java)
        context.stopService(intent)
    }

    private fun notifyListener(snapshot: NativeTimerSnapshot) {
        val listener = snapshotListener ?: return
        mainHandler.post {
            listener.invoke(snapshot)
        }
    }
}
