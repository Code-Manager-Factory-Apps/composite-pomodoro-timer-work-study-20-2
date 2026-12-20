package com.ahmed.pomodoro.composite_pomodoro_timer

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class TimerAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        when (action) {
            TimerConstants.ACTION_EXPIRE -> {
                val timerId = intent.getStringExtra(TimerConstants.EXTRA_TIMER_ID) ?: ""
                val generation = intent.getLongExtra(TimerConstants.EXTRA_GENERATION, -1L)
                if (timerId.isNotEmpty() && generation >= 0L) {
                    TimerRuntime.handleAlarmExpiry(context, timerId, generation)
                }
            }
            TimerConstants.ACTION_PAUSE -> TimerRuntime.pause(context)
            TimerConstants.ACTION_RESUME -> TimerRuntime.resume(context)
            TimerConstants.ACTION_STOP -> TimerRuntime.stop(context)
            TimerConstants.ACTION_DISMISS -> TimerRuntime.dismissAlarm(context)
        }
    }
}
