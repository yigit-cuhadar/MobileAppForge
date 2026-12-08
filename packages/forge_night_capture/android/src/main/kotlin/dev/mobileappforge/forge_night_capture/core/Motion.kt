package dev.mobileappforge.forge_night_capture.core

import kotlin.math.sqrt

/**
 * An epoch's movement from accelerometer samples (in g, at 25 Hz), as the
 * night log defines `activity` and `moves`. The high-pass state and the
 * quiet run carry across epochs; only the sums start again.
 */
internal class MotionCounter {
    private var previous: DoubleArray? = null
    private val filtered = DoubleArray(3)

    /**
     * Consecutive samples not above the threshold. It starts at 0, so the
     * first second of a session counts no move.
     */
    private var quietRun = 0
    private var activity = 0.0
    private var moves = 0

    fun add(x: Double, y: Double, z: Double) {
        val now = doubleArrayOf(x, y, z)
        previous?.let { p ->
            for (axis in 0..2) filtered[axis] = ALPHA * (filtered[axis] + now[axis] - p[axis])
        }
        previous = now
        val magnitude = sqrt(filtered[0] * filtered[0] + filtered[1] * filtered[1] + filtered[2] * filtered[2])
        activity += magnitude
        if (magnitude > MOVE_THRESHOLD) {
            if (quietRun >= QUIET_SAMPLES) moves += 1
            quietRun = 0
        } else {
            quietRun += 1
        }
    }

    /** The epoch's activity and moves; the next epoch starts from zero. */
    fun takeEpoch(): Pair<Double, Int> {
        val taken = activity to moves
        activity = 0.0
        moves = 0
        return taken
    }

    private companion object {
        const val ALPHA = 0.9
        const val MOVE_THRESHOLD = 0.015

        /** One second at 25 Hz. */
        const val QUIET_SAMPLES = 25
    }
}

/**
 * Keeps the night log's 25 Hz from a sensor that delivers at its own rate:
 * a sample is kept when it reaches the next 40 ms mark, so a faster sensor
 * averages 25 samples a second, and a slower one keeps every sample.
 * Times in nanoseconds, as the sensor's timestamps.
 */
internal class Decimator(private val periodNanos: Long = 40_000_000L) {
    private var due: Long? = null

    fun keep(timestamp: Long): Boolean {
        val next = due
        if (next != null && timestamp < next) return false
        // Behind by more than a period (a slow or paused sensor): start again from here.
        due = if (next == null || timestamp - next >= periodNanos) timestamp + periodNanos else next + periodNanos
        return true
    }
}
