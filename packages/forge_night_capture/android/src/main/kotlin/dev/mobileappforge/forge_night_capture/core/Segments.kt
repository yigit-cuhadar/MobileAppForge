package dev.mobileappforge.forge_night_capture.core

import kotlin.math.max

/**
 * A stretch of loud audio cut during the night, as its `sound` line holds
 * it. Times are seconds from the session's start; [at] includes the
 * pre-roll.
 */
internal data class SoundSegment(val at: Double, val seconds: Double, val peak: Double)

/**
 * Cuts loud stretches from the buffers' levels, nothing else, as iOS's
 * `Segmenter`.
 *
 * - Loud: a buffer at least 15 dB above the noise floor.
 * - A segment opens after 0.2 s of loud audio, starting up to 1 s before
 *   that audio began (as much as the ring holds).
 * - It closes after 2 s without loud audio, or at 15 s; still loud at
 *   15 s, the next one opens at once.
 * - Muted (while the app plays a sound of its own, such as an alarm),
 *   nothing opens; unmuted, no pre-roll reaches back into the muted time.
 */
internal class Segmenter {
    sealed class Output {
        /**
         * Write the audio from [at] on: the ring's part up to the current
         * buffer's end, then every buffer until it closes.
         */
        data class Open(val at: Double) : Output()

        data class Close(val segment: SoundSegment) : Output()
    }

    private class Run(val start: Double, val peak: Double)

    private class Opened(val at: Double, var lastLoud: Double, var peak: Double)

    private var run: Run? = null
    private var open: Opened? = null
    private var muted = false

    /** Where the audio a pre-roll may take starts: the last unmute. */
    private var heardFrom = Double.NEGATIVE_INFINITY

    val isOpen: Boolean get() = open != null

    /**
     * One buffer, from [at] for [duration]; [buffered] is how many seconds
     * of audio the ring holds up to this buffer's end, this buffer included.
     */
    fun level(level: Double, floor: Double, at: Double, duration: Double, buffered: Double): List<Output> {
        if (muted) return emptyList()
        val now = at + duration
        val loud = level >= floor + LOUD_ABOVE
        val segment = open
        if (segment != null) {
            if (loud) {
                segment.lastLoud = now
                segment.peak = max(segment.peak, level)
            }
            if (now - segment.lastLoud >= QUIET_TO_CLOSE || now - segment.at >= LONGEST) {
                val out = mutableListOf(close(now))
                if (loud) {
                    open = Opened(now, now, level)
                    out += Output.Open(now)
                }
                return out
            }
            return emptyList()
        }
        if (!loud) {
            run = null
            return emptyList()
        }
        val start = run?.start ?: at
        val peak = max(run?.peak ?: level, level)
        run = Run(start, peak)
        if (now - start < OPEN_AFTER - 1e-9) return emptyList()
        run = null
        val from = maxOf(start - PRE_ROLL, now - buffered, heardFrom)
        open = Opened(from, now, peak)
        return listOf(Output.Open(from))
    }

    /** Closes the open segment at [at], as capture stops or pauses. */
    fun finish(at: Double): List<Output> {
        run = null
        if (open == null) return emptyList()
        return listOf(close(at))
    }

    /** Mutes or unmutes at [at]; muting closes the open segment there. */
    fun setMuted(muted: Boolean, at: Double): List<Output> {
        if (muted == this.muted) return emptyList()
        this.muted = muted
        if (muted) return finish(at)
        heardFrom = at
        return emptyList()
    }

    private fun close(end: Double): Output {
        val segment = open!!
        open = null
        return Output.Close(SoundSegment(segment.at, end - segment.at, segment.peak))
    }

    companion object {
        private const val LOUD_ABOVE = 15.0
        private const val OPEN_AFTER = 0.2
        private const val PRE_ROLL = 1.0
        private const val QUIET_TO_CLOSE = 2.0
        private const val LONGEST = 15.0

        /** A night's safety limit. */
        const val LIMIT = 2000
    }
}
