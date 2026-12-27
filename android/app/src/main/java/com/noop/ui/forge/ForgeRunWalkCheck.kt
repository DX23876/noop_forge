package com.noop.ui.forge

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import com.noop.core.CoreRunWalk
import com.noop.core.CoreStudio
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * "How was it?" on the closing page of a recorded workout, when it stands for a run of the programme with walking breaks (iOS
 * `RunWalkCheck`). Draws nothing for any other workout. A missed answer holds nothing up: the plan's page asks once more.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun RunWalkCheck(startTs: Long) {
    if (!pageReady("runWalk")) return
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var ask by remember { mutableStateOf<JSONObject?>(null) }
    var busy by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    LaunchedEffect(startTs) {
        withContext(Dispatchers.IO) { CoreStudio.load(context) }
        ask = CoreRunWalk.ask(context, startTs).json?.optJSONObject("ask")
    }
    ask?.let { shown ->
        RunWalkAskCard(shown, busy, failed) { answer ->
            scope.launch {
                busy = true
                val out = CoreRunWalk.ask(context, startTs, answer).json?.optJSONObject("ask")
                failed = out == null
                out?.let { ask = it }
                busy = false
            }
        }
    }
}
