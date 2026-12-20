package com.ahmed.pomodoro.composite_pomodoro_timer

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private var eventSink: EventChannel.EventSink? = null
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        TimerNotificationHelper.ensureChannels(this)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TimerConstants.METHOD_CHANNEL,
        ).setMethodCallHandler(::onMethodCall)

        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            TimerConstants.EVENT_CHANNEL,
        ).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                    TimerRuntime.setSnapshotListener { snapshot ->
                        eventSink?.success(snapshot.toMap())
                    }
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                    TimerRuntime.setSnapshotListener(null)
                }
            },
        )
    }

    override fun onDestroy() {
        TimerRuntime.setSnapshotListener(null)
        eventSink = null
        super.onDestroy()
    }

    private fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                val timerId = call.argument<String>("timerId") ?: ""
                val category = call.argument<String>("category") ?: "work"
                val phase = call.argument<String>("phase") ?: "focus"
                val durationMs = (call.argument<Number>("durationMs"))?.toLong() ?: 0L
                if (timerId.isEmpty() || durationMs <= 0L) {
                    result.error("invalid_args", "timerId and positive durationMs are required.", null)
                    return
                }
                val snapshot = TimerRuntime.start(this, timerId, category, phase, durationMs)
                result.success(snapshot.toMap())
            }
            "pause" -> result.success(TimerRuntime.pause(this).toMap())
            "resume" -> result.success(TimerRuntime.resume(this).toMap())
            "stop" -> result.success(TimerRuntime.stop(this).toMap())
            "dismissAlarm" -> result.success(TimerRuntime.dismissAlarm(this).toMap())
            "reconcile" -> result.success(TimerRuntime.reconcile(this).toMap())
            "acknowledgeReceipts" -> {
                val ids = call.argument<List<String>>("receiptIds") ?: emptyList()
                TimerRuntime.acknowledgeReceipts(this, ids)
                result.success(null)
            }
            "checkPermissions" -> result.success(TimerRuntime.checkPermissions(this).toMap())
            "requestPermissions" -> handleRequestPermissions(result)
            "openExactAlarmSettings" -> {
                openExactAlarmSettings()
                result.success(null)
            }
            "openNotificationSettings" -> {
                openNotificationSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun handleRequestPermissions(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            val granted = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.POST_NOTIFICATIONS,
            ) == PackageManager.PERMISSION_GRANTED
            if (!granted) {
                pendingPermissionResult?.error(
                    "superseded",
                    "A newer permission request superseded this call.",
                    null,
                )
                pendingPermissionResult = result
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                    REQUEST_POST_NOTIFICATIONS,
                )
                return
            }
        }
        result.success(TimerRuntime.checkPermissions(this).toMap())
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQUEST_POST_NOTIFICATIONS) {
            val pending = pendingPermissionResult
            pendingPermissionResult = null
            pending?.success(TimerRuntime.checkPermissions(this).toMap())
        }
    }

    private fun openExactAlarmSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM).apply {
                data = Uri.parse("package:$packageName")
            }
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            }
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    companion object {
        private const val REQUEST_POST_NOTIFICATIONS = 4401
    }
}
