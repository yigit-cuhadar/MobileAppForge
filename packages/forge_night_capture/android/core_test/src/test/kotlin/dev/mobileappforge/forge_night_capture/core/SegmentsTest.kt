package dev.mobileappforge.forge_night_capture.core

import kotlin.math.abs
import kotlin.math.round
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// Ported from iOS's SegmentsTests.

private fun open(at: Double) = Segmenter.Output.Open(at)

private fun close(at: Double, seconds: Double, peak: Double) = Segmenter.Output.Close(SoundSegment(at, seconds, peak))

/** Buffers of 0.1 s with the floor at -60: loud is -45 and above. */
class SegmenterTest {
    private val floor = -60.0
    private val loud = -40.0
    private val quiet = -50.0
    private var segmenter = Segmenter()
    private var t = 0.0

    @BeforeTest
    fun setUp() {
        segmenter = Segmenter()
        t = 10.0
    }

    /** Feeds [count] buffers at [level] from the current time, with 3 s in the ring. */
    private fun feed(level: Double, count: Int = 1): List<Segmenter.Output> {
        val out = mutableListOf<Segmenter.Output>()
        repeat(count) {
            out += segmenter.level(level, floor, t, 0.1, 3.0)
            t = round(t * 10 + 1) / 10
        }
        return out
    }

    /** Equal within floating error, as Swift's segments are compared by value. */
    private fun assertOutputs(expected: List<Segmenter.Output>, actual: List<Segmenter.Output>) {
        assertEquals(expected.size, actual.size, "$actual")
        expected.zip(actual).forEach { (e, a) ->
            when (e) {
                is Segmenter.Output.Open -> assertTrue(a is Segmenter.Output.Open && abs(a.at - e.at) < 1e-9, "$a")
                is Segmenter.Output.Close -> {
                    val s = (a as Segmenter.Output.Close).segment
                    assertTrue(abs(s.at - e.segment.at) < 1e-9 && abs(s.seconds - e.segment.seconds) < 1e-9 && s.peak == e.segment.peak, "$a")
                }
            }
        }
    }

    @Test
    fun loudIsFifteenDecibelsOverTheFloor() {
        assertOutputs(listOf(), feed(-45.1, 5))
        assertOutputs(listOf(open(10.5 - 1)), feed(-45.0, 2))
    }

    @Test
    fun opensAfterAFifthOfASecondWithASecondBefore() {
        assertOutputs(listOf(), feed(loud))
        assertOutputs(listOf(open(9.0)), feed(loud))
    }

    @Test
    fun aTenthOfASecondOpensNothing() {
        assertOutputs(listOf(), feed(loud))
        assertOutputs(listOf(), feed(quiet, 30))
        assertFalse(segmenter.isOpen)
    }

    @Test
    fun thePreRollIsWhatTheRingHolds() {
        assertOutputs(listOf(), segmenter.level(loud, floor, 0.0, 0.1, 0.1))
        assertOutputs(listOf(open(0.0)), segmenter.level(loud, floor, 0.1, 0.1, 0.2))
    }

    @Test
    fun aCoughClosesTwoSecondsAfterItsLastLoudBuffer() {
        feed(loud, 2)
        assertOutputs(listOf(), feed(quiet, 19))
        assertOutputs(listOf(close(9.0, 12.2 - 9, loud)), feed(quiet))
    }

    @Test
    fun aLoudBufferKeepsItOpen() {
        feed(loud, 2)
        feed(quiet, 15)
        assertOutputs(listOf(), feed(-30.0))
        assertOutputs(listOf(), feed(quiet, 19))
        val segment = (feed(quiet).first() as Segmenter.Output.Close).segment
        assertEquals(-30.0, segment.peak)
        assertEquals(13.8, segment.at + segment.seconds, 1e-9)
    }

    @Test
    fun stillLoudAtFifteenSecondsSplits() {
        feed(loud, 2)
        assertOutputs(listOf(), feed(loud, 137))
        assertOutputs(listOf(close(9.0, 15.0, loud), open(24.0)), feed(loud))
        assertOutputs(listOf(), feed(loud, 149))
        assertOutputs(listOf(close(24.0, 15.0, loud), open(39.0)), feed(loud))
    }

    @Test
    fun quietAtFifteenSecondsClosesWithoutASplit() {
        feed(loud, 2)
        feed(loud, 120)
        assertOutputs(listOf(), feed(quiet, 17))
        assertOutputs(listOf(close(9.0, 15.0, loud)), feed(quiet))
        assertFalse(segmenter.isOpen)
    }

    @Test
    fun finishClosesWhatIsOpen() {
        assertOutputs(listOf(), segmenter.finish(5.0))
        feed(loud, 2)
        assertOutputs(listOf(close(9.0, 2.0, loud)), segmenter.finish(11.0))
        assertFalse(segmenter.isOpen)
    }

    @Test
    fun mutingClosesTheOpenSegmentAndOpensNothing() {
        feed(loud, 2)
        assertOutputs(listOf(close(9.0, 1.5, loud)), segmenter.setMuted(true, 10.5))
        assertOutputs(listOf(), feed(loud, 200))
        assertFalse(segmenter.isOpen)
        assertOutputs(listOf(), segmenter.setMuted(true, t))
    }

    @Test
    fun unmutedThePreRollStartsAtTheUnmute() {
        assertOutputs(listOf(), segmenter.setMuted(true, 10.0))
        feed(loud, 10)
        assertOutputs(listOf(), segmenter.setMuted(false, 11.0))
        assertOutputs(listOf(), feed(loud))
        assertOutputs(listOf(open(11.0)), feed(loud))
    }

    @Test
    fun unmutingTwiceKeepsTheFirstUnmute() {
        segmenter.setMuted(true, 10.0)
        segmenter.setMuted(false, 10.5)
        assertOutputs(listOf(), segmenter.setMuted(false, 12.0))
        t = 12.0
        feed(loud)
        assertOutputs(listOf(open(11.0)), feed(loud))
    }
}

class MorningPassTest {
    private fun segment(at: Double, peak: Double = -30.0) = SoundSegment(at, 3.0, peak)

    @Test
    fun theBestKeptLabelOverSixtyPercent() {
        val event = MorningPass.event(segment(1.0), mapOf("speech" to 0.7, "whispering" to 0.8, "dog" to 0.99, "cough" to 0.2), "m")
        assertEquals(SoundKind.SPEECH, event.kind)
        assertEquals("whispering", event.label)
        assertEquals(0.8, event.confidence)
        assertEquals(-30.0, event.peak)
    }

    @Test
    fun underSixtyPercentIsNoise() {
        val event = MorningPass.event(segment(1.0), mapOf("snoring" to 0.59, "dog" to 0.9), "m")
        assertEquals(SoundKind.NOISE, event.kind)
        assertEquals(null, event.label)
        assertEquals(null, event.confidence)
        assertFalse(event.unclassified)
    }

    @Test
    fun aFailedFileIsUnclassifiedNoise() {
        val event = MorningPass.event(segment(1.0), null, "m")
        assertEquals(SoundKind.NOISE, event.kind)
        assertTrue(event.unclassified)
        assertFalse(MorningPass.event(segment(1.0), emptyMap(), "m").unclassified)
    }

    @Test
    fun pendingSoundsHaveNoEventYet() {
        val log = NightLog.sound(segment(10.04), "s1.m4a") +
            NightLog.sound(segment(20.0), "s2.m4a") +
            NightLog.event(MorningPass.event(segment(10.04), null, "m"), null)
        assertEquals(listOf("s2.m4a"), MorningPass.pending(log).map { it.file })
    }

    @Test
    fun everyEventKeepsItsClipWhenTheFileExists() {
        val classified = (0 until 3).map { i ->
            val seg = segment(i.toDouble(), -i.toDouble())
            MorningPass.Classified(
                MorningPass.Sound(seg, "s$i.m4a"),
                MorningPass.event(seg, if (i == 0) mapOf("snoring" to 0.9) else null, "m"),
                i != 1,
            )
        }
        val clips = MorningPass.lines(classified).trimEnd('\n').split('\n').map { (Json.parse(it) as Map<*, *>)["clip"] }
        assertEquals(listOf("s0.m4a", null, "s2.m4a"), clips)
    }

    @Test
    fun unkeptFilesOnlyOnceEverySoundHasItsEvent() {
        val sounds = NightLog.sound(segment(1.0), "s1.m4a") + NightLog.sound(segment(2.0), "s2.m4a")
        val first = NightLog.event(MorningPass.event(segment(1.0), null, "m"), "s1.m4a")
        assertEquals(emptyList(), MorningPass.unkept(sounds + first))
        val second = NightLog.event(MorningPass.event(segment(2.0), null, "m"), null)
        assertEquals(listOf("s2.m4a"), MorningPass.unkept(sounds + first + second))
    }

    @Test
    fun endComesFromTheStopLine() {
        val stop = NightLog.stop(12, NightLog.EndReason.LIMIT, java.util.Date(), java.util.TimeZone.getTimeZone("GMT+01:00"), 0.5, null)
        assertEquals(
            """{"type":"end","i":12,"reason":"limit","offset":"+01:00","battery":0.5,"charging":null}""" + "\n",
            MorningPass.end(stop),
        )
        assertEquals(null, MorningPass.end(""))
        assertEquals(null, MorningPass.end(stop + NightLog.end(12, "limit", "+01:00", null, null)))
    }

    @Test
    fun orphansAreThisLogsUnnamedSegments() {
        val log = NightLog.sound(segment(1.0), "night-a-s0001.m4a")
        assertEquals(
            listOf("night-a-s0002.m4a"),
            MorningPass.orphans(log, "night-a", listOf("night-a-s0001.m4a", "night-a-s0002.m4a", "night-b-s0001.m4a", "night-a.jsonl")),
        )
    }
}
