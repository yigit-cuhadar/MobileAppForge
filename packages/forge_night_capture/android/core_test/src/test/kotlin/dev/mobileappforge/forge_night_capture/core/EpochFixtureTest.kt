package dev.mobileappforge.forge_night_capture.core

import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The shared fixture `test/fixtures/epochs_v1.json`, which every
 * implementation of the package must match; as iOS's EpochFixtureTests.
 */
class EpochFixtureTest {
    @Test
    fun fixture() {
        val fixture = Json.parse(File(System.getProperty("fixtures"), "epochs_v1.json").readText()) as Map<*, *>
        assertEquals(NightLog.VERSION.toLong(), fixture["version"])
        val cases = fixture["cases"] as List<*>
        assertTrue(cases.isNotEmpty())
        for (case in cases.map { it as Map<*, *> }) {
            val builder = EpochBuilder()
            (case["epochs"] as List<*>).forEachIndexed { i, raw ->
                val epochCase = raw as Map<*, *>
                for (run in (epochCase["accel"] as List<*>).map { (it as List<*>).map { v -> (v as Number).toDouble() } }) {
                    repeat(run[0].toInt()) { builder.addAcceleration(run[1], run[2], run[3]) }
                }
                for (buffer in epochCase["audio"] as List<*>) {
                    val samples = (buffer as List<*>).map { (it as Number).toFloat() }.toFloatArray()
                    builder.addBuffer(Level.meanSquare(samples))
                }
                val epoch = builder.take(i)
                val expect = epochCase["expect"] as Map<*, *>
                val at = "${case["name"]}, epoch $i"
                fun printed(key: String, decimals: Int) = NightLog.number((expect[key] as Number).toDouble(), decimals)
                assertEquals(printed("activity", 4), NightLog.number(epoch.activity, 4), at)
                assertEquals((expect["moves"] as Number).toInt(), epoch.moves, at)
                assertEquals(printed("levelMean", 1), NightLog.number(epoch.levelMean, 1), at)
                assertEquals(printed("levelPeak", 1), NightLog.number(epoch.levelPeak, 1), at)
            }
        }
    }
}
