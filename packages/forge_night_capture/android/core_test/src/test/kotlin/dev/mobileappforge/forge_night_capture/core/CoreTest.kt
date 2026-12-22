package dev.mobileappforge.forge_night_capture.core

import java.util.Date
import java.util.TimeZone
import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue

// Ported from iOS's CoreTests and CaptureTests.

class NoiseFloorTest {
    @Test
    fun isMinus60UntilTenEpochs() {
        val floor = NoiseFloor()
        for (level in -58..-50) floor.add(level.toDouble())
        assertEquals(-60.0, floor.value)
    }

    @Test
    fun tenEpochsTakeTheLowest() {
        val floor = NoiseFloor()
        for (level in -49..-40) floor.add(level.toDouble())
        assertEquals(-49.0, floor.value)
    }

    @Test
    fun twentyEpochsTakeTheSecondLowest() {
        val floor = NoiseFloor()
        for (level in -59..-40) floor.add(level.toDouble())
        assertEquals(-58.0, floor.value)
    }

    @Test
    fun keepsOnlyTheLastTwenty() {
        val floor = NoiseFloor()
        floor.add(-100.0)
        floor.add(-90.0)
        repeat(19) { floor.add(-30.0) }
        // -100 is out of the window; -90 is the lowest and ceil(20 / 10) = 2.
        assertEquals(-30.0, floor.value)
    }
}

class EpochBuilderTest {
    @Test
    fun marksEveryEpochTheAppPlayedIn() {
        val builder = EpochBuilder()
        assertEquals(false, builder.take(0).playing)
        builder.playing = true
        builder.playing = false
        assertEquals(true, builder.take(1).playing)
        assertEquals(false, builder.take(2).playing)
        builder.playing = true
        builder.discard()
        assertEquals(true, builder.take(4).playing)
    }
}

class NightLogTest {
    private val istanbul = TimeZone.getTimeZone("GMT+03:00")

    // 2026-12-05 23:12:04.120 at +03:00.
    private val startedAt = Date(1_796_501_524_120L)

    @Test
    fun startLine() {
        assertEquals(
            """{"type":"start","version":1,"startedAt":"2026-12-05T23:12:04.120+03:00","epochSeconds":30,"platform":"android","device":"Google Pixel 8","battery":0.83,"charging":true}""" + "\n",
            NightLog.start(startedAt, istanbul, "Google Pixel 8", 0.8299999833, true),
        )
    }

    @Test
    fun utcKeepsItsOffset() {
        assertTrue(
            NightLog.start(startedAt, TimeZone.getTimeZone("UTC"), "x", null, null)
                .contains(""""startedAt":"2026-12-05T20:12:04.120+00:00""""),
        )
    }

    @Test
    fun unknownBattery() {
        assertTrue(NightLog.start(startedAt, device = "x", battery = null, charging = null).endsWith(""""battery":null,"charging":null}""" + "\n"))
    }

    @Test
    fun epochLine() {
        assertEquals(
            """{"type":"epoch","i":0,"activity":0.0123,"moves":0,"levelMean":-62.4,"levelPeak":-48.1}""" + "\n",
            Epoch(0, 0.01234, 0, -62.44, -48.06).line,
        )
        assertEquals(
            """{"type":"epoch","i":1,"activity":0.0,"moves":0,"levelMean":-40.0,"levelPeak":-30.0,"playing":true}""" + "\n",
            Epoch(1, 0.0, 0, -40.0, -30.0, playing = true).line,
        )
    }

    @Test
    fun gapLine() {
        assertEquals("""{"type":"gap","fromI":120,"toI":131,"reason":"interruption"}""" + "\n", NightLog.gap(120, 131))
    }

    @Test
    fun eventLines() {
        assertEquals(
            """{"type":"event","at":1234.5,"seconds":11.0,"kind":"snoring","label":"snoring","confidence":0.83,"peak":-31.2,"clip":"night-20261205-231204-s0003.m4a","model":"apple-sound-v1"}""" + "\n",
            NightLog.event(
                SoundEvent(SoundKind.SNORING, 1234.52, 11.0, "snoring", 0.834, -31.21, "apple-sound-v1", false),
                "night-20261205-231204-s0003.m4a",
            ),
        )
        assertEquals(
            """{"type":"event","at":3.0,"seconds":1.0,"kind":"noise","label":null,"confidence":null,"peak":-20.0,"clip":null,"model":"m2"}""" + "\n",
            NightLog.event(SoundEvent(SoundKind.NOISE, 3.0, 1.0, null, null, -20.0, "m2", false), null),
        )
        assertEquals(
            """{"type":"event","at":3.0,"seconds":1.0,"kind":"noise","label":null,"confidence":null,"peak":-20.0,"clip":"s1.m4a","model":"m2","unclassified":true}""" + "\n",
            NightLog.event(SoundEvent(SoundKind.NOISE, 3.0, 1.0, null, null, -20.0, "m2", true), "s1.m4a"),
        )
    }

    @Test
    fun soundLine() {
        assertEquals(
            """{"type":"sound","at":1229.5,"seconds":6.2,"peak":-31.2,"file":"night-20261205-231204-s0001.m4a"}""" + "\n",
            NightLog.sound(SoundSegment(1229.54, 6.21, -31.24), "night-20261205-231204-s0001.m4a"),
        )
    }

    @Test
    fun stopLine() {
        assertEquals(
            """{"type":"stop","i":960,"reason":"stopped","offset":"+03:00","battery":0.61,"charging":false}""" + "\n",
            NightLog.stop(960, NightLog.EndReason.STOPPED, startedAt, istanbul, 0.61, false),
        )
        assertTrue(
            NightLog.stop(0, NightLog.EndReason.LIMIT, startedAt, TimeZone.getTimeZone("GMT-04:30"), null, null)
                .contains(""""offset":"-04:30""""),
        )
    }

    @Test
    fun endLine() {
        assertEquals(
            """{"type":"end","i":960,"reason":"limit","offset":"+03:00","battery":null,"charging":true}""" + "\n",
            NightLog.end(960, "limit", "+03:00", null, true),
        )
    }

    @Test
    fun names() {
        val base = NightLog.baseName(startedAt, istanbul)
        assertEquals("night-20261205-231204", base)
        assertEquals("night-20261205-231204.jsonl", NightLog.logName(base))
        assertEquals("night-20261205-231204-s0003.m4a", NightLog.segmentName(base, 3))
        assertEquals("night-20261205-231204-s2000.m4a", NightLog.segmentName(base, 2000))
    }

    @Test
    fun stringsAreEscaped() {
        assertEquals("\"a\\\"b\\\\c\\u0001\"", NightLog.string("a\"b\\c\u0001"))
    }

    @Test
    fun numbersAsSwiftPrintsThem() {
        assertEquals("0.0", NightLog.number(-0.00001, 4))
        assertEquals("0.0001", NightLog.number(0.0001, 4))
        assertEquals("62.0", NightLog.number(62.0, 1))
        assertEquals("-120.0", NightLog.number(-120.0, 1))
        assertEquals("1234567.8", NightLog.number(1234567.84, 1))
        // Half away from zero, as Swift's rounded().
        assertEquals("-0.3", NightLog.number(-0.25, 1))
        assertEquals("0.3", NightLog.number(0.25, 1))
    }

    @Test
    fun limitIsFourteenHours() {
        assertEquals(1680, NightLog.LIMIT_EPOCHS)
        assertEquals(1, Epoch.index(59.9))
        assertEquals(2, Epoch.index(60.0))
    }
}

class AudioRingTest {
    @Test
    fun keepsTheLastSamplesInOrder() {
        val ring = AudioRing(4)
        ring.append(floatArrayOf(1f, 2f, 3f))
        assertContentEquals(floatArrayOf(1f, 2f, 3f), ring.samples)
        ring.append(floatArrayOf(4f, 5f, 6f))
        assertContentEquals(floatArrayOf(3f, 4f, 5f, 6f), ring.samples)
        ring.append(floatArrayOf(7f, 8f, 9f, 10f, 11f))
        assertContentEquals(floatArrayOf(8f, 9f, 10f, 11f), ring.samples)
        assertEquals(4, ring.count)
    }

    @Test
    fun appendsPartOfABuffer() {
        val ring = AudioRing(4)
        ring.append(floatArrayOf(1f, 2f, 3f, 4f, 5f), from = 1, count = 2)
        assertContentEquals(floatArrayOf(2f, 3f), ring.samples)
    }
}

class SoundKindTest {
    @Test
    fun theMostConfidentKeptLabel() {
        val heard = SoundKind.recognised(mapOf("snoring" to 0.7, "speech" to 0.9, "dog" to 0.99))
        assertEquals(SoundKind.SPEECH, heard?.kind)
        assertEquals("speech", heard?.label)
        assertEquals(0.9, heard?.confidence)
        assertEquals(SoundKind.SPEECH, SoundKind.recognised(mapOf("whispering" to 0.6))?.kind)
    }

    @Test
    fun nothingBelowTheThreshold() {
        assertNull(SoundKind.recognised(mapOf("snoring" to 0.59, "dog" to 0.99)))
        assertNull(SoundKind.recognised(emptyMap()))
    }
}

class EpochLedgerTest {
    @Test
    fun countsEveryEpochWithoutPauses() {
        val ledger = EpochLedger()
        assertTrue(ledger.counts(0))
        assertEquals(null to 7, ledger.end(7))
    }

    @Test
    fun aPauseLeavesAGapToTheNextEpoch() {
        val ledger = EpochLedger()
        ledger.pause(120)
        assertEquals(false, ledger.counts(120))
        assertEquals(Gap(120, 131), ledger.resume(130))
        // Epoch 130 resumed partway: not counted; 131 is.
        assertEquals(false, ledger.counts(130))
        assertTrue(ledger.counts(131))
    }

    @Test
    fun twoPausesInOneEpochNeverRepeatAnIndex() {
        val ledger = EpochLedger()
        ledger.pause(5)
        assertEquals(Gap(5, 6), ledger.resume(5))
        ledger.pause(5)
        assertNull(ledger.resume(5))
        ledger.pause(5)
        assertEquals(Gap(6, 7), ledger.resume(6))
        assertTrue(ledger.counts(7))
    }

    @Test
    fun aSecondPauseKeepsTheFirstStart() {
        val ledger = EpochLedger()
        ledger.pause(3)
        ledger.pause(9)
        assertEquals(3, ledger.resume(9)?.fromI)
    }

    @Test
    fun endingWhilePausedClosesTheGap() {
        val ledger = EpochLedger()
        ledger.pause(10)
        assertEquals(Gap(10, 14) to 14, ledger.end(14))
    }

    @Test
    fun endingWhilePausedInTheResumedEpoch() {
        val ledger = EpochLedger()
        ledger.pause(4)
        ledger.resume(4)
        ledger.pause(4)
        assertEquals(null to 5, ledger.end(4))
    }

    @Test
    fun endingRightAfterAResume() {
        val ledger = EpochLedger()
        ledger.pause(4)
        ledger.resume(4)
        assertEquals(5, ledger.end(4).second)
    }
}

class DecimatorTest {
    private val ms = 1_000_000L

    private fun kept(periodMs: Long, seconds: Int): Int {
        val decimator = Decimator()
        return (0 until (seconds * 1000 / periodMs).toInt()).count { decimator.keep(1_000 * ms + it * periodMs * ms) }
    }

    @Test
    fun aFasterSensorAveragesTwentyFiveASecond() {
        assertEquals(250, kept(20, 10))
        assertTrue(kept(33, 10) in 249..251)
        assertTrue(kept(10, 10) in 249..251)
    }

    @Test
    fun aSlowerSensorKeepsEverySample() {
        assertEquals(200, kept(50, 10))
    }

    @Test
    fun aStallStartsAgain() {
        val decimator = Decimator()
        assertTrue(decimator.keep(0))
        assertTrue(decimator.keep(5_000 * ms))
        assertEquals(false, decimator.keep(5_020 * ms))
        assertTrue(decimator.keep(5_040 * ms))
    }
}

class JsonTest {
    @Test
    fun readsTheLogsValues() {
        assertEquals(
            mapOf("a" to 1L, "b" to -2.5, "c" to "x\"\n\u0001", "d" to null, "e" to true, "f" to listOf(1L, listOf(2.0e-3))),
            Json.parse("""{"a":1,"b":-2.5,"c":"x\"\n\u0001","d":null,"e":true,"f":[1,[2.0e-3]]}"""),
        )
    }

    @Test
    fun aCutLineIsNoObject() {
        assertNull(Json.objectOrNull("""{"type":"epoch","i":3,"act"""))
        assertNull(Json.objectOrNull("""{"a":1} x"""))
    }
}
