package dev.mobileappforge.forge_night_capture.core

/**
 * Who has the microphone: a night recording, morning passes (a stopped
 * night's or recovery's), or the foreground listening. Listening excludes
 * all the rest and they exclude it; a night also waits for every morning
 * pass. As iOS's; changed only on the main thread.
 */
internal class MicrophoneUse {
    var recording = false
        private set
    val finishing: Set<String> get() = passes
    private val passes = mutableSetOf<String>()

    /** The listening's id. */
    var listening: String? = null
        private set

    val mayStartNight: Boolean get() = !recording && passes.isEmpty() && listening == null
    val mayListen: Boolean get() = mayStartNight

    fun nightStarted() {
        recording = true
    }

    /** A start that failed gives the microphone back. */
    fun nightNotStarted() {
        recording = false
    }

    /**
     * The night stopped and its log's morning pass begins in the same step,
     * so nothing starts between the two.
     */
    fun nightEnded(log: String) {
        recording = false
        passes += log
    }

    /** A morning pass over [log] begins; refused while listening. */
    fun classify(log: String): Boolean {
        if (listening != null) return false
        passes += log
        return true
    }

    fun finished(log: String) {
        passes -= log
    }

    fun listened(id: String) {
        listening = id
    }

    /** Whether [id] was the listening, now over; another id changes nothing. */
    fun stopListening(id: String): Boolean {
        if (listening != id) return false
        listening = null
        return true
    }
}
