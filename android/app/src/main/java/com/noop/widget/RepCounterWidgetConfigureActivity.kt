package com.noop.widget

import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.forge.Forge
import com.noop.ui.forge.ForgeCard
import com.noop.ui.forge.ForgeMetrics
import com.noop.ui.forge.ForgeTheme
import kotlinx.coroutines.launch

/** Which movement the counter's widget counts first (iOS `SelectRepMoveIntent`); one tap chooses and closes. */
class RepCounterWidgetConfigureActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val id = intent?.extras?.getInt(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
            ?: AppWidgetManager.INVALID_APPWIDGET_ID
        setResult(RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) { finish(); return }
        setContent {
            ForgeTheme {
                val scope = rememberCoroutineScope()
                var rows by remember { mutableStateOf(RepCounterWidgets.stored(this)?.rows.orEmpty()) }
                val chosen = remember { RepCounterWidgets.first(this, id) }
                LaunchedEffect(Unit) {
                    runCatching { RepCounterWidgets.refresh(applicationContext, always = true) }
                    rows = RepCounterWidgets.stored(applicationContext)?.rows.orEmpty()
                }
                Column(Modifier.fillMaxSize().background(Forge.colors.canvas).safeDrawingPadding().padding(ForgeMetrics.screenPadding),
                       verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                    Text(stringResource(R.string.rc_widget_name), style = Forge.type.title1, color = Forge.colors.text)
                    Text(stringResource(R.string.rc_choose_text), style = Forge.type.subhead, color = Forge.colors.textSecondary)
                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                        ForgeCard(Modifier.fillMaxWidth()) {
                            Column {
                                (listOf(null to stringResource(R.string.rc_as_in_app)) + rows.map { it.id to it.name }).forEach { (move, name) ->
                                    Box(Modifier.fillMaxWidth().heightIn(min = 48.dp).semantics { selected = move == chosen }
                                            .clickable(role = Role.RadioButton) {
                                                RepCounterWidgets.choose(applicationContext, id, move)
                                                scope.launch {
                                                    RepCounterWidgets.redraw(applicationContext)
                                                    setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
                                                    finish()
                                                }
                                            }, contentAlignment = Alignment.CenterStart) {
                                        Text(name, style = Forge.type.body, color = if (move == chosen) Forge.colors.accent else Forge.colors.text)
                                    }
                                }
                            }
                        }
                    }
                    TextButton(onClick = { finish() }, modifier = Modifier.align(Alignment.End)) { Text(stringResource(R.string.forge_lay_cancel)) }
                }
            }
        }
    }
}
