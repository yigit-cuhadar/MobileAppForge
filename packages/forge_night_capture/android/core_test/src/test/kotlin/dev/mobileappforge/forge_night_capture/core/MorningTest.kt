package dev.mobileappforge.forge_night_capture.core

import java.io.File
import java.io.IOException
import java.nio.file.Files
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

/** Gives each file the confidences its name maps to; a file it does not know fails. */
private class FakeClassifier : SoundClassifier {
    val answers = mutableMapOf<String, Map<String, Double>>()
    val asked = mutableListOf<String>()
    override val model = "fake-1"

    override fun confidences(file: File): Map<String, Double> {
        asked += file.name
        return answers[file.name] ?: throw IOException("Unknown file")
    }
}

/** [Morning.run] over real files in a temporary folder; ported from iOS's MorningTests. */
class MorningTest {
    private lateinit var folder: File
    private lateinit var log: File
    private val classifier = FakeClassifier()
    private val base = "night-20261205-231204"

    @BeforeTest
    fun setUp() {
        folder = Files.createTempDirectory("morning").toFile()
        log = File(folder, "$base.jsonl")
    }

    @AfterTest
    fun tearDown() {
        folder.deleteRecursively()
    }

    private fun name(n: Int) = NightLog.segmentName(base, n)

    private fun segment(n: Int) = SoundSegment(n.toDouble(), 3.0, -n.toDouble())

    /** A log of [count] sound lines with their files, a second apart. */
    private fun writeNight(count: Int, extra: String = "") {
        val text = StringBuilder("""{"type":"start","version":1}""" + "\n")
        for (n in 1..count) {
            text.append(NightLog.sound(segment(n), name(n)))
            File(folder, name(n)).writeText("audio")
        }
        log.writeText(text.toString() + extra)
    }

    private fun events() = log.readText().split('\n').filter { it.isNotEmpty() }
        .map { Json.parse(it) as Map<*, *> }.filter { it["type"] == "event" }

    private fun exists(file: String) = File(folder, file).exists()

    @Test
    fun classifiesEverySoundAndDeletesTheUnkept() {
        writeNight(3)
        classifier.answers += mapOf(name(1) to mapOf("snoring" to 0.9), name(3) to mapOf("speech" to 0.2))
        val failed = mutableListOf<String>()
        assertTrue(Morning.run(log, classifier) { file, _ -> failed += file })
        val events = events()
        assertEquals(listOf("snoring", "noise", "noise"), events.map { it["kind"] })
        assertEquals(listOf(name(2)), failed)
        assertEquals(listOf(null, true, null), events.map { it["unclassified"] })
        assertEquals(listOf(name(1), name(2), name(3)), events.map { it["clip"] })
        assertEquals(listOf("fake-1", "fake-1", "fake-1"), events.map { it["model"] })
    }

    @Test
    fun runningTwiceChangesNothing() {
        writeNight(2)
        classifier.answers += mapOf(name(1) to mapOf("cough" to 0.8), name(2) to emptyMap())
        Morning.run(log, classifier)
        val once = log.readText()
        classifier.asked.clear()
        Morning.run(log, classifier)
        assertEquals(once, log.readText())
        assertEquals(emptyList(), classifier.asked)
    }

    @Test
    fun keepsEveryClipAcrossChunks() {
        val count = Morning.CHUNK + 10
        writeNight(count)
        for (n in 1..count) classifier.answers[name(n)] = emptyMap()
        Morning.run(log, classifier)
        assertEquals((1..count).map(::name), events().map { it["clip"] })
        for (n in 1..count) assertTrue(exists(name(n)))
    }

    @Test
    fun goesOnAfterAPartialWrite() {
        // A pass killed after writing the events of sounds 1-29.
        writeNight(35)
        val done = (1..29).joinToString("") { NightLog.event(MorningPass.event(segment(it), null, "m"), name(it)) }
        log.appendText(done)
        for (n in 30..35) classifier.answers[name(n)] = mapOf("snoring" to 0.9)
        Morning.run(log, classifier)
        assertEquals((1..35).map(::name), events().map { it["clip"] })
        assertEquals((30..35).map(::name), classifier.asked)
    }

    @Test
    fun deletesSegmentsNoSoundLineNames() {
        writeNight(1)
        classifier.answers[name(1)] = emptyMap()
        val orphan = name(2)
        File(folder, orphan).writeText("half")
        val otherNight = "night-20261206-230000-s0001.m4a"
        File(folder, otherNight).writeText("other")
        Morning.run(log, classifier)
        assertFalse(exists(orphan))
        assertTrue(exists(name(1)))
        assertTrue(exists(otherNight))
    }

    @Test
    fun stopsBetweenChunksAndGoesOnLater() {
        val count = Morning.CHUNK + 5
        writeNight(count)
        for (n in 1..count) classifier.answers[name(n)] = emptyMap()
        var asks = 0
        assertFalse(Morning.run(log, classifier, keepGoing = { ++asks <= 2 }))
        assertEquals(Morning.CHUNK, events().size)
        for (n in 1..count) assertTrue(exists(name(n)))
        assertTrue(Morning.run(log, classifier))
        assertEquals(count, events().size)
    }

    @Test
    fun aChunkClassifiedAfterGoingInactiveIsNotWritten() {
        writeNight(2)
        classifier.answers += mapOf(name(1) to emptyMap(), name(2) to emptyMap())
        var asks = 0
        assertFalse(Morning.run(log, classifier, keepGoing = { ++asks == 1 }))
        assertEquals(0, events().size)
    }

    @Test
    fun endFollowsTheStopLine() {
        writeNight(1)
        log.appendText(NightLog.stop(4, NightLog.EndReason.STOPPED, java.util.Date(), battery = null, charging = true))
        classifier.answers[name(1)] = emptyMap()
        Morning.run(log, classifier)
        Morning.end(log)
        Morning.end(log)
        val lines = log.readText().trimEnd('\n').split('\n')
        assertEquals(1, lines.count { it.contains(""""type":"end"""") })
        assertTrue(lines.last().startsWith("""{"type":"end","i":4,"reason":"stopped""""))
    }

    @Test
    fun withoutAClassifierEverySoundIsUnclassifiedNoiseThatKeepsItsClip() {
        writeNight(2)
        Morning.run(log, Unclassified)
        val events = events()
        assertEquals(listOf("noise", "noise"), events.map { it["kind"] })
        assertEquals(listOf(true, true), events.map { it["unclassified"] })
        assertEquals(listOf(name(1), name(2)), events.map { it["clip"] })
        assertEquals(listOf(Unclassified.model, Unclassified.model), events.map { it["model"] })
        assertTrue(exists(name(1)) && exists(name(2)))
    }
}
