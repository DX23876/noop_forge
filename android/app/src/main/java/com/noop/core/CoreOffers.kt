package com.noop.core

import android.content.Context
import com.noop.core.CoreAsk.args

/** "No, thanks" to an offer, kept for good and carried in a backup (`offers.*`, the Swift `OfferAnswers`; core-gaps.md, 4). */
object CoreOffers {
    enum class Answer { yes, no, open }

    /** What was answered (`answer`), if anything was. */
    suspend fun read(context: Context, offer: String): CoreAnswer = CoreAsk.ask(context, "offers.read", args("offer" to offer))

    /** Nobody has answered yet. False too when it could not be read: then nothing is offered. */
    suspend fun isOpen(context: Context, offer: String): Boolean = read(context, offer).json?.isNull("answer") == true

    suspend fun answer(context: Context, offer: String, answer: Answer): CoreAnswer =
        CoreAsk.ask(context, "offers.answer", args("offer" to offer, "answer" to answer.name))
}
