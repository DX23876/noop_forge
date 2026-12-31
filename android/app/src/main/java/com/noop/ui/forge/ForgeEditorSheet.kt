package com.noop.ui.forge

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ProvideTextStyle
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp

/**
 * A small editor that slides in from below, as iOS's half-height sheets: the way out left, the title, the word that saves
 * right, and under them the fields. It takes an `AlertDialog`'s slots. The fields scroll under the header by themselves, so
 * [text] brings no `verticalScroll` of its own; with the keyboard open the sheet stands above it and the header stays.
 * [tall] lets a page's settings use nearly the whole screen. Which presentation is for what: docs/fork/decisions.md.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ForgeEditorSheet(onDismissRequest: () -> Unit, title: @Composable () -> Unit, confirmButton: @Composable () -> Unit,
                              dismissButton: @Composable () -> Unit = {}, tall: Boolean = false,
                              scroll: ScrollState = rememberScrollState(), text: @Composable ColumnScope.() -> Unit) {
    val most = (LocalConfiguration.current.screenHeightDp * if (tall) 0.92f else 0.7f).dp
    ForgeBottomSheet(onDismissRequest = onDismissRequest, containerColor = Forge.colors.canvas,
                     sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().imePadding().heightIn(max = most)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.widthIn(min = 72.dp), contentAlignment = Alignment.CenterStart) { dismissButton() }
                Box(Modifier.weight(1f).semantics(mergeDescendants = true) { heading() }, contentAlignment = Alignment.Center) {
                    ProvideTextStyle(Forge.type.headline.copy(color = Forge.colors.text, textAlign = TextAlign.Center), title)
                }
                Box(Modifier.widthIn(min = 72.dp), contentAlignment = Alignment.CenterEnd) { confirmButton() }
            }
            Column(Modifier.fillMaxWidth().weight(1f, fill = false).verticalScroll(scroll)
                       .padding(horizontal = ForgeMetrics.space5).padding(top = ForgeMetrics.space3, bottom = ForgeMetrics.space5),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3), content = text)
        }
    }
}

/** One way out of a question that has several, a row of [ForgeChoiceSheet]. */
internal class ForgeChoice(val title: String, val destructive: Boolean = false, val onPick: () -> Unit)

/** A question with several answers, slid in from below (iOS `choiceSheet`): one row an answer, the way out last. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun ForgeChoiceSheet(title: String, choices: List<ForgeChoice>, cancel: String, onDismiss: () -> Unit) {
    ForgeBottomSheet(onDismissRequest = onDismiss, containerColor = Forge.colors.canvas,
                     sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().forgeSheetGlow().verticalScroll(rememberScrollState())
                   .padding(horizontal = ForgeMetrics.space5).padding(bottom = ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(title, Modifier.semantics { heading() }, style = Forge.type.headline, color = Forge.colors.text)
            choices.forEach { choice ->
                Text(choice.title, Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.groupedRadius)).background(Forge.colors.surface)
                         .clickable(role = Role.Button) { onDismiss(); choice.onPick() }.padding(ForgeMetrics.space4),
                     style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold),
                     color = if (choice.destructive) ForgeTokens.Color.systemRed.resolve() else Forge.colors.text)
            }
            TextButton(onClick = onDismiss, modifier = Modifier.fillMaxWidth()) { Text(cancel, color = Forge.colors.textSecondary) }
        }
    }
}
