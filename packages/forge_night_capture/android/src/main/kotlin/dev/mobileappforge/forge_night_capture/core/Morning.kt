package dev.mobileappforge.forge_night_capture.core

import java.io.File
import java.io.FileOutputStream
import java.io.IOException
import java.io.RandomAccessFile

/**
 * Classifies one recorded file: the highest confidence of each label
 * across its windows. The morning pass sees only this, so the model can
 * be swapped.
 */
internal interface SoundClassifier {
    /** The model's id, which every event it classifies records. */
    val model: String

    fun confidences(file: File): Map<String, Double>
}

/**
 * The morning pass over one night log, after the microphone is off, as
 * iOS's `Morning`: an `event` line for every `sound` line that has none,
 * written in chunks, then the segment files no event keeps (and those no
 * `sound` line names) are deleted. Run again after a kill or a stop, it
 * goes on where it was.
 */
internal object Morning {
    const val CHUNK = 25

    /**
     * Whether it finished; false when [keepGoing] (asked before and after
     * each chunk is classified) said to stop, with that chunk unwritten. A
     * file that fails to classify is an unclassified noise event. When the
     * log cannot be written, the rest are written as unclassified noise if
     * it can be, the files are cleaned up and the error is thrown.
     */
    fun run(
        log: File,
        classifier: SoundClassifier,
        keepGoing: () -> Boolean = { true },
        onFailure: (String, Exception) -> Unit = { _, _ -> },
    ): Boolean {
        val folder = requireNotNull(log.absoluteFile.parentFile)
        val text = log.readText()
        val pending = ArrayDeque(MorningPass.pending(text))
        var failure: IOException? = null
        while (pending.isNotEmpty()) {
            if (!keepGoing()) return false
            val classified = pending.take(CHUNK).map { sound ->
                val file = File(folder, sound.file)
                val confidences = try {
                    classifier.confidences(file)
                } catch (error: Exception) {
                    onFailure(sound.file, error)
                    null
                }
                MorningPass.Classified(
                    sound,
                    MorningPass.event(sound.segment, confidences, classifier.model),
                    file.exists(),
                )
            }
            if (!keepGoing()) return false
            try {
                append(MorningPass.lines(classified), log)
            } catch (error: IOException) {
                failure = error
                break
            }
            repeat(classified.size) { pending.removeFirst() }
        }
        if (failure != null) {
            val noise = pending.map {
                MorningPass.Classified(it, MorningPass.event(it.segment, null, classifier.model), false)
            }
            try {
                append(MorningPass.lines(noise), log)
            } catch (_: IOException) {
            }
        }
        val after = try {
            log.readText()
        } catch (_: IOException) {
            text
        }
        val base = log.name.removeSuffix(".jsonl")
        val files = folder.list()?.toList() ?: emptyList()
        for (name in MorningPass.unkept(after) + MorningPass.orphans(after, base, files)) {
            File(folder, name).delete()
        }
        failure?.let { throw it }
        return true
    }

    /** Appends the `end` line from the `stop` line; nothing without one or with an `end` already. */
    fun end(log: File) {
        MorningPass.end(log.readText())?.let { append(it, log) }
    }

    /**
     * One write, synced; on failure the log is cut back to where it was, so
     * no half line stays in it.
     */
    fun append(text: String, log: File) {
        if (text.isEmpty()) return
        FileOutputStream(log, true).use { out ->
            val length = out.channel.size()
            try {
                out.write(text.toByteArray())
                out.fd.sync()
            } catch (error: IOException) {
                try {
                    RandomAccessFile(log, "rw").use { it.setLength(length) }
                } catch (_: IOException) {
                }
                throw error
            }
        }
    }
}

/**
 * Android's classifier while it has no model: every file fails, so every
 * sound is an unclassified noise event that keeps its clip, as iOS writes
 * a file it failed to classify, and training learns nothing from it.
 */
internal object Unclassified : SoundClassifier {
    override val model = "none"

    override fun confidences(file: File): Map<String, Double> =
        throw UnsupportedOperationException("No sound model on Android")
}
