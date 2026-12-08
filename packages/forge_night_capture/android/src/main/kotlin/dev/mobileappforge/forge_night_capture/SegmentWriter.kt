package dev.mobileappforge.forge_night_capture

import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaFormat
import android.media.MediaMuxer
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.roundToInt

/**
 * One segment file: mono samples at 16 kHz in (the night records at that
 * rate), mono AAC in an MPEG-4 file out, as iOS writes them. Used on the
 * session's thread only.
 */
internal class SegmentWriter(file: File, private val sampleRate: Int) {
    private val codec = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC)
    private val muxer: MediaMuxer
    private val info = MediaCodec.BufferInfo()
    private var track = -1
    private var written = 0L

    init {
        try {
            val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, 1).apply {
                setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
                setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
                setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, MAX_INPUT)
            }
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            muxer = MediaMuxer(file.path, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        } catch (error: Exception) {
            codec.release()
            throw error
        }
    }

    fun write(samples: FloatArray, from: Int = 0, count: Int = samples.size - from) {
        var at = from
        val end = from + count
        while (at < end) {
            val index = codec.dequeueInputBuffer(TIMEOUT_US)
            if (index < 0) {
                drain(false)
                continue
            }
            val buffer = codec.getInputBuffer(index)!!
            buffer.clear()
            val frames = minOf(end - at, buffer.remaining() / 2)
            val shorts = ByteBuffer.allocate(frames * 2).order(ByteOrder.LITTLE_ENDIAN)
            for (k in at until at + frames) {
                val sample = (samples[k] * Microphone.FULL_SCALE).roundToInt().coerceIn(-32768, 32767)
                shorts.putShort(sample.toShort())
            }
            buffer.put(shorts.array())
            codec.queueInputBuffer(index, 0, frames * 2, time(), 0)
            written += frames
            at += frames
            drain(false)
        }
    }

    /** Drains the encoder's last samples and closes the file. */
    fun close() {
        try {
            var index = codec.dequeueInputBuffer(TIMEOUT_US)
            while (index < 0) {
                drain(false)
                index = codec.dequeueInputBuffer(TIMEOUT_US)
            }
            codec.queueInputBuffer(index, 0, 0, time(), MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drain(true)
            if (track >= 0) muxer.stop()
        } finally {
            runCatching { codec.stop() }
            codec.release()
            muxer.release()
        }
    }

    private fun time() = written * 1_000_000L / sampleRate

    /** Moves the encoded frames to the file; [ending], until the encoder's end of stream. */
    private fun drain(ending: Boolean) {
        var idle = 0
        while (true) {
            val index = codec.dequeueOutputBuffer(info, if (ending) TIMEOUT_US else 0)
            when {
                // At the end, up to a second for an encoder that never says it is done.
                index == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!ending || ++idle > 100) return
                index == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                    track = muxer.addTrack(codec.outputFormat)
                    muxer.start()
                }
                index >= 0 -> {
                    val data = codec.getOutputBuffer(index)!!
                    val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                    if (!config && info.size > 0 && track >= 0) {
                        data.position(info.offset)
                        data.limit(info.offset + info.size)
                        muxer.writeSampleData(track, data, info)
                    }
                    codec.releaseOutputBuffer(index, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }
    }

    private companion object {
        /** About 8 KB a second. */
        const val BIT_RATE = 64_000
        const val MAX_INPUT = 16_384
        const val TIMEOUT_US = 10_000L
    }
}
