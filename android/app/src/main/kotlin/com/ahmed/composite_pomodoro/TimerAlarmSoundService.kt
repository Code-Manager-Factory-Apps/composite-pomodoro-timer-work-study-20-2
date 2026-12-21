package com.ahmed.composite_pomodoro

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat

/**
 * Plays the loud repeating alarm bell (R.raw.loud_bell) on AudioAttributes.USAGE_ALARM
 * with strong rhythmic vibration and a high-priority completion notification.
 * Acquires a time-bounded partial WakeLock and auto-stops after 45s or when dismissed.
 */
class TimerAlarmSoundService : Service() {

    private var mediaPlayer: MediaPlayer? = null
    private var wakeLock: PowerManager.WakeLock? = null
    private var activeAlarmId: String? = null
    private val handler = Handler(Looper.getMainLooper())
    private val autoStopRunnable = Runnable { stopAlarmAndSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        ensureChannel(this)

        when (intent?.action) {
            ACTION_STOP_ALARM -> {
                val targetId = intent.getStringExtra(EXTRA_TIMER_ID)
                if (targetId == null || targetId == activeAlarmId) {
                    stopAlarmAndSelf()
                }
                return START_NOT_STICKY
            }
            ACTION_TEST_BELL -> {
                startBellPlayback(
                    id = TEST_BELL_ID,
                    title = "Loud Bell Test",
                    isScreenBreak = false,
                    durationMs = TEST_BELL_DURATION_MS,
                )
                return START_NOT_STICKY
            }
            else -> {
                val id = intent?.getStringExtra(EXTRA_TIMER_ID) ?: "work"
                val title = intent?.getStringExtra(EXTRA_TITLE)
                    ?: TimerForegroundService.defaultTitleFor(id)
                val isScreenBreak = intent?.getBooleanExtra(
                    EXTRA_IS_SCREEN_BREAK,
                    id == "screenBreak",
                ) ?: (id == "screenBreak")

                startBellPlayback(
                    id = id,
                    title = title,
                    isScreenBreak = isScreenBreak,
                    durationMs = MAX_ALARM_DURATION_MS,
                )
                return START_NOT_STICKY
            }
        }
    }

    private fun startBellPlayback(
        id: String,
        title: String,
        isScreenBreak: Boolean,
        durationMs: Long,
    ) {
        stopPlaybackOnly()
        activeAlarmId = id
        isServiceRunning = true

        acquireWakeLock(durationMs + 5_000L)
        val notification = buildCompletionNotification(id, title, isScreenBreak)
        startForeground(TimerStore.alarmNotificationIdFor(id), notification)

        startMediaPlayer()
        startVibration()

        handler.removeCallbacks(autoStopRunnable)
        handler.postDelayed(autoStopRunnable, durationMs)
    }

    private fun acquireWakeLock(timeoutMs: Long) {
        try {
            val powerManager = getSystemService(PowerManager::class.java)
            val lock = powerManager.newWakeLock(
                PowerManager.PARTIAL_WAKE_LOCK,
                "composite_pomodoro:AlarmWakeLock",
            ).apply {
                setReferenceCounted(false)
                acquire(timeoutMs)
            }
            wakeLock = lock
        } catch (_: Exception) {
            // Best-effort wake lock
        }
    }

    private fun startMediaPlayer() {
        try {
            val uri = Uri.parse("android.resource://$packageName/${R.raw.loud_bell}")
            val attributes = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()

            val player = MediaPlayer().apply {
                setAudioAttributes(attributes)
                setDataSource(this@TimerAlarmSoundService, uri)
                isLooping = true
                prepare()
                start()
            }
            mediaPlayer = player
        } catch (_: Exception) {
            // Ignore audio playback failure on headless/emulated devices
        }
    }

    private fun startVibration() {
        try {
            val vibrator = currentVibrator() ?: return
            if (!vibrator.hasVibrator()) return
            val pattern = longArrayOf(0L, 600L, 300L, 600L, 300L, 800L, 500L)
            val effect = VibrationEffect.createWaveform(pattern, 0)
            vibrator.vibrate(effect)
        } catch (_: Exception) {
            // Ignore vibration failure
        }
    }

    @Suppress("DEPRECATION")
    private fun currentVibrator(): Vibrator? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            getSystemService(Vibrator::class.java)
        }
    }

    private fun buildCompletionNotification(
        id: String,
        title: String,
        isScreenBreak: Boolean,
    ): Notification {
        val launchIntent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val contentPendingIntent = PendingIntent.getActivity(
            this,
            TimerStore.requestCodeFor(id, 20),
            launchIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val dismissIntent = Intent(this, TimerActionReceiver::class.java).apply {
            action = TimerActionReceiver.ACTION_DISMISS
            putExtra(TimerActionReceiver.EXTRA_TIMER_ID, id)
        }
        val dismissPendingIntent = PendingIntent.getBroadcast(
            this,
            TimerStore.requestCodeFor(id, 21),
            dismissIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notificationTitle = if (isScreenBreak) {
            "20-20-20 Eye Break!"
        } else if (title.trim().lowercase().endsWith("complete")) {
            title
        } else {
            "$title Complete"
        }

        val notificationText = if (isScreenBreak) {
            "Look 20 feet (~6 metres) away for 20 seconds to rest your eyes."
        } else {
            "Time is up! Tap Dismiss to stop the alarm."
        }

        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setContentTitle(notificationTitle)
            .setContentText(notificationText)
            .setStyle(NotificationCompat.BigTextStyle().bigText(notificationText))
            .setContentIntent(contentPendingIntent)
            .setDeleteIntent(dismissPendingIntent)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(id != TEST_BELL_ID)
            .setAutoCancel(id == TEST_BELL_ID)
            .addAction(
                android.R.drawable.ic_menu_close_clear_cancel,
                "Dismiss",
                dismissPendingIntent,
            )
            .build()
    }

    private fun stopPlaybackOnly() {
        handler.removeCallbacks(autoStopRunnable)
        try {
            mediaPlayer?.let { player ->
                if (player.isPlaying) {
                    player.stop()
                }
                player.release()
            }
        } catch (_: Exception) {
            // Ignore cleanup error
        }
        mediaPlayer = null

        try {
            currentVibrator()?.cancel()
        } catch (_: Exception) {
            // Ignore cleanup error
        }

        try {
            wakeLock?.let { lock ->
                if (lock.isHeld) {
                    lock.release()
                }
            }
        } catch (_: Exception) {
            // Ignore cleanup error
        }
        wakeLock = null
    }

    private fun stopAlarmAndSelf() {
        stopPlaybackOnly()
        if (activeAlarmId == TEST_BELL_ID) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            // Keep the completion notification visible until the user taps Dismiss.
            stopForeground(STOP_FOREGROUND_DETACH)
        }
        activeAlarmId = null
        isServiceRunning = false
        stopSelf()
    }

    override fun onDestroy() {
        isServiceRunning = false
        stopPlaybackOnly()
        super.onDestroy()
    }

    companion object {
        @Volatile
        private var isServiceRunning = false
        const val CHANNEL_ID = "timer_alarm_channel"
        private const val ACTION_START_ALARM = "com.ahmed.composite_pomodoro.ACTION_START_ALARM"
        private const val ACTION_STOP_ALARM = "com.ahmed.composite_pomodoro.ACTION_STOP_ALARM"
        private const val ACTION_TEST_BELL = "com.ahmed.composite_pomodoro.ACTION_TEST_BELL"
        private const val EXTRA_TIMER_ID = "timer_id"
        private const val EXTRA_TITLE = "timer_title"
        private const val EXTRA_IS_SCREEN_BREAK = "is_screen_break"
        private const val TEST_BELL_ID = "testBell"
        private const val MAX_ALARM_DURATION_MS = 45_000L
        private const val TEST_BELL_DURATION_MS = 4_000L

        fun ensureChannel(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager = context.getSystemService(NotificationManager::class.java)
                if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                    val channel = NotificationChannel(
                        CHANNEL_ID,
                        "Timer Alarms",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "High-priority alerts when a Pomodoro or 20-20-20 timer finishes."
                        setSound(null, null)
                        enableVibration(false)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    }
                    manager.createNotificationChannel(channel)
                }
            }
        }

        fun startAlarm(context: Context, id: String, title: String, isScreenBreak: Boolean) {
            val intent = Intent(context, TimerAlarmSoundService::class.java).apply {
                action = ACTION_START_ALARM
                putExtra(EXTRA_TIMER_ID, id)
                putExtra(EXTRA_TITLE, title)
                putExtra(EXTRA_IS_SCREEN_BREAK, isScreenBreak)
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun testBell(context: Context) {
            val intent = Intent(context, TimerAlarmSoundService::class.java).apply {
                action = ACTION_TEST_BELL
            }
            ContextCompat.startForegroundService(context, intent)
        }

        fun stopForTimer(context: Context, id: String?) {
            if (!isServiceRunning) return
            val intent = Intent(context, TimerAlarmSoundService::class.java).apply {
                action = ACTION_STOP_ALARM
                if (id != null) {
                    putExtra(EXTRA_TIMER_ID, id)
                }
            }
            try {
                context.startService(intent)
            } catch (_: IllegalStateException) {
                context.stopService(Intent(context, TimerAlarmSoundService::class.java))
            }
        }
    }
}
