package dev.mobileappforge.forge_alarm.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNull
import kotlin.test.assertTrue

/** Ported from iOS's AlarmRecordTests: both platforms move the record alike. */
class AlarmRecordTest {
    private val at = 1_800_000_000_000L
    private val look = AlarmLook("t", "z", "s", "c", "i")
    private val tone = AlarmTone("assets/tone.wav", 60_000)

    private fun s(seconds: Long) = seconds * 1000

    private fun record(snoozeLimit: Int? = null, snoozeUntil: Long? = null) =
        AlarmRecord(at, s(1800), s(540), snoozeLimit, snoozeUntil, look, tone)

    @Test
    fun ringSnoozeRingStop() {
        val r = record()
        assertEquals(at, r.nextRingAt)
        assertTrue(r.ring(at))
        assertEquals(AlarmPhase.ALERTING, r.phase)
        assertEquals(at, r.rangAt)
        assertNull(r.nextRingAt)
        assertFalse(r.ring(at + s(1)), "ringing already")
        assertTrue(r.snooze(at + s(30)))
        assertEquals(AlarmPhase.SNOOZED, r.phase)
        assertEquals(1, r.snoozes)
        assertEquals(at + s(570), r.ringsAgainAt)
        assertEquals(at + s(570), r.nextRingAt)
        assertFalse(r.snooze(at + s(40)), "snoozed already")
        assertTrue(r.ring(at + s(570)))
        assertEquals(at, r.rangAt, "rang at stays the first ring")
        assertNull(r.ringsAgainAt)
        assertTrue(r.stop())
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertFalse(r.stop())
        assertFalse(r.ring(at + s(600)), "a stopped alarm stays stopped")
        assertNull(r.nextRingAt)
    }

    @Test
    fun ringingEarlyMovesTheFireTime() {
        val r = record()
        r.ring(at - s(600))
        assertEquals(at - s(600), r.fireAt)
        assertEquals(at, r.at, "the set time stays")
        assertEquals(at - s(600), r.rangAt)
    }

    @Test
    fun ringNowBringsTheNextRingForward() {
        val r = record()
        assertTrue(r.ringNow(at - s(600)))
        assertEquals(at - s(600), r.nextRingAt)
        assertEquals(at, r.at, "the set time stays")
        assertFalse(r.ringNow(at - s(500)), "due already")
        assertEquals(Firing.RING, r.fire(at - s(599)))
        r.ring(at - s(599))
        assertFalse(r.ringNow(at - s(500)), "ringing")
        r.snooze(at - s(590))
        assertFalse(r.ringNow(at - s(500)), "snoozed")
        assertEquals(at - s(50), r.nextRingAt)
    }

    @Test
    fun snoozeLimit() {
        val r = record(snoozeLimit = 1)
        assertFalse(r.canSnooze(at), "not ringing")
        r.ring(at)
        assertTrue(r.canSnooze(at))
        r.snooze(at + s(10))
        r.ring(at + s(550))
        assertFalse(r.canSnooze(at + s(550)))
        assertFalse(r.snooze(at + s(560)))
        assertEquals(AlarmPhase.ALERTING, r.phase)
    }

    @Test
    fun noSnoozeAllowed() {
        val r = record(snoozeLimit = 0)
        r.ring(at)
        assertFalse(r.canSnooze(at))
    }

    @Test
    fun aSnoozeMustEndByTheDeadline() {
        val r = record(snoozeUntil = at + s(1000))
        r.ring(at)
        assertEquals(at + s(460), r.snoozeClosesAt)
        assertTrue(r.canSnooze(at + s(460)), "ends right at the deadline")
        assertFalse(r.canSnooze(at + s(461)))
        assertFalse(r.snooze(at + s(461)), "refused past it")
        assertEquals(AlarmPhase.ALERTING, r.phase, "rings on")
        assertEquals(false, r.channelMap(at + s(461))["canSnooze"])
        assertEquals(true, r.channelMap(at)["canSnooze"])
        assertEquals(1_800_001_000_000L, r.channelMap(at)["snoozeUntil"])
        assertTrue(r.snooze(at + s(100)))
        assertNull(r.snoozeClosesAt, "not ringing")
    }

    @Test
    fun theDeadlineAndTheLimitBothHold() {
        val r = record(snoozeLimit = 1, snoozeUntil = at + s(3600))
        r.ring(at)
        r.snooze(at)
        r.ring(at + s(540))
        assertFalse(r.canSnooze(at + s(540)), "the limit")
    }

    @Test
    fun noDeadlineNeverCloses() {
        val r = record()
        r.ring(at)
        assertNull(r.snoozeClosesAt)
        assertTrue(r.canSnooze(at + s(86400)))
    }

    @Test
    fun stopWhileSnoozed() {
        val r = record()
        r.ring(at)
        r.snooze(at)
        assertTrue(r.stop())
        assertEquals(AlarmPhase.STOPPED, r.phase)
    }

    @Test
    fun aScheduledAlarmIsNotStopped() {
        val r = record()
        assertFalse(r.stop())
        assertEquals(AlarmPhase.SCHEDULED, r.phase)
    }

    @Test
    fun catchUpKeepsAnAlarmStillAhead() {
        val r = record()
        assertFalse(r.catchUp(at - s(60)))
        assertEquals(AlarmPhase.SCHEDULED, r.phase)
    }

    @Test
    fun catchUpStopsAnAlarmDueLongWhileNoProcessRan() {
        val r = record()
        assertTrue(r.catchUp(at + AlarmRecord.LATE_LIMIT + 1))
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertNull(r.rangAt, "it never rang")
    }

    @Test
    fun catchUpStopsARingingAlarm() {
        val r = record()
        r.ring(at)
        assertTrue(r.catchUp(at + s(60)))
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertEquals(at, r.rangAt)
    }

    @Test
    fun catchUpOfASnooze() {
        val r = record()
        r.ring(at)
        r.snooze(at)
        assertFalse(r.catchUp(at + s(60)), "rings again later")
        assertFalse(r.catchUp(at + s(600)), "within the late limit")
        assertTrue(r.catchUp(at + s(540) + AlarmRecord.LATE_LIMIT + 1))
        assertEquals(AlarmPhase.STOPPED, r.phase)
    }

    @Test
    fun aProcessStartedALittleLateStillRings() {
        val r = record()
        assertFalse(r.catchUp(at + s(10)))
        assertEquals(AlarmPhase.SCHEDULED, r.phase)
        assertEquals(Firing.RING, r.fire(at + s(10)))
    }

    @Test
    fun startAndFiringShareTheLateLimit() {
        for (late in listOf(0, s(10), AlarmRecord.LATE_LIMIT, AlarmRecord.LATE_LIMIT + 1)) {
            val started = record()
            val fired = record()
            assertEquals(started.catchUp(at + late), fired.fire(at + late) == Firing.MISSED)
        }
    }

    @Test
    fun fireWaitsMissesOrRings() {
        val r = record()
        assertEquals(Firing.WAIT, r.fire(at - s(5)), "the clock was set back")
        assertEquals(AlarmPhase.SCHEDULED, r.phase)
        assertEquals(Firing.RING, r.fire(at + AlarmRecord.LATE_LIMIT))
        assertEquals(AlarmPhase.SCHEDULED, r.phase, "ringing is the caller's")
        assertEquals(Firing.MISSED, r.fire(at + AlarmRecord.LATE_LIMIT + 1))
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertEquals(Firing.NONE, r.fire(at + s(9999)))
    }

    @Test
    fun fireOfASnooze() {
        val r = record()
        r.ring(at)
        assertEquals(Firing.NONE, r.fire(at + s(30)), "ringing")
        r.snooze(at)
        assertEquals(Firing.WAIT, r.fire(at + s(500)))
        assertEquals(Firing.RING, r.fire(at + s(541)))
    }

    @Test
    fun aRingWithinTheLateLimitIsNotMissed() {
        val r = record()
        assertFalse(r.miss(at + AlarmRecord.LATE_LIMIT))
        assertEquals(AlarmPhase.SCHEDULED, r.phase)
    }

    @Test
    fun aLateRingIsMissed() {
        val r = record()
        assertTrue(r.miss(at + AlarmRecord.LATE_LIMIT + 1))
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertNull(r.rangAt, "it never rang")
        assertFalse(r.ring(at + s(600)), "a missed alarm stays stopped")
    }

    @Test
    fun aLateSnoozeIsMissedAndKeepsItsFirstRing() {
        val r = record()
        r.ring(at)
        r.snooze(at)
        assertFalse(r.miss(at + s(540 + 60)))
        assertTrue(r.miss(at + s(540 + 3600)))
        assertEquals(AlarmPhase.STOPPED, r.phase)
        assertEquals(at, r.rangAt)
    }

    @Test
    fun onlyANextRingIsMissed() {
        val r = record()
        assertFalse(r.miss(at - s(600)), "not due")
        r.ring(at)
        assertFalse(r.miss(at + s(3600)), "ringing")
        assertEquals(AlarmPhase.ALERTING, r.phase)
    }

    @Test
    fun rampRisesEvenlyInDecibels() {
        assertEquals(AlarmTone.FLOOR, tone.volume(0), 1e-6f)
        assertEquals(0.1f, tone.volume(s(30)), 1e-4f)
        assertEquals(1f, tone.volume(s(60)))
        assertEquals(1f, tone.volume(s(600)))
        assertEquals(AlarmTone.FLOOR, tone.volume(-s(5)), 1e-6f)
        assertEquals(1f, AlarmTone("a", 0).volume(0), "no ramp is full at once")
    }

    @Test
    fun channelMap() {
        val r = record(snoozeLimit = 3)
        r.ring(at + s(1))
        r.snooze(at + s(2))
        val map = r.channelMap(at + s(2))
        assertEquals("snoozed", map["state"])
        assertEquals(1_800_000_000_000L, map["at"])
        assertEquals(1_800_000L, map["window"])
        assertEquals(1_800_000_001_000L, map["rangAt"])
        assertEquals(1, map["snoozes"])
        assertEquals(false, map["canSnooze"])
        assertEquals(1_800_000_542_000L, map["ringsAgainAt"])
        assertEquals(540_000L, map["snooze"])
    }

    @Test
    fun aPlainTimeHasNoWindow() {
        val r = AlarmRecord(at, null, s(300), null, null, look, tone)
        assertNull(r.channelMap(at)["window"])
        assertNull(r.channelMap(at)["rangAt"])
        assertNull(r.channelMap(at)["snoozeUntil"])
    }

    @Test
    fun roundTripsThroughAMap() {
        val r = record(snoozeLimit = 2, snoozeUntil = at + s(3600))
        r.ring(at)
        r.snooze(at + s(5))
        assertEquals(r, AlarmRecord.fromMap(r.toMap()))
        val plain = AlarmRecord(at, null, s(300), null, null, look, tone)
        assertEquals(plain, AlarmRecord.fromMap(plain.toMap()))
    }

    @Test
    fun readsNumbersOfAnyWidth() {
        // JSON hands back small numbers as Int and large ones as Long.
        val map = record().toMap().mapValues { (_, v) -> if (v is Long && v < Int.MAX_VALUE) v.toInt() else v }
        assertEquals(record(), AlarmRecord.fromMap(map))
    }

    @Test
    fun aDamagedRecordReadsAsNone() {
        assertNull(AlarmRecord.fromMap(record().toMap() - "phase"))
        assertNull(AlarmRecord.fromMap(record().toMap() + ("phase" to "ringing")))
        assertNull(AlarmRecord.fromMap(record().toMap() + ("at" to "soon")))
    }
}
