package dev.mobileappforge.forge_night_capture.core

import kotlin.math.log10
import kotlin.math.max

/** Sound levels in dBFS, as the night log defines `levelMean` and `levelPeak`. */
internal object Level {
    /** The level of silence, and the floor of every level. */
    const val SILENCE = -120.0

    fun meanSquare(samples: FloatArray, from: Int = 0, count: Int = samples.size - from): Double {
        if (count <= 0) return 0.0
        var sum = 0.0
        for (k in from until from + count) {
            val sample = samples[k].toDouble()
            sum += sample * sample
        }
        return sum / count
    }

    fun decibels(meanSquare: Double): Double =
        if (meanSquare > 0) max(10 * log10(meanSquare), SILENCE) else SILENCE
}

/** An epoch's audio buffers: the mean of their mean squares and the loudest one. */
internal class LevelAccumulator {
    private var sum = 0.0
    private var count = 0
    private var peak = 0.0

    fun add(meanSquare: Double) {
        sum += meanSquare
        count += 1
        peak = max(peak, meanSquare)
    }

    /** The epoch's mean and peak in dBFS (silence without buffers); the next epoch starts empty. */
    fun takeEpoch(): Pair<Double, Double> {
        val taken = if (count == 0) {
            Level.SILENCE to Level.SILENCE
        } else {
            Level.decibels(sum / count) to Level.decibels(peak)
        }
        sum = 0.0
        count = 0
        peak = 0.0
        return taken
    }
}

/**
 * The night's noise floor: the 10th percentile (nearest rank) of the last
 * 20 epochs' `levelMean`, those marked `playing` left out, or -60 dBFS
 * until 10 exist.
 */
internal class NoiseFloor {
    private val levels = ArrayDeque<Double>()

    fun add(levelMean: Double) {
        levels.addLast(levelMean)
        if (levels.size > WINDOW) levels.removeFirst()
    }

    val value: Double
        get() {
            if (levels.size < NEEDED) return INITIAL
            // Nearest rank: the ceil(n / 10)-th smallest.
            return levels.sorted()[(levels.size + 9) / 10 - 1]
        }

    private companion object {
        const val WINDOW = 20
        const val NEEDED = 10
        const val INITIAL = -60.0
    }
}
