package com.ahmed.composite_pomodoro

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONObject

/**
 * SharedPreferences-backed persistence for active, paused, and ringing timers.
 * Operates independently of the Flutter engine so background services and
 * receivers can read/update timer state even when the app process was killed.
 */
object TimerStore {
    private const val PREFS_NAME = "composite_pomodoro_native_timers"
    private const val KEY_SLOTS_PREFIX = "slot_"

    const val STATUS_IDLE = "idle"
    const val STATUS_RUNNING = "running"
    const val STATUS_PAUSED = "paused"
    const val STATUS_RINGING = "ringing"

    val VALID_IDS = listOf("work", "study", "screenBreak")

    data class NativeTimerEntry(
        val id: String,
        val status: String,
        val title: String,
        val body: String,
        val completionTitle: String = "",
        val endAtEpochMs: Long,
        val remainingMs: Long,
        val isScreenBreak: Boolean,
        val completedAtEpochMs: Long,
        val updatedAtEpochMs: Long,
    ) {
        fun toMap(): Map<String, Any> = mapOf(
            "id" to id,
            "status" to status,
            "title" to title,
            "body" to body,
            "completionTitle" to completionTitle,
            "endAtEpochMs" to endAtEpochMs,
            "remainingMs" to remainingMs,
            "isScreenBreak" to isScreenBreak,
            "completedAtEpochMs" to completedAtEpochMs,
            "updatedAtEpochMs" to updatedAtEpochMs,
        )

        fun toJson(): JSONObject = JSONObject().apply {
            put("id", id)
            put("status", status)
            put("title", title)
            put("body", body)
            put("completionTitle", completionTitle)
            put("endAtEpochMs", endAtEpochMs)
            put("remainingMs", remainingMs)
            put("isScreenBreak", isScreenBreak)
            put("completedAtEpochMs", completedAtEpochMs)
            put("updatedAtEpochMs", updatedAtEpochMs)
        }

        companion object {
            fun fromJson(json: JSONObject): NativeTimerEntry? {
                val id = json.optString("id", "")
                if (id.isEmpty()) return null
                return NativeTimerEntry(
                    id = id,
                    status = json.optString("status", STATUS_IDLE),
                    title = json.optString("title", ""),
                    body = json.optString("body", ""),
                    completionTitle = json.optString("completionTitle", ""),
                    endAtEpochMs = json.optLong("endAtEpochMs", 0L),
                    remainingMs = json.optLong("remainingMs", 0L),
                    isScreenBreak = json.optBoolean("isScreenBreak", id == "screenBreak"),
                    completedAtEpochMs = json.optLong("completedAtEpochMs", 0L),
                    updatedAtEpochMs = json.optLong("updatedAtEpochMs", 0L),
                )
            }
        }
    }

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    fun saveTimer(context: Context, entry: NativeTimerEntry) {
        prefs(context).edit()
            .putString(KEY_SLOTS_PREFIX + entry.id, entry.toJson().toString())
            .apply()
    }

    fun getTimer(context: Context, id: String): NativeTimerEntry? {
        val raw = prefs(context).getString(KEY_SLOTS_PREFIX + id, null) ?: return null
        return try {
            NativeTimerEntry.fromJson(JSONObject(raw))
        } catch (_: Exception) {
            null
        }
    }

    fun removeTimer(context: Context, id: String) {
        prefs(context).edit()
            .remove(KEY_SLOTS_PREFIX + id)
            .apply()
    }

    fun getAllTimers(context: Context): List<NativeTimerEntry> {
        val all = prefs(context).all
        val result = mutableListOf<NativeTimerEntry>()
        for ((key, value) in all) {
            if (!key.startsWith(KEY_SLOTS_PREFIX) || value !is String) continue
            try {
                NativeTimerEntry.fromJson(JSONObject(value))?.let { result.add(it) }
            } catch (_: Exception) {
                // Ignore corrupted entry
            }
        }
        return result.sortedBy { VALID_IDS.indexOf(it.id).let { idx -> if (idx == -1) 99 else idx } }
    }

    fun getRunningTimers(context: Context): List<NativeTimerEntry> =
        getAllTimers(context).filter { it.status == STATUS_RUNNING }

    fun getActiveTimers(context: Context): List<NativeTimerEntry> =
        getAllTimers(context).filter { it.status == STATUS_RUNNING || it.status == STATUS_PAUSED }

    fun notificationIdFor(id: String): Int = when (id) {
        "work" -> 2101
        "study" -> 2102
        "screenBreak" -> 2103
        else -> 2100 + (id.hashCode() and 0x0FFF)
    }

    fun alarmNotificationIdFor(id: String): Int = when (id) {
        "work" -> 3101
        "study" -> 3102
        "screenBreak" -> 3103
        else -> 3100 + (id.hashCode() and 0x0FFF)
    }

    fun requestCodeFor(id: String, salt: Int): Int =
        (notificationIdFor(id) * 31) + salt
}
