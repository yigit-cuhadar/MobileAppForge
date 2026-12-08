package dev.mobileappforge.forge_night_capture.core

internal enum class SoundKind(val raw: String) {
    SNORING("snoring"),
    COUGH("cough"),
    SPEECH("speech"),
    NOISE("noise"),
    ;

    companion object {
        /** The least confidence that names a kind. */
        private const val CONFIDENT = 0.6

        /** The kind a classifier label stands for; null for the labels not kept. */
        fun of(label: String): SoundKind? = when (label) {
            "snoring" -> SNORING
            "cough" -> COUGH
            "speech", "whispering" -> SPEECH
            else -> null
        }

        /** The kept label with the highest confidence, if it reaches 0.6. */
        fun recognised(confidences: Map<String, Double>): Recognised? {
            val best = confidences.entries
                .filter { of(it.key) != null }
                .maxWithOrNull(compareBy<Map.Entry<String, Double>> { it.value }.thenByDescending { it.key })
                ?: return null
            if (best.value < CONFIDENT) return null
            return Recognised(of(best.key)!!, best.key, best.value)
        }
    }

    data class Recognised(val kind: SoundKind, val label: String, val confidence: Double)
}

/** A classified segment as the night log's `event` line holds it. */
internal data class SoundEvent(
    val kind: SoundKind,
    val at: Double,
    val seconds: Double,
    /** The classifier's label; null for noise. */
    val label: String?,
    val confidence: Double?,
    val peak: Double,
    /** The classifier's [SoundClassifier.model], also for noise. */
    val model: String,
    /** Noise because classifying failed, not because no label reached 0.6. */
    val unclassified: Boolean,
)

/**
 * The morning pass's decisions, after the microphone is off: which
 * segments still need an event and what each one is. As iOS's.
 */
internal object MorningPass {
    /** A `sound` line of the log. */
    data class Sound(val segment: SoundSegment, val file: String)

    data class Classified(val sound: Sound, val event: SoundEvent, val fileExists: Boolean)

    /** The `sound` lines that have no `event` line yet (matched by `at`), in log order. */
    fun pending(log: String): List<Sound> {
        val lines = parse(log)
        val done = lines.filter { it["type"] == "event" }.mapNotNull(::at).toSet()
        return lines.mapNotNull(::sound).filter { key(it.segment.at) !in done }
    }

    /**
     * The segment files no event keeps, once every `sound` line has its
     * event: they are deleted. Repeating it changes nothing.
     */
    fun unkept(log: String): List<String> {
        val lines = parse(log)
        val sounds = lines.mapNotNull(::sound)
        val events = lines.filter { it["type"] == "event" }
        val done = events.mapNotNull(::at).toSet()
        if (!sounds.all { key(it.segment.at) in done }) return emptyList()
        val kept = events.mapNotNull { it["clip"] as? String }.toSet()
        return sounds.map { it.file }.filter { it !in kept }
    }

    /**
     * Of [files] in the log's folder, the segments of this log (named
     * `<base>-s….m4a`) that no `sound` line names: half-written at a kill,
     * or their line was cut.
     */
    fun orphans(log: String, base: String, files: List<String>): List<String> {
        val named = parse(log).mapNotNull(::sound).map { it.file }.toSet()
        return files.filter { it.startsWith("$base-s") && it.endsWith(".m4a") && it !in named }
    }

    /** The `end` line from the log's `stop` line; null without one, or with an `end` already. */
    fun end(log: String): String? {
        val lines = parse(log)
        if (lines.any { it["type"] == "end" }) return null
        val stop = lines.lastOrNull { it["type"] == "stop" } ?: return null
        val i = (stop["i"] as? Long)?.toInt() ?: return null
        val reason = stop["reason"] as? String ?: return null
        val offset = stop["offset"] as? String ?: return null
        return NightLog.end(i, reason, offset, (stop["battery"] as? Number)?.toDouble(), stop["charging"] as? Boolean)
    }

    /**
     * What a segment is from the classifier's highest confidence per label
     * across its windows: the kept label with the highest confidence if it
     * reaches 0.6, else noise. Null confidences (classifying failed) are
     * unclassified noise.
     */
    fun event(segment: SoundSegment, confidences: Map<String, Double>?, model: String): SoundEvent {
        val best = SoundKind.recognised(confidences ?: emptyMap())
            ?: return SoundEvent(
                SoundKind.NOISE, segment.at, segment.seconds, null, null, segment.peak, model,
                unclassified = confidences == null,
            )
        return SoundEvent(
            best.kind, segment.at, segment.seconds, best.label, best.confidence, segment.peak, model,
            unclassified = false,
        )
    }

    /** The `event` lines, in the order given, each with its clip when the file exists. */
    fun lines(classified: List<Classified>) =
        classified.joinToString("") { NightLog.event(it.event, if (it.fileExists) it.sound.file else null) }

    private fun parse(text: String): List<Map<*, *>> =
        text.split('\n').filter { it.isNotEmpty() }.mapNotNull(Json::objectOrNull)

    private fun sound(json: Map<*, *>): Sound? {
        if (json["type"] != "sound") return null
        val at = (json["at"] as? Number)?.toDouble() ?: return null
        val seconds = (json["seconds"] as? Number)?.toDouble() ?: return null
        val peak = (json["peak"] as? Number)?.toDouble() ?: return null
        val file = json["file"] as? String ?: return null
        return Sound(SoundSegment(at, seconds, peak), file)
    }

    private fun at(json: Map<*, *>): String? = (json["at"] as? Number)?.toDouble()?.let(::key)

    /** Times as the log writes them. */
    private fun key(at: Double) = NightLog.number(at, 1)
}
