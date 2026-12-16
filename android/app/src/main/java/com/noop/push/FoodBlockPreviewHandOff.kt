package com.noop.push

/**
 * Where the agent inbox's food blocks leave the push for the Food page's preview (`docs/AGENT_BRIDGE.md`).
 *
 * The core keeps the blocks it acknowledged in its own queue (`PushFoodInbox`). [drain] takes them only while a
 * [receiver] is installed, so a block is never taken out of the queue with nobody to hand it to. The receiver
 * must keep what it is given (the preview's own queue); it shows a block for the wearer to confirm and never
 * writes it to the diary itself. The worker drains after every inbox round; the app drains again when the
 * preview installs itself or comes to the foreground.
 *
 * Not yet connected: the Food page installs its receiver when agent bridge plan 1 (the food-block preview)
 * is merged.
 */
object FoodBlockPreviewHandOff {
    @Volatile
    var receiver: ((String) -> Unit)? = null
        set(value) {
            field = value
            if (value != null) drain()
        }

    /** Hands every queued block to the installed receiver, oldest first; does nothing without one. */
    @Synchronized
    fun drain() {
        val target = receiver ?: return
        runCatching { CorePushBridge.takeFoodBlocks() }.getOrDefault(emptyList()).forEach(target)
    }
}
