package dev.mobileappforge.forge_night_capture

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import dev.mobileappforge.forge_night_capture.core.MicrophoneUse
import dev.mobileappforge.forge_night_capture.core.Morning
import dev.mobileappforge.forge_night_capture.core.NightLog
import dev.mobileappforge.forge_night_capture.core.Unclassified
import java.io.File
import java.util.concurrent.FutureTask
import kotlin.concurrent.thread

/**
 * The process's one session on Android. It lives here, not in the Flutter
 * engine, so it keeps running and writing without Dart, under
 * [CaptureService]. The session is only touched on its own thread; the
 * rest only on the main thread.
 *
 * A night ends in two steps, as on iOS: capture stops at once (the `stop`
 * line), then the morning pass writes its sounds' events and `end`. There
 * is no classifier on Android yet ([Unclassified]), so the pass runs at
 * once, in the background too.
 */
internal object NightCapture {
    private lateinit var context: Context
    private val main = Handler(Looper.getMainLooper())
    private val sessionThread = HandlerThread("forge_night_capture.session").apply { start() }
    private val sessionHandler = Handler(sessionThread.looper)

    /** The running session, or the last one, for its status; on the session's thread only. */
    private var session: NightSession? = null

    /** The night, the morning passes and the listening, which exclude one another. */
    val use = MicrophoneUse()

    /** The logs whose morning pass runs, with what waits for it to end. */
    private val waiting = mutableMapOf<String, MutableList<() -> Unit>>()

    /** A start waiting for [CaptureService] to be in the foreground. */
    private var starting: Starting? = null

    private class Starting(val folder: String, val done: (Result<String>) -> Unit)

    fun attach(context: Context) {
        this.context = context.applicationContext
    }

    fun microphoneGranted() =
        context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    /**
     * Starts [CaptureService] in the foreground, then the session writing
     * into [folder]; [done] gets the log's path. Refused while a morning
     * pass runs and while listening; Android refuses the service to an app
     * in the background.
     */
    fun start(folder: String, notification: CaptureService.Notice, done: (Result<String>) -> Unit) {
        if (!microphoneGranted()) return done(Result.failure(CaptureException.microphoneDenied()))
        if (!use.mayStartNight || starting != null) return done(Result.failure(CaptureException.alreadyRunning()))
        use.nightStarted()
        starting = Starting(folder, done)
        try {
            CaptureService.start(context, notification)
        } catch (error: RuntimeException) {
            // ForegroundServiceStartNotAllowedException is an IllegalStateException.
            refused("Not started: ${error.message}")
        }
    }

    /** [CaptureService] is in the foreground: the night begins. Whether the service is wanted. */
    fun serviceStarted(): Boolean {
        val start = starting ?: return onSession { session?.running == true }
        starting = null
        val battery = battery()
        val outcome = onSession {
            runCatching {
                val night = NightSession(context, File(start.folder), sessionHandler) { main.post { endForLimit() } }
                night.start(battery)
                session = night
                night.log.path
            }
        }
        if (outcome.isFailure) use.nightNotStarted()
        start.done(outcome)
        return outcome.isSuccess
    }

    /** Android refused [CaptureService] its foreground. */
    fun refused(message: String) {
        val start = starting ?: return
        starting = null
        use.nightNotStarted()
        start.done(Result.failure(CaptureException.audioUnavailable(message)))
    }

    /** Ends the night; [done] runs on the main thread once its morning pass is over. */
    fun stop(done: () -> Unit) {
        val battery = battery()
        val (path, ended) = onSession {
            val night = session
            val ended = night?.running == true
            if (ended) night.endCapture(NightLog.EndReason.STOPPED, battery)
            night?.log?.path to ended
        }
        if (path == null || (!ended && waiting[path] == null)) return done()
        if (ended) ended(path)
        finish(path, writeEnd = true, done)
    }

    private fun endForLimit() {
        val battery = battery()
        val path = onSession {
            val night = session?.takeIf { it.running } ?: return@onSession null
            night.endCapture(NightLog.EndReason.LIMIT, battery)
            night.log.path
        } ?: return
        ended(path)
        finish(path, writeEnd = true) {}
    }

    private fun ended(path: String) {
        use.nightEnded(path)
        CaptureService.stop(context)
    }

    /** Mutes or unmutes the running session's sound cutting; without one, nothing. */
    fun setSoundsMuted(muted: Boolean) {
        onSession { session?.setSoundsMuted(muted) }
    }

    /**
     * The morning pass over a log no session writes (one a killed app
     * left), without its `end` line, which recovery writes. Refused while
     * listening.
     */
    fun classify(path: String, done: () -> Unit) {
        if (!use.classify(path)) throw CaptureException.alreadyRunning()
        finish(path, writeEnd = false, done)
    }

    /** For the method channel: times in milliseconds since the epoch. */
    fun status(): Map<String, Any?> {
        val base = mapOf("finishing" to use.finishing.isNotEmpty(), "listening" to (use.listening != null))
        return base + onSession {
            val night = session ?: return@onSession mapOf("running" to false)
            mapOf(
                "running" to night.running,
                "logPath" to night.log.path,
                "startedAt" to night.startedAt.time,
                "epochs" to night.epochsWritten,
                "lastWrite" to night.lastWrite?.time,
                "sounds" to night.soundsWritten,
                "paused" to night.paused,
            )
        }
    }

    private fun finish(path: String, writeEnd: Boolean, done: () -> Unit) {
        waiting[path]?.let {
            it += done
            return
        }
        waiting[path] = mutableListOf(done)
        thread(name = "forge_night_capture.morning") {
            val log = File(path)
            try {
                Morning.run(log, Unclassified)
            } catch (error: Exception) {
                Log.e(TAG, "Morning pass failed: ${error.message}")
            }
            if (writeEnd) {
                try {
                    Morning.end(log)
                } catch (error: Exception) {
                    Log.e(TAG, "End not written: ${error.message}")
                }
            }
            main.post {
                use.finished(path)
                waiting.remove(path)?.forEach { it() }
            }
        }
    }

    /** Runs [block] on the session's thread and waits for it. */
    private fun <T> onSession(block: () -> T): T {
        if (Looper.myLooper() == sessionThread.looper) return block()
        val task = FutureTask(block)
        sessionHandler.post(task)
        return task.get()
    }

    private fun battery(): Battery {
        val intent = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            ?: return Battery(null, null)
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        val plugged = intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, -1)
        return Battery(
            level = if (level >= 0 && scale > 0) level.toDouble() / scale else null,
            // Plugged in, charging or full, as iOS's charging.
            charging = if (plugged < 0) null else plugged != 0,
        )
    }
}
