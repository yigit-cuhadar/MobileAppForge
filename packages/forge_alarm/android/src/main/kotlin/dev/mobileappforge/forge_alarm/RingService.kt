package dev.mobileappforge.forge_alarm

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import dev.mobileappforge.forge_alarm.core.AlarmLook
import dev.mobileappforge.forge_alarm.core.AlarmPhase
import dev.mobileappforge.forge_alarm.core.AlarmRecord
import dev.mobileappforge.forge_alarm.core.AlarmTone

/**
 * Rings the alarm: a foreground service of type `systemExempted`, the type
 * Android 14 and later keep for alarm clocks of apps holding
 * `USE_EXACT_ALARM`, with no time limit (`shortService` ends after three
 * minutes; `mediaPlayback` is for media the user started). It runs while
 * the alarm rings, so the tone sounds on a locked phone.
 *
 * Its notification is the ringing notification: the look's title, Snooze
 * while the alarm may snooze, and Stop, which opens the app; its
 * full-screen intent opens the app's launcher activity over the lock
 * screen. The tone loops on the alarm stream, rising from near silence
 * ([AlarmTone.volume]); one that stops playing is started again, from the
 * ramp's start, at the next check. The system's alarm sound stands in for
 * a tone that cannot play.
 *
 * The system ends an app that stops a service it started in the foreground
 * before the service called `startForeground`, so an alarm stopped or set
 * again in between ([stop]) is left to [onStartCommand], which calls it for
 * an alarm that no longer rings too.
 */
class RingService : Service() {
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var ringingSince = 0L

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        starts = maxOf(0, starts - 1)
        InAppAlarm.start(this)
        val record = InAppAlarm.record?.takeIf { it.phase == AlarmPhase.ALERTING }
        try {
            startForeground(
                NOTIFICATION_ID,
                if (record == null) endedNotification() else notification(this, record),
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED,
            )
        } catch (error: RuntimeException) {
            // A SecurityException, or ForegroundServiceStartNotAllowedException:
            // the alarm stays alerting, unheard, as on iOS a tone that fails.
            Log.e(TAG, "Not rung: ${error.message}")
            stopSelf(startId)
            return START_NOT_STICKY
        }
        if (record == null) {
            // By its id: a start still to come needs the service.
            stopSelf(startId)
            return START_NOT_STICKY
        }
        handler.removeCallbacksAndMessages(null)
        play(record.tone)
        handler.postDelayed(::check, CHECK_EVERY)
        closeSnoozeOnTime(record)
        // Not restarted after the system kills it: the alarm ended with the
        // process, and the next process finds it stopped.
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        handler.removeCallbacksAndMessages(null)
        player?.release()
        player = null
        stopForeground(STOP_FOREGROUND_REMOVE)
    }

    /**
     * For an alarm that no longer rings: gone before the system shows it,
     * which it may put off ten seconds, and opening nothing.
     */
    private fun endedNotification(): Notification = Notification.Builder(this, CHANNEL_ID)
        .setSmallIcon(applicationInfo.icon)
        .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_DEFERRED)
        .build()

    /** Starts the tone from the ramp's start, whether it played before or not. */
    private fun play(tone: AlarmTone) {
        player?.release()
        player = null
        val file = InAppAlarm.toneFile.takeIf { it.exists() }?.path
        player = file?.let { open(tone) { setDataSource(it) } }
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)?.let {
                Log.e(TAG, "The tone did not start: the alarm sound plays")
                open(tone) { setDataSource(this@RingService, it) }
            }
        if (player == null) return
        ringingSince = SystemClock.elapsedRealtime()
        handler.post(rise)
    }

    /** A looping player of [setSource] on the alarm stream, started; null when it fails. */
    private fun open(tone: AlarmTone, setSource: MediaPlayer.() -> Unit): MediaPlayer? {
        val player = MediaPlayer()
        return try {
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            player.setWakeMode(this, PowerManager.PARTIAL_WAKE_LOCK)
            player.setSource()
            player.isLooping = true
            val volume = tone.volume(0)
            player.setVolume(volume, volume)
            player.prepare()
            player.start()
            player
        } catch (error: Exception) {
            Log.e(TAG, "The tone did not start: ${error.message}")
            player.release()
            null
        }
    }

    private val rise = object : Runnable {
        override fun run() {
            val player = player ?: return
            val tone = InAppAlarm.record?.tone ?: return
            val elapsed = SystemClock.elapsedRealtime() - ringingSince
            val volume = tone.volume(elapsed)
            player.setVolume(volume, volume)
            if (elapsed < tone.ramp) handler.postDelayed(this, RAMP_STEP)
        }
    }

    /** While the alarm rings: a tone that does not play is started again. */
    private fun check() {
        val record = InAppAlarm.record?.takeIf { it.phase == AlarmPhase.ALERTING } ?: return
        if (player?.isPlaying != true) {
            handler.removeCallbacks(rise)
            play(record.tone)
        }
        handler.postDelayed(::check, CHECK_EVERY)
    }

    /**
     * At the snooze deadline's last moment the notification offers Stop
     * only and the app hears that it can no longer snooze.
     */
    private fun closeSnoozeOnTime(record: AlarmRecord) {
        val closes = record.snoozeClosesAt ?: return
        val now = System.currentTimeMillis()
        if (!record.canSnooze(now)) return
        handler.postDelayed({
            if (InAppAlarm.record?.phase == AlarmPhase.ALERTING) {
                repost(this)
                InAppAlarm.publish()
            }
        }, closes - now + 1)
    }

    internal companion object {
        private const val TAG = "forge_alarm"
        private const val CHANNEL_ID = "forge_alarm_ringing"
        private const val NOTIFICATION_ID = 7303
        private const val CHECK_EVERY = 5_000L
        private const val RAMP_STEP = 250L

        /** Starts of the service [onStartCommand] has not been called for yet. */
        private var starts = 0

        /** Rings [look]'s alarm. */
        fun start(context: Context, look: AlarmLook) {
            try {
                // Silent: the service plays the tone. High importance lets the
                // full-screen intent open the app over the lock screen.
                val channel = NotificationChannel(CHANNEL_ID, look.channel, NotificationManager.IMPORTANCE_HIGH)
                channel.setSound(null, null)
                channel.lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                context.getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
                val started = context.startForegroundService(Intent(context, RingService::class.java))
                // Counted, it would keep [stop] from stopping any later ring.
                if (started == null) Log.e(TAG, "Not rung: the service did not start") else starts++
            } catch (error: RuntimeException) {
                Log.e(TAG, "Not rung: ${error.message}")
            }
        }

        /** Ends the ringing; a service still starting ends itself. */
        fun stop(context: Context) {
            if (starts > 0) return
            context.stopService(Intent(context, RingService::class.java))
        }

        /** Posts the ringing notification again as it stands. */
        fun repost(context: Context) {
            val record = InAppAlarm.record ?: return
            context.getSystemService(NotificationManager::class.java)
                .notify(NOTIFICATION_ID, notification(context, record))
        }

        private fun notification(context: Context, record: AlarmRecord): Notification {
            val open = InAppAlarm.open(context)
            val builder = Notification.Builder(context, CHANNEL_ID)
                // An update may have taken the scheduled icon away; the
                // notification needs one.
                .setSmallIcon(InAppAlarm.drawable(record.look.icon).takeIf { it != 0 } ?: context.applicationInfo.icon)
                .setContentTitle(record.look.title)
                .setCategory(Notification.CATEGORY_ALARM)
                .setVisibility(Notification.VISIBILITY_PUBLIC)
                .setOngoing(true)
                .setOnlyAlertOnce(true)
                .setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
                .setContentIntent(open)
                .setFullScreenIntent(open, true)
            if (record.canSnooze(System.currentTimeMillis())) {
                val snooze = PendingIntent.getBroadcast(
                    context,
                    0,
                    Intent(context, AlarmReceiver::class.java).setAction(AlarmReceiver.SNOOZE),
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
                )
                builder.addAction(Notification.Action.Builder(null, record.look.snooze, snooze).build())
            }
            builder.addAction(Notification.Action.Builder(null, record.look.stop, InAppAlarm.stopAndOpen(context)).build())
            return builder.build()
        }
    }
}
