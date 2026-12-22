package dev.mobileappforge.forge_night_capture.core

import java.math.BigDecimal
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.pow

/**
 * Writes night log version 1, documented in forge_sleep's `NightLog`, as
 * iOS's `NightLog` does: one JSON object per line, keys in the documented
 * order. Activity is rounded to 4 decimals, levels and times to 1,
 * confidence and battery to 2. Only `platform` differs: `android`.
 */
internal object NightLog {
    const val VERSION = 1
    const val EPOCH_SECONDS = 30

    /** 14 hours. */
    const val LIMIT_EPOCHS = 14 * 3600 / EPOCH_SECONDS

    enum class EndReason(val raw: String) { STOPPED("stopped"), LIMIT("limit") }

    /** `night-<yyyyMMdd-HHmmss>` of the local start time. */
    fun baseName(startedAt: Date, timeZone: TimeZone = TimeZone.getDefault()): String =
        "night-" + format(startedAt, "yyyyMMdd-HHmmss", timeZone)

    fun logName(base: String) = "$base.jsonl"

    /** Segments count from 1. */
    fun segmentName(base: String, number: Int) = base + "-s" + number.toString().padStart(4, '0') + ".m4a"

    fun start(
        startedAt: Date,
        timeZone: TimeZone = TimeZone.getDefault(),
        device: String,
        battery: Double?,
        charging: Boolean?,
    ) = line(
        "type" to string("start"),
        "version" to VERSION.toString(),
        "startedAt" to string(format(startedAt, "yyyy-MM-dd'T'HH:mm:ss.SSS", timeZone) + offset(startedAt, timeZone)),
        "epochSeconds" to EPOCH_SECONDS.toString(),
        "platform" to string("android"),
        "device" to string(device),
        "battery" to (battery?.let { number(it, 2) } ?: "null"),
        "charging" to (charging?.toString() ?: "null"),
    )

    fun epoch(
        i: Int,
        activity: Double,
        moves: Int,
        levelMean: Double,
        levelPeak: Double,
        playing: Boolean,
    ) = line(
        "type" to string("epoch"),
        "i" to i.toString(),
        "activity" to number(activity, 4),
        "moves" to moves.toString(),
        "levelMean" to number(levelMean, 1),
        "levelPeak" to number(levelPeak, 1),
        *(if (playing) arrayOf("playing" to "true") else emptyArray()),
    )

    /** Epochs [fromI] to [toI] - 1 are missing. */
    fun gap(fromI: Int, toI: Int) = line(
        "type" to string("gap"),
        "fromI" to fromI.toString(),
        "toI" to toI.toString(),
        "reason" to string("interruption"),
    )

    fun sound(segment: SoundSegment, file: String) = line(
        "type" to string("sound"),
        "at" to number(segment.at, 1),
        "seconds" to number(segment.seconds, 1),
        "peak" to number(segment.peak, 1),
        "file" to string(file),
    )

    /**
     * `"unclassified":true` only on an event whose classifying failed;
     * other events have no such field.
     */
    fun event(event: SoundEvent, clip: String?): String {
        val fields = mutableListOf(
            "type" to string("event"),
            "at" to number(event.at, 1),
            "seconds" to number(event.seconds, 1),
            "kind" to string(event.kind.raw),
            "label" to (event.label?.let(::string) ?: "null"),
            "confidence" to (event.confidence?.let { number(it, 2) } ?: "null"),
            "peak" to number(event.peak, 1),
            "clip" to (clip?.let(::string) ?: "null"),
            "model" to string(event.model),
        )
        if (event.unclassified) fields += "unclassified" to "true"
        return line(*fields.toTypedArray())
    }

    /**
     * Written as capture stops, before the morning pass: everything the
     * `end` line will carry. [at] gives it its local UTC offset.
     */
    fun stop(
        i: Int,
        reason: EndReason,
        at: Date,
        timeZone: TimeZone = TimeZone.getDefault(),
        battery: Double?,
        charging: Boolean?,
    ) = closing("stop", i, reason.raw, offset(at, timeZone), battery, charging)

    /** The `end` line, from its `stop` line's values. */
    fun end(i: Int, reason: String, offset: String, battery: Double?, charging: Boolean?) =
        closing("end", i, reason, offset, battery, charging)

    private fun closing(
        type: String,
        i: Int,
        reason: String,
        offset: String,
        battery: Double?,
        charging: Boolean?,
    ) = line(
        "type" to string(type),
        "i" to i.toString(),
        "reason" to string(reason),
        "offset" to string(offset),
        "battery" to (battery?.let { number(it, 2) } ?: "null"),
        "charging" to (charging?.toString() ?: "null"),
    )

    /** The line with its newline. */
    private fun line(vararg fields: Pair<String, String>) =
        fields.joinToString(",", "{", "}\n") { string(it.first) + ":" + it.second }

    /**
     * Rounded half away from zero to [decimals], printed as Swift prints a
     * Double: at least one decimal, no exponent, no "-0.0".
     */
    fun number(value: Double, decimals: Int): String {
        val scale = 10.0.pow(decimals)
        val scaled = value * scale
        var rounded = (if (scaled < 0) -floor(-scaled + 0.5) else floor(scaled + 0.5)) / scale
        if (rounded == 0.0) rounded = 0.0
        val plain = BigDecimal.valueOf(rounded).stripTrailingZeros().toPlainString()
        return if ('.' in plain) plain else "$plain.0"
    }

    fun string(value: String): String {
        val out = StringBuilder("\"")
        for (c in value) {
            when {
                c == '"' -> out.append("\\\"")
                c == '\\' -> out.append("\\\\")
                c == '\n' -> out.append("\\n")
                c == '\r' -> out.append("\\r")
                c == '\t' -> out.append("\\t")
                c < ' ' -> out.append("\\u").append(c.code.toString(16).padStart(4, '0'))
                else -> out.append(c)
            }
        }
        return out.append('"').toString()
    }

    /** `+HH:MM` or `-HH:MM` at [at] in [timeZone], `+00:00` for UTC. */
    fun offset(at: Date, timeZone: TimeZone = TimeZone.getDefault()): String {
        val minutes = timeZone.getOffset(at.time) / 60_000
        val sign = if (minutes < 0) "-" else "+"
        val hours = (abs(minutes) / 60).toString().padStart(2, '0')
        return sign + hours + ":" + (abs(minutes) % 60).toString().padStart(2, '0')
    }

    private fun format(date: Date, pattern: String, timeZone: TimeZone): String =
        SimpleDateFormat(pattern, Locale.US).apply { this.timeZone = timeZone }.format(date)
}
