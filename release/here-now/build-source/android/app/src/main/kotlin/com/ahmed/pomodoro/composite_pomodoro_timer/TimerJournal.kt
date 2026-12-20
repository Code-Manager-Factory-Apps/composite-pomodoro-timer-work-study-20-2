package com.ahmed.pomodoro.composite_pomodoro_timer

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import android.os.SystemClock
import java.util.TimeZone

class TimerJournal private constructor(context: Context) :
    SQLiteOpenHelper(context.applicationContext, DATABASE_NAME, null, DATABASE_VERSION) {

    private val lock = Any()

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL(
            """
            CREATE TABLE active_timer (
                id INTEGER PRIMARY KEY CHECK (id = 1),
                timer_id TEXT NOT NULL,
                generation INTEGER NOT NULL,
                category TEXT NOT NULL,
                phase TEXT NOT NULL,
                status TEXT NOT NULL,
                remaining_ms INTEGER NOT NULL,
                deadline_utc_ms INTEGER,
                elapsed_deadline_ms INTEGER,
                updated_at_utc_ms INTEGER NOT NULL
            )
            """.trimIndent(),
        )
        db.execSQL(
            """
            CREATE TABLE completion_receipts (
                receipt_id TEXT PRIMARY KEY,
                timer_id TEXT NOT NULL,
                generation INTEGER NOT NULL,
                category TEXT NOT NULL,
                phase TEXT NOT NULL,
                completed_at_utc_ms INTEGER NOT NULL,
                credited_day TEXT NOT NULL,
                acknowledged INTEGER NOT NULL DEFAULT 0
            )
            """.trimIndent(),
        )
        val initial = ContentValues().apply {
            put("id", 1)
            put("timer_id", "")
            put("generation", 0L)
            put("category", "work")
            put("phase", "focus")
            put("status", "idle")
            put("remaining_ms", 0L)
            putNull("deadline_utc_ms")
            putNull("elapsed_deadline_ms")
            put("updated_at_utc_ms", 0L)
        }
        db.insert("active_timer", null, initial)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        // Initial schema version 1.
    }

    fun start(
        timerId: String,
        category: String,
        phase: String,
        durationMs: Long,
        nowUtcMs: Long = System.currentTimeMillis(),
        nowElapsedMs: Long = SystemClock.elapsedRealtime(),
    ): NativeTimerSnapshot = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val current = readActiveLocked(db)
            val nextGen = current.generation + 1L
            val safeDuration = durationMs.coerceAtLeast(0L)
            val deadlineUtc = nowUtcMs + safeDuration
            val elapsedDeadline = nowElapsedMs + safeDuration
            val snapshot = NativeTimerSnapshot(
                timerId = timerId,
                generation = nextGen,
                category = category,
                phase = phase,
                status = "running",
                remainingMs = safeDuration,
                deadlineUtcMs = deadlineUtc,
                elapsedDeadlineMs = elapsedDeadline,
            )
            writeActiveLocked(db, snapshot, nowUtcMs)
            db.setTransactionSuccessful()
            snapshot
        } finally {
            db.endTransaction()
        }
    }

    fun pause(
        nowUtcMs: Long = System.currentTimeMillis(),
        nowElapsedMs: Long = SystemClock.elapsedRealtime(),
    ): NativeTimerSnapshot = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val current = readActiveLocked(db)
            if (current.status != "running") {
                db.setTransactionSuccessful()
                return current
            }
            val remaining = computeRemainingMs(current, nowUtcMs, nowElapsedMs)
            if (remaining <= 0L) {
                val finished = finishAndRecordLocked(db, current, nowUtcMs)
                db.setTransactionSuccessful()
                return finished
            }
            val paused = NativeTimerSnapshot(
                timerId = current.timerId,
                generation = current.generation + 1L,
                category = current.category,
                phase = current.phase,
                status = "paused",
                remainingMs = remaining,
                deadlineUtcMs = null,
                elapsedDeadlineMs = null,
            )
            writeActiveLocked(db, paused, nowUtcMs)
            db.setTransactionSuccessful()
            paused
        } finally {
            db.endTransaction()
        }
    }

    fun resume(
        nowUtcMs: Long = System.currentTimeMillis(),
        nowElapsedMs: Long = SystemClock.elapsedRealtime(),
    ): NativeTimerSnapshot = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val current = readActiveLocked(db)
            if (current.status != "paused") {
                db.setTransactionSuccessful()
                return current
            }
            val safeRemaining = current.remainingMs.coerceAtLeast(0L)
            if (safeRemaining <= 0L) {
                val finished = finishAndRecordLocked(db, current, nowUtcMs)
                db.setTransactionSuccessful()
                return finished
            }
            val resumed = NativeTimerSnapshot(
                timerId = current.timerId,
                generation = current.generation + 1L,
                category = current.category,
                phase = current.phase,
                status = "running",
                remainingMs = safeRemaining,
                deadlineUtcMs = nowUtcMs + safeRemaining,
                elapsedDeadlineMs = nowElapsedMs + safeRemaining,
            )
            writeActiveLocked(db, resumed, nowUtcMs)
            db.setTransactionSuccessful()
            resumed
        } finally {
            db.endTransaction()
        }
    }

    fun stop(
        nowUtcMs: Long = System.currentTimeMillis(),
    ): NativeTimerSnapshot = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val current = readActiveLocked(db)
            val stopped = NativeTimerSnapshot(
                timerId = current.timerId,
                generation = current.generation + 1L,
                category = current.category,
                phase = current.phase,
                status = "idle",
                remainingMs = 0L,
                deadlineUtcMs = null,
                elapsedDeadlineMs = null,
            )
            writeActiveLocked(db, stopped, nowUtcMs)
            db.setTransactionSuccessful()
            stopped
        } finally {
            db.endTransaction()
        }
    }

    fun expireIfMatching(
        timerId: String,
        generation: Long,
        nowUtcMs: Long = System.currentTimeMillis(),
    ): NativeTimerSnapshot? = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            val current = readActiveLocked(db)
            if (current.status != "running" ||
                current.timerId != timerId ||
                current.generation != generation
            ) {
                db.setTransactionSuccessful()
                return null
            }
            val finished = finishAndRecordLocked(db, current, nowUtcMs)
            db.setTransactionSuccessful()
            finished
        } finally {
            db.endTransaction()
        }
    }

    fun reconcile(
        nowUtcMs: Long = System.currentTimeMillis(),
        nowElapsedMs: Long = SystemClock.elapsedRealtime(),
        useUtcFallback: Boolean = false,
    ): ReconcileResult = synchronized(lock) {
        val db = writableDatabase
        db.beginTransaction()
        try {
            var current = readActiveLocked(db)
            if (current.status == "running") {
                val remaining = if (useUtcFallback || current.elapsedDeadlineMs == null) {
                    val deadline = current.deadlineUtcMs ?: nowUtcMs
                    (deadline - nowUtcMs).coerceAtLeast(0L)
                } else {
                    computeRemainingMs(current, nowUtcMs, nowElapsedMs)
                }
                current = if (remaining <= 0L) {
                    finishAndRecordLocked(db, current, nowUtcMs)
                } else {
                    val updated = current.copy(
                        remainingMs = remaining,
                        elapsedDeadlineMs = nowElapsedMs + remaining,
                        deadlineUtcMs = if (useUtcFallback) current.deadlineUtcMs else nowUtcMs + remaining,
                    )
                    writeActiveLocked(db, updated, nowUtcMs)
                    updated
                }
            }
            val receipts = readPendingReceiptsLocked(db)
            db.setTransactionSuccessful()
            ReconcileResult(snapshot = current, receipts = receipts)
        } finally {
            db.endTransaction()
        }
    }

    fun acknowledgeReceipts(receiptIds: List<String>): Unit = synchronized(lock) {
        if (receiptIds.isEmpty()) return
        val db = writableDatabase
        db.beginTransaction()
        try {
            val values = ContentValues().apply { put("acknowledged", 1) }
            for (receiptId in receiptIds) {
                db.update(
                    "completion_receipts",
                    values,
                    "receipt_id = ?",
                    arrayOf(receiptId),
                )
            }
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    fun currentSnapshot(): NativeTimerSnapshot = synchronized(lock) {
        readActiveLocked(readableDatabase)
    }

    private fun finishAndRecordLocked(
        db: SQLiteDatabase,
        current: NativeTimerSnapshot,
        nowUtcMs: Long,
    ): NativeTimerSnapshot {
        val deadlineUtc = current.deadlineUtcMs ?: nowUtcMs
        val finished = NativeTimerSnapshot(
            timerId = current.timerId,
            generation = current.generation + 1L,
            category = current.category,
            phase = current.phase,
            status = "finished",
            remainingMs = 0L,
            deadlineUtcMs = deadlineUtc,
            elapsedDeadlineMs = null,
        )
        writeActiveLocked(db, finished, nowUtcMs)

        if (current.timerId.isNotEmpty() && LocalDayFormatter.countsForDailyTotal(current.phase)) {
            val receiptId = current.timerId
            val creditedDay = LocalDayFormatter.formatLocalDay(deadlineUtc, TimeZone.getDefault())
            val receiptValues = ContentValues().apply {
                put("receipt_id", receiptId)
                put("timer_id", current.timerId)
                put("generation", current.generation)
                put("category", current.category)
                put("phase", current.phase)
                put("completed_at_utc_ms", deadlineUtc)
                put("credited_day", creditedDay)
                put("acknowledged", 0)
            }
            db.insertWithOnConflict(
                "completion_receipts",
                null,
                receiptValues,
                SQLiteDatabase.CONFLICT_IGNORE,
            )
        }
        return finished
    }

    private fun computeRemainingMs(
        snapshot: NativeTimerSnapshot,
        nowUtcMs: Long,
        nowElapsedMs: Long,
    ): Long {
        val elapsedDeadline = snapshot.elapsedDeadlineMs
        if (elapsedDeadline != null) {
            return (elapsedDeadline - nowElapsedMs).coerceAtLeast(0L)
        }
        val deadlineUtc = snapshot.deadlineUtcMs ?: return snapshot.remainingMs.coerceAtLeast(0L)
        return (deadlineUtc - nowUtcMs).coerceAtLeast(0L)
    }

    private fun readActiveLocked(db: SQLiteDatabase): NativeTimerSnapshot {
        db.rawQuery(
            """
            SELECT timer_id, generation, category, phase, status,
                   remaining_ms, deadline_utc_ms, elapsed_deadline_ms
            FROM active_timer WHERE id = 1
            """.trimIndent(),
            null,
        ).use { cursor ->
            if (!cursor.moveToFirst()) {
                return NativeTimerSnapshot.idle()
            }
            val deadlineIdx = cursor.getColumnIndexOrThrow("deadline_utc_ms")
            val elapsedIdx = cursor.getColumnIndexOrThrow("elapsed_deadline_ms")
            return NativeTimerSnapshot(
                timerId = cursor.getString(cursor.getColumnIndexOrThrow("timer_id")),
                generation = cursor.getLong(cursor.getColumnIndexOrThrow("generation")),
                category = cursor.getString(cursor.getColumnIndexOrThrow("category")),
                phase = cursor.getString(cursor.getColumnIndexOrThrow("phase")),
                status = cursor.getString(cursor.getColumnIndexOrThrow("status")),
                remainingMs = cursor.getLong(cursor.getColumnIndexOrThrow("remaining_ms")),
                deadlineUtcMs = if (cursor.isNull(deadlineIdx)) null else cursor.getLong(deadlineIdx),
                elapsedDeadlineMs = if (cursor.isNull(elapsedIdx)) null else cursor.getLong(elapsedIdx),
            )
        }
    }

    private fun writeActiveLocked(
        db: SQLiteDatabase,
        snapshot: NativeTimerSnapshot,
        updatedAtUtcMs: Long,
    ) {
        val values = ContentValues().apply {
            put("timer_id", snapshot.timerId)
            put("generation", snapshot.generation)
            put("category", snapshot.category)
            put("phase", snapshot.phase)
            put("status", snapshot.status)
            put("remaining_ms", snapshot.remainingMs)
            if (snapshot.deadlineUtcMs == null) {
                putNull("deadline_utc_ms")
            } else {
                put("deadline_utc_ms", snapshot.deadlineUtcMs)
            }
            if (snapshot.elapsedDeadlineMs == null) {
                putNull("elapsed_deadline_ms")
            } else {
                put("elapsed_deadline_ms", snapshot.elapsedDeadlineMs)
            }
            put("updated_at_utc_ms", updatedAtUtcMs)
        }
        db.update("active_timer", values, "id = 1", null)
    }

    private fun readPendingReceiptsLocked(db: SQLiteDatabase): List<CompletionReceipt> {
        val result = mutableListOf<CompletionReceipt>()
        db.rawQuery(
            """
            SELECT receipt_id, timer_id, generation, category, phase,
                   completed_at_utc_ms, credited_day
            FROM completion_receipts
            WHERE acknowledged = 0
            ORDER BY completed_at_utc_ms ASC
            """.trimIndent(),
            null,
        ).use { cursor ->
            while (cursor.moveToNext()) {
                result.add(
                    CompletionReceipt(
                        receiptId = cursor.getString(cursor.getColumnIndexOrThrow("receipt_id")),
                        timerId = cursor.getString(cursor.getColumnIndexOrThrow("timer_id")),
                        generation = cursor.getLong(cursor.getColumnIndexOrThrow("generation")),
                        category = cursor.getString(cursor.getColumnIndexOrThrow("category")),
                        phase = cursor.getString(cursor.getColumnIndexOrThrow("phase")),
                        completedAtUtcMs = cursor.getLong(cursor.getColumnIndexOrThrow("completed_at_utc_ms")),
                        creditedDay = cursor.getString(cursor.getColumnIndexOrThrow("credited_day")),
                    ),
                )
            }
        }
        return result
    }

    companion object {
        private const val DATABASE_NAME = "pomodoro_native_journal.db"
        private const val DATABASE_VERSION = 1

        @Volatile
        private var instance: TimerJournal? = null

        fun getInstance(context: Context): TimerJournal {
            return instance ?: synchronized(this) {
                instance ?: TimerJournal(context).also { instance = it }
            }
        }
    }
}
