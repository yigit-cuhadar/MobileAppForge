package dev.mobileappforge.forge_night_capture.core

/**
 * Reads one JSON value: objects as maps, arrays as lists, numbers as
 * [Long] when written without a fraction or exponent and [Double]
 * otherwise. Throws [IllegalArgumentException] on anything else. Pure
 * Kotlin, so the core runs and is tested without Android's `org.json`.
 */
internal object Json {
    fun parse(text: String): Any? {
        val reader = Reader(text)
        val value = reader.value()
        reader.space()
        require(reader.at == text.length) { "Trailing text at ${reader.at}" }
        return value
    }

    /** The object [line] holds, or null when it is not one. */
    fun objectOrNull(line: String): Map<*, *>? =
        try {
            parse(line) as? Map<*, *>
        } catch (_: IllegalArgumentException) {
            null
        }

    private class Reader(val text: String) {
        var at = 0

        fun space() {
            while (at < text.length && text[at] in " \t\r\n") at++
        }

        fun value(): Any? {
            space()
            require(at < text.length) { "Unexpected end" }
            return when (val c = text[at]) {
                '{' -> obj()
                '[' -> array()
                '"' -> string()
                't' -> word("true", true)
                'f' -> word("false", false)
                'n' -> word("null", null)
                else -> if (c == '-' || c in '0'..'9') number() else fail()
            }
        }

        private fun fail(): Nothing = throw IllegalArgumentException("Unexpected text at $at")

        private fun expect(c: Char) {
            space()
            if (at >= text.length || text[at] != c) fail()
            at++
        }

        private fun next(c: Char): Boolean {
            space()
            if (at < text.length && text[at] == c) {
                at++
                return true
            }
            return false
        }

        private fun word(word: String, value: Any?): Any? {
            if (!text.startsWith(word, at)) fail()
            at += word.length
            return value
        }

        private fun obj(): Map<String, Any?> {
            expect('{')
            val map = LinkedHashMap<String, Any?>()
            if (next('}')) return map
            do {
                space()
                val key = string()
                expect(':')
                map[key] = value()
            } while (next(','))
            expect('}')
            return map
        }

        private fun array(): List<Any?> {
            expect('[')
            val list = ArrayList<Any?>()
            if (next(']')) return list
            do {
                list += value()
            } while (next(','))
            expect(']')
            return list
        }

        private fun string(): String {
            if (at >= text.length || text[at] != '"') fail()
            at++
            val out = StringBuilder()
            while (true) {
                if (at >= text.length) fail()
                val c = text[at++]
                when {
                    c == '"' -> return out.toString()
                    c == '\\' -> {
                        if (at >= text.length) fail()
                        when (val e = text[at++]) {
                            '"', '\\', '/' -> out.append(e)
                            'b' -> out.append('\b')
                            'f' -> out.append('\u000C')
                            'n' -> out.append('\n')
                            'r' -> out.append('\r')
                            't' -> out.append('\t')
                            'u' -> {
                                if (at + 4 > text.length) fail()
                                val code = text.substring(at, at + 4).toIntOrNull(16) ?: fail()
                                out.append(code.toChar())
                                at += 4
                            }
                            else -> fail()
                        }
                    }
                    c < ' ' -> fail()
                    else -> out.append(c)
                }
            }
        }

        private fun number(): Any {
            val start = at
            if (text[at] == '-') at++
            while (at < text.length && text[at] in "0123456789.eE+-") at++
            val raw = text.substring(start, at)
            val integral = raw.none { it == '.' || it == 'e' || it == 'E' }
            return (if (integral) raw.toLongOrNull() else raw.toDoubleOrNull()) ?: fail()
        }
    }
}
