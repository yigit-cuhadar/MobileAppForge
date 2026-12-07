package dev.mobileappforge.forge_night_capture

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import kotlin.math.log10
import kotlin.math.max

/**
 * The foreground listening of Dart's `NightCapture.listen`: about three
 * times a second, the level heard since the last time, measured as iOS
 * and the night log measure `levelMean` (the mean square of samples of
 * full scale 1, in dBFS, at least -120). It records without the
 * platform's processing where the device offers that and it starts, else
 * from the source tuned for speech recognition, which has no automatic
 * gain.
 *
 * It listens only in the foreground: [background] stops the recording and
 * [foreground] starts it again. A start that still fails after a few
 * retries, or a recording that breaks, ends the listening ([failed]).
 * Called on the main thread; [emit] and [failed] run there.
 */
internal class LiveListener(
    private val context: Context,
    private val emit: (level: Double) -> Unit,
    private val failed: (message: String) -> Unit,
) {
    private val main = Handler(Looper.getMainLooper())
    private var run: Run? = null
    private var stopped = false

    /** Each restart's number: a retry scheduled before a newer one does nothing. */
    private var attempt = 0

    /** Throws when it cannot record; nothing is left recording then. */
    fun start() {
        run = Run(record()).also { it.start() }
    }

    fun stop() {
        stopped = true
        attempt += 1
        stopRecording()
    }

    fun background() {
        attempt += 1
        stopRecording()
    }

    fun foreground() {
        if (run == null) restart()
    }

    private fun restart(retry: Int = 0) {
        if (retry == 0) attempt += 1
        val current = attempt
        if (stopped || run != null) return
        try {
            start()
        } catch (error: Exception) {
            if (retry >= RESTART_RETRIES) {
                return fail("Listening stopped: ${error.message}")
            }
            main.postDelayed({ if (attempt == current) restart(retry + 1) }, RESTART_WAIT_MS)
        }
    }

    private fun fail(message: String) {
        stop()
        failed(message)
    }

    private fun stopRecording() {
        val run = run ?: return
        this.run = null
        run.finish()
    }

    /** A started recording; the unprocessed source that fails falls back to the other. */
    private fun record(): AudioRecord {
        val unprocessed = (context.getSystemService(Context.AUDIO_SERVICE) as AudioManager)
            .getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true"
        if (unprocessed) {
            runCatching { record(MediaRecorder.AudioSource.UNPROCESSED) }.onSuccess { return it }
        }
        return record(MediaRecorder.AudioSource.VOICE_RECOGNITION)
    }

    /** The caller has checked `RECORD_AUDIO`. */
    @SuppressLint("MissingPermission")
    private fun record(source: Int): AudioRecord {
        val least = AudioRecord.getMinBufferSize(SAMPLE_RATE, CHANNEL, ENCODING)
        if (least <= 0) throw IllegalStateException("No microphone input")
        val record = AudioRecord(source, SAMPLE_RATE, CHANNEL, ENCODING, max(least, CHUNK * 2 * 2))
        try {
            check(record.state == AudioRecord.STATE_INITIALIZED) { "No microphone input" }
            record.startRecording()
            check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                "The microphone is in use"
            }
        } catch (error: Exception) {
            record.release()
            throw error
        }
        return record
    }

    /** One recording, read on its own thread. */
    private inner class Run(private val record: AudioRecord) : Thread("forge_night_capture.listen") {
        @Volatile private var live = true

        override fun run() {
            val buffer = ShortArray(CHUNK)
            var sum = 0.0
            var heard = 0
            while (live) {
                val count = record.read(buffer, 0, buffer.size)
                if (count < 0) {
                    if (live) post { fail("Listening stopped: read error $count") }
                    return
                }
                for (i in 0 until count) {
                    val sample = buffer[i] / FULL_SCALE
                    sum += sample * sample
                }
                heard += count
                if (heard < FRAMES) continue
                val level = decibels(sum / heard)
                sum = 0.0
                heard = 0
                post { emit(level) }
            }
        }

        /** Runs [act] on the main thread unless this recording was replaced or stopped. */
        private fun post(act: () -> Unit) {
            main.post { if (this@LiveListener.run === this) act() }
        }

        fun finish() {
            live = false
            record.stop()
            join()
            record.release()
        }
    }

    private companion object {
        const val SAMPLE_RATE = 44100
        const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
        const val FULL_SCALE = 32768.0

        /** Reads of about 0.1 s, as iOS's tap buffers. */
        const val CHUNK = SAMPLE_RATE / 10

        /** The least frames between two moments, 0.25 s, as on iOS. */
        const val FRAMES = SAMPLE_RATE / 4

        const val RESTART_RETRIES = 3
        const val RESTART_WAIT_MS = 500L
        const val SILENCE = -120.0

        fun decibels(meanSquare: Double): Double =
            if (meanSquare > 0) max(10 * log10(meanSquare), SILENCE) else SILENCE
    }
}
