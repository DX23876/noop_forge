package com.noop.protocol

/**
 * Puts the strap's console text back together into whole lines before it reaches the log. Twin of the Swift
 * `ConsoleLines`: the strap cuts its console anywhere, and a Bluetooth address on such a cut passed the log's
 * redaction in two halves.
 */
class ConsoleLines {
    private var rest = ""

    /** The lines that are complete with this piece, without empty ones. */
    fun add(text: String): List<String> {
        val parts = (rest + text).replace("\r", "").split("\n").toMutableList()
        rest = parts.removeAt(parts.lastIndex)
        if (rest.length > LIMIT) {
            parts.add(rest)
            rest = ""
        }
        return parts.filter { it.isNotBlank() }.map { it.take(LIMIT) }
    }

    companion object {
        /** The cap of one log line, as the log always had it. */
        const val LIMIT = 300
    }
}
