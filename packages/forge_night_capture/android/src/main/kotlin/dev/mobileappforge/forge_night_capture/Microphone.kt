package dev.mobileappforge.forge_night_capture

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.MediaRecorder
import kotlin.math.max

/**
 * Opens the microphone for the listening and the night alike: mono 16-bit
 * PCM, without the platform's processing where the device offers that and
 * it starts, else from the source tuned for speech recognition, which has
 * no automatic gain.
 */
internal object Microphone {
    const val FULL_SCALE = 32768f

    /** A started recording at [sampleRate] that reads [frames] at a time; throws when it cannot record. */
    fun record(context: Context, sampleRate: Int, frames: Int): AudioRecord {
        val unprocessed = (context.getSystemService(Context.AUDIO_SERVICE) as AudioManager)
            .getProperty(AudioManager.PROPERTY_SUPPORT_AUDIO_SOURCE_UNPROCESSED) == "true"
        if (unprocessed) {
            runCatching { record(MediaRecorder.AudioSource.UNPROCESSED, sampleRate, frames) }
                .onSuccess { return it }
        }
        return record(MediaRecorder.AudioSource.VOICE_RECOGNITION, sampleRate, frames)
    }

    /** The caller has checked `RECORD_AUDIO`. */
    @SuppressLint("MissingPermission")
    private fun record(source: Int, sampleRate: Int, frames: Int): AudioRecord {
        val least = AudioRecord.getMinBufferSize(sampleRate, CHANNEL, ENCODING)
        if (least <= 0) throw IllegalStateException("No microphone input")
        val record = AudioRecord(source, sampleRate, CHANNEL, ENCODING, max(least, frames * 2 * 2))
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

    private const val CHANNEL = AudioFormat.CHANNEL_IN_MONO
    private const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
}
