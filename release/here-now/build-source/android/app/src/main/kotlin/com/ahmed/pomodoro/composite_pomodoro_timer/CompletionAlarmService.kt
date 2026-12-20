package com.ahmed.pomodoro.composite_pomodoro_timer

import android.app.Service
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager

class CompletionAlarmService : Service() {

    private val handler = Handler(Looper.getMainLooper())
    private var mediaPlayer: MediaPlayer? = null
    private var audioManager: AudioManager? = null
    private var audioFocusRequest: AudioFocusRequest? = null
    private var vibrator: Vibrator? = null
    private var ringCount = 0
    private var stopped = false

    private val stopRunnable = Runnable {
        stopAlarmAndService()
    }

    private val replayRunnable = Runnable {
        if (!stopped && ringCount < TimerConstants.MAX_ALARM_RINGS) {
            playBellOnce()
        } else {
            stopAlarmAndService()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == TimerConstants.ACTION_DISMISS ||
            intent?.action == TimerConstants.ACTION_STOP
        ) {
            stopAlarmAndService()
            return START_NOT_STICKY
        }

        val category = intent?.getStringExtra(TimerConstants.EXTRA_CATEGORY) ?: "work"
        val phase = intent?.getStringExtra(TimerConstants.EXTRA_PHASE) ?: "focus"
        val timerId = intent?.getStringExtra(TimerConstants.EXTRA_TIMER_ID) ?: ""
        val generation = intent?.getLongExtra(TimerConstants.EXTRA_GENERATION, 0L) ?: 0L

        val notification = TimerNotificationHelper.buildCompletionNotification(
            context = this,
            category = category,
            phase = phase,
            timerId = timerId,
            generation = generation,
        )
        startForeground(TimerConstants.COMPLETION_NOTIFICATION_ID, notification)

        stopped = false
        ringCount = 0
        handler.removeCallbacksAndMessages(null)
        handler.postDelayed(stopRunnable, TimerConstants.ALARM_RING_TIMEOUT_MS)

        requestAlarmAudioFocus()
        startVibration()
        playBellOnce()

        return START_NOT_STICKY
    }

    override fun onDestroy() {
        cleanupMediaAndVibration()
        super.onDestroy()
    }

    private fun playBellOnce() {
        if (stopped) return
        ringCount += 1
        try {
            mediaPlayer?.release()
            val player = MediaPlayer()
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            player.setAudioAttributes(attrs)
            val afd = resources.openRawResourceFd(R.raw.completion_bell)
            afd.use {
                player.setDataSource(it.fileDescriptor, it.startOffset, it.length)
            }
            player.setOnCompletionListener {
                if (!stopped && ringCount < TimerConstants.MAX_ALARM_RINGS) {
                    handler.postDelayed(replayRunnable, TimerConstants.ALARM_RING_GAP_MS)
                } else {
                    stopAlarmAndService()
                }
            }
            player.setOnErrorListener { _, _, _ ->
                if (!stopped && ringCount < TimerConstants.MAX_ALARM_RINGS) {
                    handler.postDelayed(replayRunnable, TimerConstants.ALARM_RING_GAP_MS)
                } else {
                    stopAlarmAndService()
                }
                true
            }
            player.prepare()
            player.start()
            mediaPlayer = player
        } catch (_: Exception) {
            if (!stopped && ringCount < TimerConstants.MAX_ALARM_RINGS) {
                handler.postDelayed(replayRunnable, TimerConstants.ALARM_RING_GAP_MS)
            } else {
                stopAlarmAndService()
            }
        }
    }

    private fun startVibration() {
        val vib = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val vm = getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        } ?: return

        vibrator = vib
        if (!vib.hasVibrator()) return

        val pattern = longArrayOf(0L, 500L, 400L, 500L, 400L)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val effect = VibrationEffect.createWaveform(pattern, 0)
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            @Suppress("DEPRECATION")
            vib.vibrate(effect, attrs)
        } else {
            @Suppress("DEPRECATION")
            vib.vibrate(pattern, 0)
        }
    }

    private fun requestAlarmAudioFocus() {
        val manager = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        audioManager = manager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val attrs = AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ALARM)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build()
            val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(attrs)
                .setAcceptsDelayedFocusGain(false)
                .build()
            audioFocusRequest = req
            manager.requestAudioFocus(req)
        } else {
            @Suppress("DEPRECATION")
            manager.requestAudioFocus(
                null,
                AudioManager.STREAM_ALARM,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
            )
        }
    }

    private fun stopAlarmAndService() {
        if (stopped) return
        stopped = true
        cleanupMediaAndVibration()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
            stopForeground(STOP_FOREGROUND_REMOVE)
        } else {
            @Suppress("DEPRECATION")
            stopForeground(true)
        }
        stopSelf()
    }

    private fun cleanupMediaAndVibration() {
        handler.removeCallbacksAndMessages(null)
        try {
            mediaPlayer?.stop()
        } catch (_: IllegalStateException) {
            // Ignore if already stopped.
        }
        mediaPlayer?.release()
        mediaPlayer = null

        vibrator?.cancel()
        vibrator = null

        val manager = audioManager
        if (manager != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                audioFocusRequest?.let { manager.abandonAudioFocusRequest(it) }
            } else {
                @Suppress("DEPRECATION")
                manager.abandonAudioFocus(null)
            }
        }
        audioFocusRequest = null
    }
}
