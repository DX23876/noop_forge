package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.Needs
import com.noop.core.CoreAsk.args

/** The small figure on Today (`figure.*`; core-sharing-and-voice.md, 3). */
object CoreFigure {
    enum class Answer { yes, no, open }
    /** [poseOnly] when the app already says something at that place. The same sentence comes back all day, so ask as often as needed. */
    suspend fun read(context: Context, poseOnly: Boolean = false): CoreAnswer = CoreAsk.ask(context, "figure.read", args("poseOnly" to poseOnly), Needs.Guidance)
    suspend fun answer(context: Context, answer: Answer): CoreAnswer = CoreAsk.ask(context, "figure.answer", args("answer" to answer.name))
}
