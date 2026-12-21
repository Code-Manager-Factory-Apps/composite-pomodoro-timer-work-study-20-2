package com.ahmed.composite_pomodoro

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Main FlutterActivity hosting the 'com.ahmed.composite_pomodoro/timer' MethodChannel
 * to bridge Dart timer commands and native Android foreground/alarm services.
 */
class MainActivity : FlutterActivity() {

    private var methodChannel: MethodChannel? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL_NAME,
        )
        channel.setMethodCallHandler { call, result ->
            handleMethodCall(call, result)
        }
        methodChannel = channel
        activeChannel = channel
    }

    override fun onDestroy() {
        if (activeChannel === methodChannel) {
            activeChannel = null
        }
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
        pendingPermissionResult = null
        super.onDestroy()
    }

    private fun handleMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "startTimer" -> handleStartTimer(call, result)
            "pauseTimer" -> handlePauseTimer(call, result)
            "stopTimer" -> handleStopTimer(call, result)
            "dismissAlarm" -> handleDismissAlarm(call, result)
            "testBell" -> {
                TimerAlarmSoundService.testBell(this)
                result.success(true)
            }
            "syncNativeState" -> handleSyncNativeState(result)
            "getPermissionStatus" -> result.success(buildPermissionStatus())
            "requestPermissions" -> handleRequestPermissions(result)
            else -> result.notImplemented()
        }
    }

    private fun handleStartTimer(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.takeIf { it.isNotBlank() }
        val endAtEpochMs = call.argument<Number>("endAtEpochMs")?.toLong()
        if (id == null || endAtEpochMs == null) {
            result.error("INVALID_ARGS", "startTimer requires id and endAtEpochMs", null)
            return
        }

        val title = call.argument<String>("title") ?: TimerForegroundService.defaultTitleFor(id)
        val body = call.argument<String>("body") ?: ""
        val completionTitle = call.argument<String>("completionTitle") ?: ""
        val isScreenBreak = call.argument<Boolean>("isScreenBreak") ?: (id == "screenBreak")
        val now = System.currentTimeMillis()

        TimerAlarmSoundService.stopForTimer(this, id)
        getSystemService(NotificationManager::class.java)
            .cancel(TimerStore.alarmNotificationIdFor(id))

        val entry = TimerStore.NativeTimerEntry(
            id = id,
            status = TimerStore.STATUS_RUNNING,
            title = title,
            body = body,
            completionTitle = completionTitle,
            endAtEpochMs = endAtEpochMs,
            remainingMs = 0L,
            isScreenBreak = isScreenBreak,
            completedAtEpochMs = 0L,
            updatedAtEpochMs = now,
        )
        TimerStore.saveTimer(this, entry)
        TimerAlarmReceiver.scheduleAlarm(this, entry)
        TimerForegroundService.syncService(this)
        result.success(true)
    }

    private fun handlePauseTimer(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.takeIf { it.isNotBlank() }
        if (id == null) {
            result.error("INVALID_ARGS", "pauseTimer requires id", null)
            return
        }

        val now = System.currentTimeMillis()
        val existing = TimerStore.getTimer(this, id)
        val remainingMs = call.argument<Number>("remainingMs")?.toLong()
            ?: existing?.let { (it.endAtEpochMs - now).coerceAtLeast(0L) }
            ?: 0L

        TimerAlarmReceiver.cancelAlarm(this, id)

        val updated = (existing ?: TimerStore.NativeTimerEntry(
            id = id,
            status = TimerStore.STATUS_PAUSED,
            title = TimerForegroundService.defaultTitleFor(id),
            body = "",
            endAtEpochMs = 0L,
            remainingMs = remainingMs,
            isScreenBreak = id == "screenBreak",
            completedAtEpochMs = 0L,
            updatedAtEpochMs = now,
        )).copy(
            status = TimerStore.STATUS_PAUSED,
            remainingMs = remainingMs,
            updatedAtEpochMs = now,
        )

        TimerStore.saveTimer(this, updated)
        TimerForegroundService.syncService(this)
        result.success(true)
    }

    private fun handleStopTimer(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.takeIf { it.isNotBlank() }
        if (id == null) {
            result.error("INVALID_ARGS", "stopTimer requires id", null)
            return
        }

        TimerAlarmReceiver.cancelAlarm(this, id)
        TimerAlarmSoundService.stopForTimer(this, id)
        TimerStore.removeTimer(this, id)

        val manager = getSystemService(NotificationManager::class.java)
        manager.cancel(TimerStore.notificationIdFor(id))
        manager.cancel(TimerStore.alarmNotificationIdFor(id))

        TimerForegroundService.syncService(this)
        result.success(true)
    }

    private fun handleDismissAlarm(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("id")?.takeIf { it.isNotBlank() }
        TimerAlarmSoundService.stopForTimer(this, id)

        val manager = getSystemService(NotificationManager::class.java)
        if (id != null) {
            manager.cancel(TimerStore.alarmNotificationIdFor(id))
            val existing = TimerStore.getTimer(this, id)
            if (existing != null && existing.status == TimerStore.STATUS_RINGING) {
                TimerStore.removeTimer(this, id)
            }
        } else {
            for (slotId in TimerStore.VALID_IDS) {
                manager.cancel(TimerStore.alarmNotificationIdFor(slotId))
                val existing = TimerStore.getTimer(this, slotId)
                if (existing != null && existing.status == TimerStore.STATUS_RINGING) {
                    TimerStore.removeTimer(this, slotId)
                }
            }
        }
        result.success(true)
    }

    private fun handleSyncNativeState(result: MethodChannel.Result) {
        val now = System.currentTimeMillis()
        val entries = TimerStore.getAllTimers(this).map { entry ->
            if (entry.status == TimerStore.STATUS_RUNNING && entry.endAtEpochMs <= now) {
                val completed = entry.copy(
                    status = TimerStore.STATUS_RINGING,
                    remainingMs = 0L,
                    completedAtEpochMs = entry.endAtEpochMs,
                    updatedAtEpochMs = now,
                )
                TimerStore.saveTimer(this, completed)
                completed
            } else {
                entry
            }
        }

        TimerForegroundService.syncService(this)

        val timersMap = entries.associate { it.id to it.toMap() }
        result.success(
            mapOf(
                "timers" to timersMap,
                "nowEpochMs" to now,
            ),
        )
    }

    private fun buildPermissionStatus(): Map<String, Any> {
        val notificationsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
        } else {
            true
        }

        val exactAlarmsGranted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            getSystemService(AlarmManager::class.java).canScheduleExactAlarms()
        } else {
            true
        }

        return mapOf(
            "notifications" to notificationsGranted,
            "exactAlarms" to exactAlarmsGranted,
        )
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        val status = buildPermissionStatus()
        val needsNotifications = status["notifications"] == false
        val needsExactAlarms = status["exactAlarms"] == false

        if (needsExactAlarms && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                val intent = Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                    data = Uri.parse("package:$packageName")
                }
                startActivity(intent)
            } catch (_: Exception) {
                // Ignore on devices without exact-alarm settings screen
            }
        }

        if (needsNotifications && Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            pendingPermissionResult?.success(buildPermissionStatus())
            pendingPermissionResult = result
            ActivityCompat.requestPermissions(
                this,
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQUEST_CODE_NOTIFICATIONS,
            )
            return
        }

        result.success(buildPermissionStatus())
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_CODE_NOTIFICATIONS) {
            pendingPermissionResult?.success(buildPermissionStatus())
            pendingPermissionResult = null
        }
    }

    companion object {
        const val CHANNEL_NAME = "com.ahmed.composite_pomodoro/timer"
        private const val REQUEST_CODE_NOTIFICATIONS = 4101

        private val mainHandler = Handler(Looper.getMainLooper())

        @Volatile
        private var activeChannel: MethodChannel? = null

        fun emitNativeEvent(payload: Map<String, Any>) {
            mainHandler.post {
                activeChannel?.invokeMethod("onNativeTimerEvent", payload)
            }
        }
    }
}
