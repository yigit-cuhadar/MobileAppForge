package dev.mobileappforge.forge_alarm.core

import kotlin.math.pow

/** Where the one alarm stands, as Dart's `AlarmState` names it. */
enum class AlarmPhase(val channelName: String) {
    SCHEDULED("scheduled"),
    ALERTING("alerting"),
    SNOOZED("snoozed"),
    STOPPED("stopped"),
}

/**
 * The ringing notification's texts, as the app passed them, the name of its
 * notification channel in the system's settings, and the drawable resource
 * name of its small icon.
 */
data class AlarmLook(val title: String, val snooze: String, val stop: String, val channel: String, val icon: String)

/**
 * The tone the alarm loops: a Flutter asset of the app, and how long its
 * volume takes to rise from near silence to full, in milliseconds.
 */
data class AlarmTone(val asset: String, val ramp: Long) {
    /**
     * The player's volume [elapsed] milliseconds into ringing. It rises
     * evenly in decibels, which the ear hears as even, from [FLOOR] to 1.
     */
    fun volume(elapsed: Long): Float {
        if (ramp <= 0 || elapsed >= ramp) return 1f
        return FLOOR * (1 / FLOOR).pow(maxOf(0L, elapsed).toFloat() / ramp)
    }

    companion object {
        /** The volume from which the ramp starts: -40 dB. */
        const val FLOOR = 0.01f
    }
}

/** What the alarm's next ring does when it comes at a time. */
enum class Firing {
    /** No next ring. */
    NONE,

    /** Not due: the wall clock was set back since arming. Arm again. */
    WAIT,

    /**
     * Due more than [AlarmRecord.LATE_LIMIT] ago, as when no process ran
     * past it: now stopped without sounding.
     */
    MISSED,

    /** Ring now. */
    RING,
}

/**
 * The one alarm, kept across processes: what the app set and what happened
 * to it. Times are milliseconds since the epoch, lengths milliseconds. A
 * port of iOS's `AlarmCore.AlarmRecord`: both platforms move it alike.
 */
data class AlarmRecord(
    /** The set time. */
    val at: Long,
    /** The wake window, kept for the app; null for a plain time. */
    val window: Long?,
    val snooze: Long,
    /** Snoozes allowed before only Stop is offered; null for no limit. */
    val snoozeLimit: Int?,
    /** The latest a snoozed ring may come; null for none. */
    val snoozeUntil: Long?,
    val look: AlarmLook,
    val tone: AlarmTone,
    /** When it rings by itself: [at], or earlier once rung now. */
    var fireAt: Long = at,
    var phase: AlarmPhase = AlarmPhase.SCHEDULED,
    /** When it first rang. */
    var rangAt: Long? = null,
    var snoozes: Int = 0,
    /** When it was last snoozed. */
    var snoozedAt: Long? = null,
) {
    /**
     * Whether it rings at [now] and may still be snoozed: under the snooze
     * limit, and the snooze would end by [snoozeUntil].
     */
    fun canSnooze(now: Long): Boolean {
        if (phase != AlarmPhase.ALERTING) return false
        if (snoozeLimit != null && snoozes >= snoozeLimit) return false
        return snoozeUntil == null || now + snooze <= snoozeUntil
    }

    /**
     * When [snoozeUntil] ends snoozing while it rings: the notification
     * then offers Stop only. Null without a deadline or when not ringing.
     */
    val snoozeClosesAt: Long?
        get() = if (phase == AlarmPhase.ALERTING && snoozeUntil != null) snoozeUntil - snooze else null

    /** When the snoozed alarm rings again; null unless snoozed. */
    val ringsAgainAt: Long?
        get() = if (phase == AlarmPhase.SNOOZED) snoozedAt?.plus(snooze) else null

    /** When it next rings by itself; null while ringing or stopped. */
    val nextRingAt: Long?
        get() = when (phase) {
            AlarmPhase.SCHEDULED -> fireAt
            AlarmPhase.SNOOZED -> ringsAgainAt
            AlarmPhase.ALERTING, AlarmPhase.STOPPED -> null
        }

    /**
     * Brings a set alarm's ring forward to [now], for smart wake; one
     * ringing, snoozed or stopped is left as it is. Whether it changed.
     */
    fun ringNow(now: Long): Boolean {
        if (phase != AlarmPhase.SCHEDULED || fireAt <= now) return false
        fireAt = now
        return true
    }

    /** Rings at [now], set or snoozed; whether it changed. */
    fun ring(now: Long): Boolean {
        if (phase != AlarmPhase.SCHEDULED && phase != AlarmPhase.SNOOZED) return false
        if (phase == AlarmPhase.SCHEDULED) fireAt = minOf(fireAt, now)
        rangAt = rangAt ?: now
        phase = AlarmPhase.ALERTING
        return true
    }

    /** Snoozes the ringing alarm at [now] unless it may not; whether it changed. */
    fun snooze(now: Long): Boolean {
        if (!canSnooze(now)) return false
        snoozes += 1
        snoozedAt = now
        phase = AlarmPhase.SNOOZED
        return true
    }

    /** Stops it, ringing or snoozed; whether it changed. */
    fun stop(): Boolean {
        if (phase != AlarmPhase.ALERTING && phase != AlarmPhase.SNOOZED) return false
        phase = AlarmPhase.STOPPED
        return true
    }

    /**
     * Misses a next ring due more than [LATE_LIMIT] before [now]: it is
     * stopped without sounding, so [rangAt] stays as it was (null when it
     * never rang). Whether it changed.
     */
    fun miss(now: Long): Boolean {
        val next = nextRingAt ?: return false
        if (now - next <= LATE_LIMIT) return false
        phase = AlarmPhase.STOPPED
        return true
    }

    /**
     * At a process's start the process that would ring it is a new one: an
     * alarm that was ringing is stopped and keeps its [rangAt]; one whose
     * next ring came due more than [LATE_LIMIT] ago is missed. Whether it
     * changed.
     */
    fun catchUp(now: Long): Boolean = if (phase == AlarmPhase.ALERTING) stop() else miss(now)

    /** The next ring came at [now]: waits, misses (and stops) or rings. */
    fun fire(now: Long): Firing {
        val due = nextRingAt ?: return Firing.NONE
        if (due > now) return Firing.WAIT
        return if (miss(now)) Firing.MISSED else Firing.RING
    }

    /** The record at [now] for Dart's `AlarmStatus`. */
    fun channelMap(now: Long): Map<String, Any> = buildMap {
        put("state", phase.channelName)
        put("at", at)
        put("snoozes", snoozes)
        put("canSnooze", canSnooze(now))
        put("snooze", snooze)
        window?.let { put("window", it) }
        rangAt?.let { put("rangAt", it) }
        ringsAgainAt?.let { put("ringsAgainAt", it) }
        snoozeUntil?.let { put("snoozeUntil", it) }
    }

    /** The record as plain values, to save; read back by [fromMap]. */
    fun toMap(): Map<String, Any> = buildMap {
        put("at", at)
        window?.let { put("window", it) }
        put("snooze", snooze)
        snoozeLimit?.let { put("snoozeLimit", it) }
        snoozeUntil?.let { put("snoozeUntil", it) }
        put("title", look.title)
        put("snoozeLabel", look.snooze)
        put("stopLabel", look.stop)
        put("channel", look.channel)
        put("icon", look.icon)
        put("tone", tone.asset)
        put("ramp", tone.ramp)
        put("fireAt", fireAt)
        put("phase", phase.channelName)
        rangAt?.let { put("rangAt", it) }
        put("snoozes", snoozes)
        snoozedAt?.let { put("snoozedAt", it) }
    }

    companion object {
        /**
         * How late a ring may still sound, in milliseconds: one later than
         * that ends stopped without sounding.
         */
        const val LATE_LIMIT = 120_000L

        /** Dart's `AlarmStatus` with no alarm. */
        val noneChannelMap: Map<String, Any> = mapOf("state" to "none", "snoozes" to 0, "canSnooze" to false)

        /**
         * The record [toMap] saved, its numbers as any [Number]; null when
         * a value is missing or of another type.
         */
        fun fromMap(map: Map<String, Any?>): AlarmRecord? {
            fun long(key: String) = (map[key] as? Number)?.toLong()
            fun string(key: String) = map[key] as? String
            return AlarmRecord(
                at = long("at") ?: return null,
                window = long("window"),
                snooze = long("snooze") ?: return null,
                snoozeLimit = long("snoozeLimit")?.toInt(),
                snoozeUntil = long("snoozeUntil"),
                look = AlarmLook(
                    string("title") ?: return null,
                    string("snoozeLabel") ?: return null,
                    string("stopLabel") ?: return null,
                    string("channel") ?: return null,
                    string("icon") ?: return null,
                ),
                tone = AlarmTone(string("tone") ?: return null, long("ramp") ?: return null),
                fireAt = long("fireAt") ?: return null,
                phase = AlarmPhase.entries.firstOrNull { it.channelName == string("phase") } ?: return null,
                rangAt = long("rangAt"),
                snoozes = long("snoozes")?.toInt() ?: return null,
                snoozedAt = long("snoozedAt"),
            )
        }
    }
}
