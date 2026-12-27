package com.noop.ui.forge

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.core.CorePastWeather
import com.noop.core.StudioText
import kotlinx.coroutines.launch
import org.json.JSONObject

/**
 * The one question about the weather of past workouts, asked by the heat form and by "Are you getting fitter?" when weather is
 * missing and nobody was asked yet. [onAnswer] runs once the answer is stored; the switch under Your data, Weather takes it back.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun PastWeatherConsentPage(onAnswer: (Boolean) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var words by remember { mutableStateOf<JSONObject?>(null) }
    LaunchedEffect(Unit) { words = CorePastWeather.read(context).json }
    val w = words ?: return
    fun answer(yes: Boolean) { scope.launch { PastWeatherConsent.answer(context, yes); onAnswer(yes) } }
    ForgeConsentPage(w.optString("title"), w.optString("text"), source = "Open-Meteo" to "https://open-meteo.com", yes = w.optString("yes"),
                     no = w.optString("no"), takenBack = StudioText.t("You can change this under Your data, Weather."),
                     onNo = { answer(false) }, onYes = { answer(true) })
}

internal object PastWeatherConsent {
    suspend fun answer(context: Context, yes: Boolean) {
        CorePastWeather.set(context, yes)
        if (!yes) PastWeatherHours.deleteAll(context)
    }
}
