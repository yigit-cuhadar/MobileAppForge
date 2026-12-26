package dev.mobileappforge.forge_night_capture

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioRecordingConfiguration
import android.os.Build
import android.os.Handler
import android.os.SystemClock
import android.util.Log
import dev.mobileappforge.forge_night_capture.core.AudioRing
import dev.mobileappforge.forge_night_capture.core.Decimator
import dev.mobileappforge.forge_night_capture.core.EpochBuilder
import dev.mobileappforge.forge_night_capture.core.EpochLedger
import dev.mobileappforge.forge_night_capture.core.Level
import dev.mobileappforge.forge_night_capture.core.NightLog
import dev.mobileappforge.forge_night_capture.core.NoiseFloor
import dev.mobileappforge.forge_night_capture.core.Segmenter
import dev.mobileappforge.forge_night_capture.core.SoundSegment
import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.util.Date

/** Why the session or the listening could not start; [code] is Dart's `NightCaptureError`. */
internal class CaptureException(val code: String, message: String) : Exception(message) {
    companion object {
        fun alreadyRunning() = CaptureException("alreadyRunning", "A session is already running")

        fun microphoneDenied() = CaptureException("microphoneDenied", "Microphone access is not granted")

        fun audioUnavailable(reason: String) = CaptureException("audioUnavailable", reason)
    }
}

internal data class Battery(val level: Double?, val charging: Boolean?)

internal const val TAG = "forge_night_capture"

/**
 * One night on Android: the microphone and the accelerometer from [start]
 * to [endCapture], written to its night log as iOS's `NightSession`
 * writes it. Every method runs on [handler]'s thread, where the
 * recording's buffers, the accelerometer's samples and the epoch timer
 * all arrive, so the state needs no lock. The process stays alive under
 * the microphone foreground service ([CaptureService]); the recording
 * keeps the CPU awake, so no wake lock of its own is taken.
 *
 * Overnight it only measures and cuts loud stretches into segment files
 * (`sound` lines); the morning pass writes their events.
 *
 * A recording that breaks (the audio server restarting) is opened again
 * at once and retried a few times; failing that, and while another app's
 * capture silences it (a call), capture pauses, and every epoch boundary
 * tries again. A pause costs the epochs it touched, written as a gap.
 */
internal class NightSession(
    private val context: Context,
    private val folder: File,
    private val handler: Handler,
    private val onLimit: () -> Unit,
) {
    val startedAt = Date()
    private val startedAtElapsed = SystemClock.elapsedRealtime()
    private val base = NightLog.baseName(startedAt)
    val log = File(folder, NightLog.logName(base))

    var running = false
        private set
    var epochsWritten = 0
        private set
    var lastWrite: Date? = null
        private set
    var soundsWritten = 0
        private set
    val paused: Boolean get() = ledger.paused

    private var out: FileOutputStream? = null
    private var record: AudioRecord? = null
    private var reader: Reader? = null

    /** Another app's capture silences this one (a call); the recording runs on. */
    private var silenced = false

    /** Each recording's number: buffers of one replaced are dropped. */
    private var generation = 0
    private var recordingCallback: AudioManager.AudioRecordingCallback? = null

    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val decimator = Decimator()
    private val motion = object : SensorEventListener {
        override fun onSensorChanged(event: SensorEvent) {
            if (!running || !decimator.keep(event.timestamp)) return
            val g = SensorManager.STANDARD_GRAVITY.toDouble()
            builder.addAcceleration(event.values[0] / g, event.values[1] / g, event.values[2] / g)
        }

        override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {}
    }

    private val builder = EpochBuilder()
    private val floor = NoiseFloor()
    private val ledger = EpochLedger()
    private val pending = mutableListOf<String>()

    /** The boundary the timer waits for: epoch `nextBoundary - 1` is running. */
    private var nextBoundary = 1
    private val tick = Runnable { tick() }

    /**
     * Seconds from [startedAt] where hearing last began (the recording's
     * start, or the end of a pause), and the frames heard since.
     */
    private var anchor = 0.0
    private var frames = 0L
    private var ring = AudioRing(SAMPLE_RATE * PRE_ROLL_CAPACITY)
    private val segmenter = Segmenter()
    private var segment: Pair<SegmentWriter, String>? = null
    private var segmentsStarted = 0

    /** On any failure nothing is left behind: no log, no recording. */
    fun start(battery: Battery) {
        if (!folder.isDirectory && !folder.mkdirs()) {
            throw CaptureException.audioUnavailable("Folder not created: ${folder.path}")
        }
        try {
            out = FileOutputStream(log)
            append(NightLog.start(startedAt, device = DEVICE, battery = battery.level, charging = battery.charging))
            startRecording()
        } catch (error: Exception) {
            stopRecording()
            runCatching { out?.close() }
            out = null
            log.delete()
            throw CaptureException.audioUnavailable("Not started: ${error.message}")
        }
        running = true
        sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)?.let {
            sensors.registerListener(motion, it, SENSOR_PERIOD_US, handler)
        } ?: Log.e(TAG, "No accelerometer: activity stays 0")
        observe()
        scheduleTick()
    }

    /**
     * Ends the capture (a stop, or the 14-hour limit): the open segment
     * closes, the recording stops, and the `stop` line holds what the `end`
     * line will carry once the morning pass has written the events.
     */
    fun endCapture(reason: NightLog.EndReason, battery: Battery) {
        if (!running) return
        if (!ledger.paused) handle(segmenter.finish(audioNow))
        flush()
        val (gap, i) = ledger.end(nextBoundary - 1)
        gap?.let { write(NightLog.gap(it.fromI, it.toI)) }
        running = false
        handler.removeCallbacks(tick)
        sensors.unregisterListener(motion)
        unobserve()
        stopRecording()
        write(NightLog.stop(i, reason, Date(), battery = battery.level, charging = battery.charging))
        runCatching { out?.close() }
        out = null
    }

    /** While the app plays a sound of its own: the epochs go on, marked, but no loud stretch is cut. */
    fun setSoundsMuted(muted: Boolean) {
        if (!running) return
        builder.playing = muted
        handle(segmenter.setMuted(muted, audioNow))
    }

    // Epochs

    private val elapsed: Double get() = (SystemClock.elapsedRealtime() - startedAtElapsed) / 1000.0

    private fun scheduleTick() {
        val at = startedAtElapsed + nextBoundary * NightLog.EPOCH_SECONDS * 1000L
        handler.postDelayed(tick, maxOf(0L, at - SystemClock.elapsedRealtime()))
    }

    private fun tick() {
        if (!running) return
        val ended = nextBoundary - 1
        if (ledger.counts(ended)) {
            val epoch = builder.take(ended)
            if (!epoch.playing) floor.add(epoch.levelMean)
            pending += epoch.line
            if (pending.size == 2) flush()
        } else {
            builder.discard()
        }
        nextBoundary += 1
        if (record == null) {
            try {
                startRecording()
            } catch (error: Exception) {
                Log.e(TAG, "Not resumed: ${error.message}")
            }
        }
        update()
        if (nextBoundary - 1 >= NightLog.LIMIT_EPOCHS) {
            onLimit()
            return
        }
        scheduleTick()
    }

    // Audio

    /** The session time at the end of the last buffer heard. */
    private val audioNow: Double get() = if (record != null) anchor + frames.toDouble() / SAMPLE_RATE else elapsed

    private fun startRecording() {
        val record = Microphone.record(context, SAMPLE_RATE, CHUNK)
        generation += 1
        this.record = record
        silenced = false
        hearFromNow()
        reader = Reader(record, generation).also { it.start() }
    }

    /**
     * Puts the audio clock back on [elapsed] with an empty ring. A pause
     * drops its buffers (a silenced recording's included), so without this
     * the sounds after it would be timed inside the gap, and could take
     * audio from before it as pre-roll.
     */
    private fun hearFromNow() {
        anchor = elapsed
        frames = 0
        ring = AudioRing(SAMPLE_RATE * PRE_ROLL_CAPACITY)
    }

    private fun stopRecording() {
        generation += 1
        reader?.finish()
        reader = null
        record = null
    }

    private fun process(samples: FloatArray) {
        if (!running || ledger.paused) return
        val meanSquare = Level.meanSquare(samples)
        val at = audioNow
        val duration = samples.size.toDouble() / SAMPLE_RATE
        frames += samples.size
        builder.addBuffer(meanSquare)
        segment?.let { (writer, _) ->
            try {
                writer.write(samples)
            } catch (error: Exception) {
                Log.e(TAG, "Segment not written: ${error.message}")
            }
        }
        ring.append(samples)
        handle(
            segmenter.level(
                Level.decibels(meanSquare), floor.value, at, duration, ring.count.toDouble() / SAMPLE_RATE,
            ),
        )
    }

    // Segments

    private fun handle(outputs: List<Segmenter.Output>) {
        for (output in outputs) {
            when (output) {
                is Segmenter.Output.Open -> openSegment(output.at)
                is Segmenter.Output.Close -> closeSegment(output.segment)
            }
        }
    }

    /** Starts a segment file with the ring's audio from [at] to now. */
    private fun openSegment(at: Double) {
        if (segmentsStarted >= Segmenter.LIMIT) return
        val name = NightLog.segmentName(base, segmentsStarted + 1)
        try {
            val writer = SegmentWriter(File(folder, name), SAMPLE_RATE)
            val held = ring.samples
            val count = minOf(held.size, Math.round((audioNow - at) * SAMPLE_RATE).toInt())
            writer.write(held, held.size - count, count)
            segment = writer to name
            segmentsStarted += 1
        } catch (error: Exception) {
            Log.e(TAG, "Segment not started: ${error.message}")
        }
    }

    private fun closeSegment(sound: SoundSegment) {
        val (writer, file) = segment ?: return
        segment = null
        try {
            writer.close()
        } catch (error: Exception) {
            Log.e(TAG, "Segment not closed: ${error.message}")
        }
        write(NightLog.sound(sound, file))
        soundsWritten += 1
    }

    // Interruptions

    /** Another app's capture silencing this one (Android 10 and later). */
    private fun observe() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        val callback = object : AudioManager.AudioRecordingCallback() {
            override fun onRecordingConfigChanged(configs: List<AudioRecordingConfiguration>) {
                val id = record?.audioSessionId ?: return
                val mine = configs.firstOrNull { it.clientAudioSessionId == id } ?: return
                if (mine.isClientSilenced == silenced) return
                silenced = mine.isClientSilenced
                update()
            }
        }
        audioManager.registerAudioRecordingCallback(callback, handler)
        recordingCallback = callback
    }

    private fun unobserve() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return
        recordingCallback?.let { audioManager.unregisterAudioRecordingCallback(it) }
        recordingCallback = null
    }

    private val audioManager get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    /** Pauses while nothing is heard (no recording, or a silenced one); resumes once it is. */
    private fun update() {
        if (!running) return
        val hearing = record != null && !silenced
        if (!hearing && !ledger.paused) {
            ledger.pause(nextBoundary - 1)
            handle(segmenter.finish(audioNow))
            flush()
        } else if (hearing && ledger.paused) {
            hearFromNow()
            ledger.resume(nextBoundary - 1)?.let { write(NightLog.gap(it.fromI, it.toI)) }
        }
    }

    /** The recording broke: open it again at once. The epoch goes on; an open segment ends. */
    private fun restart(retry: Int = 0) {
        if (!running) return
        handle(segmenter.finish(audioNow))
        stopRecording()
        try {
            startRecording()
        } catch (error: Exception) {
            Log.e(TAG, "Not restarted (retry $retry): ${error.message}")
            if (retry < RESTART_RETRIES) {
                handler.postDelayed({ if (record == null) restart(retry + 1) }, RESTART_WAIT_MS)
            }
        }
        update()
    }

    // Files

    private fun flush() {
        if (pending.isEmpty()) return
        write(pending.joinToString(""))
        epochsWritten += pending.size
        pending.clear()
    }

    private fun write(text: String) {
        try {
            append(text)
        } catch (error: IOException) {
            Log.e(TAG, "Log not written: ${error.message}")
        }
    }

    private fun append(text: String) {
        val out = out ?: return
        out.write(text.toByteArray())
        out.fd.sync()
        lastWrite = Date()
    }

    /** One recording, read on its own thread; its buffers go to the session's. */
    private inner class Reader(
        private val record: AudioRecord,
        private val generation: Int,
    ) : Thread("forge_night_capture.night") {
        @Volatile private var live = true

        override fun run() {
            val buffer = ShortArray(CHUNK)
            while (live) {
                val count = record.read(buffer, 0, buffer.size)
                if (count < 0) {
                    if (live) post { restart() }
                    return
                }
                if (count == 0) continue
                val samples = FloatArray(count) { buffer[it] / Microphone.FULL_SCALE }
                post { process(samples) }
            }
        }

        /** Runs [act] on the session's thread unless this recording was replaced or stopped. */
        private fun post(act: () -> Unit) {
            handler.post { if (this@NightSession.generation == generation) act() }
        }

        fun finish() {
            live = false
            runCatching { record.stop() }
            join()
            record.release()
        }
    }

    private companion object {
        /** The segments' rate, so they need no resampling. */
        const val SAMPLE_RATE = 16_000

        /** Reads of 0.1 s, as iOS's tap buffers. */
        const val CHUNK = SAMPLE_RATE / 10
        const val PRE_ROLL_CAPACITY = 3

        /** Asked at 50 Hz and kept at the log's 25 Hz ([Decimator]). */
        const val SENSOR_PERIOD_US = 20_000
        const val RESTART_RETRIES = 3
        const val RESTART_WAIT_MS = 500L
        val DEVICE = "${Build.MANUFACTURER} ${Build.MODEL}"
    }
}
