package com.noop.ui.forge

import android.content.Context
import android.widget.Toast
import com.noop.core.StudioText

/** Says that the last answer was not kept, where a page has no line of its own for it. From the main thread. */
internal fun sayNotSaved(context: Context) =
    Toast.makeText(context, StudioText.t("Not saved. Try again."), Toast.LENGTH_LONG).show()
