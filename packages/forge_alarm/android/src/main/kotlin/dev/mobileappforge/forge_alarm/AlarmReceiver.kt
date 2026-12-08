package dev.mobileappforge.forge_alarm

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * The system's alarm clock coming due ([FIRE]), which may start the
 * process, and the ringing notification's Snooze ([SNOOZE]), which works on
 * a locked phone. The alarm clock lets the process start [RingService]
 * from the background.
 */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        InAppAlarm.start(context)
        when (intent.action) {
            FIRE -> InAppAlarm.fire()
            SNOOZE -> InAppAlarm.snoozeFromNotification()
        }
    }

    internal companion object {
        const val FIRE = "dev.mobileappforge.forge_alarm.FIRE"
        const val SNOOZE = "dev.mobileappforge.forge_alarm.SNOOZE"
    }
}
