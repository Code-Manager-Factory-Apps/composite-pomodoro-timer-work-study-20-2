package com.ahmed.pomodoro.composite_pomodoro_timer

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

object TimerConstants {
    const val METHOD_CHANNEL = "com.ahmed.pomodoro/timer"
    const val EVENT_CHANNEL = "com.ahmed.pomodoro/timer_events"

    const val ACTION_EXPIRE = "com.ahmed.pomodoro.composite_pomodoro_timer.ACTION_EXPIRE"
    const val ACTION_PAUSE = "com.ahmed.pomodoro.composite_pomodoro_timer.ACTION_PAUSE"
    const val ACTION_RESUME = "com.ahmed.pomodoro.composite_pomodoro_timer.ACTION_RESUME"
    const val ACTION_STOP = "com.ahmed.pomodoro.composite_pomodoro_timer.ACTION_STOP"
    const val ACTION_DISMISS = "com.ahmed.pomodoro.composite_pomodoro_timer.ACTION_DISMISS"

    const val EXTRA_TIMER_ID = "extra_timer_id"
    const val EXTRA_GENERATION = "extra_generation"
    const val EXTRA_CATEGORY = "extra_category"
    const val EXTRA_PHASE = "extra_phase"

    const val ONGOING_CHANNEL_ID = "pomodoro_ongoing_timer"
    const val COMPLETION_CHANNEL_ID = "pomodoro_completion_alarm"
    const val ONGOING_NOTIFICATION_ID = 4101
    const val COMPLETION_NOTIFICATION_ID = 4102

    const val ALARM_RING_TIMEOUT_MS = 60_000L
    const val ALARM_RING_GAP_MS = 650L
    const val MAX_ALARM_RINGS = 16
}

data class NativeTimerSnapshot(
    val timerId: String,
    val generation: Long,
    val category: String,
    val phase: String,
    val status: String,
    val remainingMs: Long,
    val deadlineUtcMs: Long?,
    val elapsedDeadlineMs: Long?,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "timerId" to timerId,
        "generation" to generation,
        "category" to category,
        "phase" to phase,
        "status" to status,
        "remainingMs" to remainingMs,
        "deadlineUtcMs" to deadlineUtcMs,
    )

    companion object {
        fun idle(): NativeTimerSnapshot = NativeTimerSnapshot(
            timerId = "",
            generation = 0L,
            category = "work",
            phase = "focus",
            status = "idle",
            remainingMs = 0L,
            deadlineUtcMs = null,
            elapsedDeadlineMs = null,
        )
    }
}

data class CompletionReceipt(
    val receiptId: String,
    val timerId: String,
    val generation: Long,
    val category: String,
    val phase: String,
    val completedAtUtcMs: Long,
    val creditedDay: String,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "receiptId" to receiptId,
        "timerId" to timerId,
        "generation" to generation,
        "category" to category,
        "phase" to phase,
        "completedAtUtcMs" to completedAtUtcMs,
        "creditedDay" to creditedDay,
    )
}

data class ReconcileResult(
    val snapshot: NativeTimerSnapshot,
    val receipts: List<CompletionReceipt>,
) {
    fun toMap(): Map<String, Any?> = mapOf(
        "snapshot" to snapshot.toMap(),
        "receipts" to receipts.map { it.toMap() },
    )
}

data class PermissionStatus(
    val notificationsGranted: Boolean,
    val exactAlarmsGranted: Boolean,
) {
    val isClockGradeReady: Boolean
        get() = notificationsGranted && exactAlarmsGranted

    fun toMap(): Map<String, Any?> = mapOf(
        "notificationsGranted" to notificationsGranted,
        "exactAlarmsGranted" to exactAlarmsGranted,
        "isClockGradeReady" to isClockGradeReady,
    )
}

data class CompletionCopy(
    val title: String,
    val body: String,
) {
    companion object {
        const val EYE_BREAK_BODY = "Look 20 feet (about 6 metres) away for 20 seconds."

        fun forCompletion(category: String, phase: String): CompletionCopy {
            if (category == "screenBreak" || phase == "screenTime") {
                return CompletionCopy(
                    title = "Screen-break complete",
                    body = EYE_BREAK_BODY,
                )
            }
            return when (phase) {
                "shortBreak", "longBreak" -> CompletionCopy(
                    title = "Break complete",
                    body = "Ready for your next focus session.",
                )
                else -> {
                    val label = if (category == "study") "Study" else "Work"
                    CompletionCopy(
                        title = "$label session complete",
                        body = "Focus session finished. Time for a break.",
                    )
                }
            }
        }

        fun ongoingTitle(category: String, phase: String): String {
            if (category == "screenBreak" || phase == "screenTime") {
                return "Screen-break (20-20-20)"
            }
            val categoryLabel = if (category == "study") "Study" else "Work"
            val phaseLabel = when (phase) {
                "shortBreak" -> "Short break"
                "longBreak" -> "Long break"
                else -> "Focus"
            }
            return "$categoryLabel — $phaseLabel"
        }
    }
}

object LocalDayFormatter {
    fun formatLocalDay(utcMillis: Long, timeZone: TimeZone = TimeZone.getDefault()): String {
        val formatter = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        formatter.timeZone = timeZone
        return formatter.format(Date(utcMillis))
    }

    fun countsForDailyTotal(phase: String): Boolean =
        phase == "focus" || phase == "screenTime"
}
