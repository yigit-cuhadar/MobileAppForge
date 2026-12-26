package dev.mobileappforge.forge_night_capture.core

import kotlin.math.floor
import kotlin.math.max

internal data class Epoch(
    val i: Int,
    val activity: Double,
    val moves: Int,
    val levelMean: Double,
    val levelPeak: Double,
    /** The app played a sound of its own in it, so its levels do not compare with the others'. */
    val playing: Boolean = false,
) {
    val line: String get() = NightLog.epoch(i, activity, moves, levelMean, levelPeak, playing)

    companion object {
        /** The index of the epoch running [elapsed] seconds after the start. */
        fun index(elapsed: Double) = floor(elapsed / NightLog.EPOCH_SECONDS).toInt()
    }
}

/** Collects one epoch's accelerometer samples and audio buffers. */
internal class EpochBuilder {
    private val motion = MotionCounter()
    private val levels = LevelAccumulator()
    private var played = false

    /** Whether the app plays a sound of its own; every epoch it did so in, however briefly, is marked. */
    var playing = false
        set(value) {
            field = value
            played = played || value
        }

    fun addAcceleration(x: Double, y: Double, z: Double) = motion.add(x, y, z)

    fun addBuffer(meanSquare: Double) = levels.add(meanSquare)

    /** Epoch [i] from what was added since the last take. */
    fun take(i: Int): Epoch {
        val (activity, moves) = motion.takeEpoch()
        val (mean, peak) = levels.takeEpoch()
        return Epoch(i, activity, moves, mean, peak, played).also { played = playing }
    }

    /** Drops what was added since the last take; the movement state carries on. */
    fun discard() {
        take(0)
    }
}

/** Epochs [fromI] to [toI] - 1 are missing. */
internal data class Gap(val fromI: Int, val toI: Int)

/**
 * Which epochs a session counts, and the gaps a pause leaves. `current`
 * is always the index of the epoch running now.
 */
internal class EpochLedger {
    /** Epochs before it are written or covered by a gap. */
    var firstCounted = 0
        private set
    private var gapFrom: Int? = null

    val paused: Boolean get() = gapFrom != null

    /** Whether epoch [i], just ended, is written. */
    fun counts(i: Int) = !paused && i >= firstCounted

    fun pause(current: Int) {
        if (gapFrom == null) gapFrom = max(current, firstCounted)
    }

    /** Capture goes on from the next epoch; the gap to write, if any epoch is missing. */
    fun resume(current: Int): Gap? {
        val from = gapFrom ?: return null
        gapFrom = null
        val to = max(current + 1, firstCounted)
        firstCounted = to
        return if (to > from) Gap(from, to) else null
    }

    /** At the end: a gap still open, and the `end` line's `i`. */
    fun end(current: Int): Pair<Gap?, Int> {
        val from = gapFrom ?: return null to max(current, firstCounted)
        val to = max(current, from)
        return (if (to > from) Gap(from, to) else null) to to
    }
}

/** The last [capacity] mono samples, oldest first; older ones are dropped as new ones come. */
internal class AudioRing(capacity: Int) {
    private val storage = FloatArray(capacity)
    private var next = 0
    private var filled = false

    fun append(samples: FloatArray, from: Int = 0, count: Int = samples.size - from) {
        if (storage.isEmpty()) return
        val skip = max(0, count - storage.size)
        for (k in from + skip until from + count) {
            storage[next] = samples[k]
            next += 1
            if (next == storage.size) {
                next = 0
                filled = true
            }
        }
    }

    val count: Int get() = if (filled) storage.size else next

    val samples: FloatArray
        get() = if (filled) {
            storage.copyOfRange(next, storage.size) + storage.copyOfRange(0, next)
        } else {
            storage.copyOfRange(0, next)
        }
}
