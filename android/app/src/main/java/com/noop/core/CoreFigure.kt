package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args

/** The small figure on Today (`figure.*`; core-sharing-and-voice.md, 3). */
object CoreFigure {
    /** The kind its own sentence is kept under in the conversation ledger (`Figure.kind`). */
    const val KIND = "figure"

    /**
     * Who stands there and how: `person`, `still`, `gesture`, `enter`, `leave`, `text` with its `entryId`, or `ask…` while Today may
     * ask. [poseOnly] when the app already says something at that place. The same sentence comes back all day, so ask as often as needed.
     */
    suspend fun read(context: Context, poseOnly: Boolean = false): CoreAnswer = CoreAsk.ask(context, "figure.read", args("poseOnly" to poseOnly), Needs.Guidance)

    /** Takes the answer back, so Today may ask again. */
    suspend fun reopen(context: Context): CoreAnswer = CoreAsk.ask(context, "figure.answer", args("answer" to "open"))

    /** `people` (`person`, `name`, `still`), who is `chosen`, and the words of the no. */
    suspend fun choice(context: Context): CoreAnswer = CoreAsk.ask(context, "figure.choice")

    /** [person] null is nobody, also as the answer to the offer: it is not asked again. */
    suspend fun choose(context: Context, person: String?): CoreAnswer = CoreAsk.ask(context, "figure.choose", args("person" to (person ?: "none")))
}
