package dev.mobileappforge.forge_alarm

import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.util.Log
import dev.mobileappforge.forge_alarm.core.AlarmLook
import dev.mobileappforge.forge_alarm.core.AlarmPhase
import dev.mobileappforge.forge_alarm.core.AlarmRecord
import dev.mobileappforge.forge_alarm.core.AlarmTone
import dev.mobileappforge.forge_alarm.core.Firing
import java.io.File
import java.io.IOException
import java.io.InputStream
import org.json.JSONException
import org.json.JSONObject

/** A failure with the code of Dart's `AlarmError`. */
internal class AlarmFailure(val code: String, message: String) : Exception(message)

/**
 * The one alarm. Its next ring is an alarm clock of the system
 * (`AlarmManager.setAlarmClock`), which wakes the device and starts the
 * process if it is not running; [AlarmReceiver] then rings it through
 * [RingService]. Its record lives in the app's shared preferences; a
 * process that starts finds what the last one left ([AlarmRecord.catchUp]).
 *
 * Everything runs on the main thread: the plugin's calls, the receiver and
 * the service.
 */
@SuppressLint("StaticFieldLeak") // The application's context.
internal object InAppAlarm {
    private const val TAG = "forge_alarm"
    private const val PREFERENCES = "forge_alarm"
    private const val RECORD = "record"
    private const val ASKED = "askedNotifications"

    private lateinit var context: Context

    /**
     * The status streams of the app's engines, by their plugin, and the
     * plugins' own watchers: each is called whenever the record changes.
     */
    private val listeners = mutableMapOf<Any, () -> Unit>()

    var record: AlarmRecord? = null
        private set(value) {
            if (value == field) return
            field = value
            val preferences = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit()
            if (value == null) {
                preferences.remove(RECORD)
            } else {
                preferences.putString(RECORD, JSONObject(value.toMap()).toString())
            }
            preferences.commit()
            publish()
        }

    val status: Map<String, Any>
        get() = record?.channelMap(System.currentTimeMillis()) ?: AlarmRecord.noneChannelMap

    /** The tone's copy, which [RingService] plays. */
    val toneFile: File
        get() = File(context.noBackupFilesDir, "forge_alarm/tone")

    /** Whether notifications were asked for through this package. */
    var askedNotifications: Boolean
        get() = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getBoolean(ASKED, false)
        set(value) {
            context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).edit().putBoolean(ASKED, value).apply()
        }

    /**
     * Reads the record, catches up on what happened while no process ran
     * and arms the next ring, once per process, whichever part of it (the
     * plugin, the receiver, the service) comes first.
     */
    fun start(context: Context) {
        if (this::context.isInitialized) return
        this.context = context.applicationContext
        val next = read()
        if (next != null && next.catchUp(System.currentTimeMillis())) {
            Log.w(TAG, "A new process found the alarm ${next.phase.channelName}")
        }
        record = next
        arm()
    }

    private fun read(): AlarmRecord? {
        val text = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE).getString(RECORD, null)
            ?: return null
        return try {
            val json = JSONObject(text)
            AlarmRecord.fromMap(json.keys().asSequence().associateWith { json.get(it) })
        } catch (error: JSONException) {
            null
        }
    }

    fun listen(owner: Any, listener: () -> Unit) {
        listeners[owner] = listener
        listener()
    }

    fun unlisten(owner: Any) {
        listeners.remove(owner)
    }

    fun publish() {
        listeners.values.toList().forEach { it() }
    }

    // The alarm

    /** The id of the app's drawable named [name]; 0 when it has none. */
    @SuppressLint("DiscouragedApi") // The app names its icon, as forge_notifications takes it.
    fun drawable(name: String): Int = context.resources.getIdentifier(name, "drawable", context.packageName)

    /**
     * Sets the alarm, replacing any alarm set before, ringing or not. The
     * tone, read from [source], is copied first: an unreadable one fails
     * and leaves the alarm set before as it was.
     */
    fun schedule(
        at: Long,
        window: Long?,
        snooze: Long,
        snoozeLimit: Int?,
        snoozeUntil: Long?,
        look: AlarmLook,
        tone: AlarmTone,
        source: () -> InputStream,
    ) {
        if (!alarms().canScheduleExactAlarms()) {
            throw AlarmFailure("failed", "Exact alarms are not allowed: declare USE_EXACT_ALARM")
        }
        if (drawable(look.icon) == 0) throw AlarmFailure("failed", "No drawable ${look.icon}")
        val copy = File(toneFile.path + ".new")
        try {
            copy.parentFile?.mkdirs()
            source().use { input -> copy.outputStream().use { input.copyTo(it) } }
        } catch (error: IOException) {
            copy.delete()
            throw AlarmFailure("failed", "No tone at ${tone.asset}")
        }
        silence()
        copy.renameTo(toneFile)
        record = AlarmRecord(at, window, snooze, snoozeLimit, snoozeUntil, look, tone)
        arm()
    }

    /**
     * Rings the set alarm now; one ringing or snoozed is left as it is.
     * The ring comes through the system's alarm clock like any other, which
     * lets the process start the service from the background.
     */
    fun ringNow() {
        val current = record?.copy()
        if (current == null || current.phase == AlarmPhase.STOPPED) {
            throw AlarmFailure("noAlarm", "No alarm is set")
        }
        if (current.ringNow(System.currentTimeMillis())) {
            record = current
            arm()
        }
    }

    /**
     * Snoozes the ringing alarm; one not ringing, past its snooze limit or
     * whose snooze would end after its deadline is left as it is.
     */
    fun snooze() {
        val next = record?.copy() ?: return
        if (!next.snooze(System.currentTimeMillis())) return
        silence()
        record = next
        arm()
    }

    /**
     * The notification's Snooze: refused, the alarm rings on and its
     * notification offers Stop only.
     */
    fun snoozeFromNotification() {
        snooze()
        if (record?.phase == AlarmPhase.ALERTING) RingService.repost(context)
    }

    /** The notification's Stop, or the app's. */
    fun stop() {
        val next = record?.copy() ?: return
        if (!next.stop()) return
        silence()
        record = next
        arm()
    }

    /** Cancels the alarm, ringing or not, and forgets it. */
    fun cancel() {
        silence()
        record = null
        arm()
    }

    // Ringing

    /** The next ring came ([AlarmReceiver]): waits, misses or rings. */
    fun fire() {
        val next = record?.copy() ?: return
        val now = System.currentTimeMillis()
        val due = next.nextRingAt
        when (next.fire(now)) {
            Firing.NONE -> return
            Firing.WAIT -> arm()
            Firing.MISSED -> {
                Log.e(TAG, "Missed: the alarm came ${(now - (due ?: now)) / 1000} s late")
                record = next
            }
            Firing.RING -> {
                next.ring(now)
                record = next
                arm()
                RingService.start(context, next.look)
            }
        }
    }

    /** Sets the system's alarm clock for the next ring, or clears it. */
    private fun arm() {
        val alarms = alarms()
        val operation = PendingIntent.getBroadcast(
            context,
            0,
            Intent(context, AlarmReceiver::class.java).setAction(AlarmReceiver.FIRE),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        alarms.cancel(operation)
        val next = record?.nextRingAt ?: return
        try {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(next, open(context)), operation)
        } catch (error: SecurityException) {
            Log.e(TAG, "Not armed: ${error.message}")
        }
    }

    private fun alarms() = context.getSystemService(AlarmManager::class.java)

    /** Ends the sound and the notification. */
    private fun silence() = RingService.stop(context)

    /** Opens the app's launcher activity, which shows its ringing screen. */
    fun open(context: Context): PendingIntent? = launch(context, null, 1)

    /**
     * Stops the alarm through the app's launcher activity, which the plugin
     * sees ([STOP]): a notification action may not start an activity from
     * a receiver.
     */
    fun stopAndOpen(context: Context): PendingIntent? = launch(context, STOP, 2)

    private fun launch(context: Context, action: String?, request: Int): PendingIntent? {
        val component = context.packageManager.getLaunchIntentForPackage(context.packageName)?.component
            ?: return null
        val intent = Intent(action)
            .setComponent(component)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(
            context,
            request,
            intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    const val STOP = "dev.mobileappforge.forge_alarm.STOP"
}
