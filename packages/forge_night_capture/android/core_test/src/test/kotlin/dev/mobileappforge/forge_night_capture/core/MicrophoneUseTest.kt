package dev.mobileappforge.forge_night_capture.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertTrue

// Ported from iOS's ListeningTests.

class MicrophoneUseTest {
    @Test
    fun listeningRefusesANightAndAMorningPass() {
        val use = MicrophoneUse()
        assertTrue(use.mayListen)
        use.listened("a")
        assertFalse(use.mayStartNight)
        assertFalse(use.mayListen)
        assertFalse(use.classify("old.jsonl"))
        assertTrue(use.finishing.isEmpty())
    }

    @Test
    fun aRecordingNightRefusesListening() {
        val use = MicrophoneUse()
        use.nightStarted()
        assertFalse(use.mayListen)
        assertFalse(use.mayStartNight)
        use.nightNotStarted()
        assertTrue(use.mayStartNight)
    }

    @Test
    fun aStoppedNightRefusesListeningUntilItsPassEnds() {
        val use = MicrophoneUse()
        use.nightStarted()
        use.nightEnded("n.jsonl")
        assertFalse(use.recording)
        assertFalse(use.mayListen)
        use.finished("n.jsonl")
        assertTrue(use.mayListen)
    }

    @Test
    fun recoveryRefusesListening() {
        val use = MicrophoneUse()
        assertTrue(use.classify("old.jsonl"))
        assertFalse(use.mayListen)
        use.finished("old.jsonl")
        assertTrue(use.mayListen)
    }

    @Test
    fun onlyTheCurrentListeningStops() {
        val use = MicrophoneUse()
        use.listened("b")
        assertFalse(use.stopListening("a"))
        assertEquals("b", use.listening)
        assertTrue(use.stopListening("b"))
        assertTrue(use.mayStartNight)
    }
}
