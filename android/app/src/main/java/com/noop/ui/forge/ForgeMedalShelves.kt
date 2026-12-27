package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreMedals
import com.noop.core.StudioText
import com.noop.ui.legibleText

/** Medals shown of a group before "Show all". */
private const val FEW = 4

/**
 * The medals on Achievements (iOS `MedalShelvesView`): for a best, for a reached goal, for weeks with training. What comes next stands
 * under what is there, as a count and never with a date. Package W7.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun MedalShelves() {
    val context = LocalContext.current
    var shelves by remember { mutableStateOf<CoreMedals.Shelves?>(null) }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt, rememberDataKey("workouts", "strength")) {
        if (demoYear(context) == "medals-loading") return@LaunchedEffect
        val read = CoreMedals.shelves(CoreMedals.read(context))
        failed = read == null && shelves == null
        if (read == null) return@LaunchedEffect
        shelves = read
        // They stay marked as new for as long as this page is open.
        if (read.newIds.isNotEmpty()) CoreMedals.seen(context, read.newIds)
    }
    val shown = shelves
    if (shown == null) {
        ForgeCard(Modifier.fillMaxWidth()) { ForgeStateLine(if (failed) ForgeShown.Failed { attempt++ } else ForgeShown.Loading(3)) }
        return
    }
    shown.newest?.let { MedalHead(shown, it) }
    shown.shelves.forEach { MedalGroup(it) }
}

@Composable
private fun MedalHead(shelves: CoreMedals.Shelves, newest: CoreMedals.Entry) {
    val ink = Forge.colors.onDark
    val quiet = Forge.colors.onDarkSecondary
    YearPhoto(shelves.photo, Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius)).semantics(mergeDescendants = true) {}) {
        Column(Modifier.heightIn(min = 210.dp).padding(20.dp).overPhoto(220.dp).align(Alignment.BottomStart),
               verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.Bottom)) {
            Text(shelves.countText, style = Forge.type.headline, color = quiet)
            Text(newest.title, style = Forge.type.title2, color = ink)
            newest.value?.let { ForgeFigureText(it, forgeFigureStyle(34f), ink, unitColor = quiet) }
            Text(newest.detail, style = Forge.type.footnote, color = quiet)
        }
    }
}

@Composable
private fun MedalGroup(shelf: CoreMedals.Shelf) {
    var all by remember(shelf.id) { mutableStateOf(false) }
    GoalSectionHeader(shelf.title)
    ForgeCard(Modifier.fillMaxWidth()) {
        if (shelf.medals.isEmpty()) ForgeQuietText(shelf.empty)
        (if (all) shelf.medals else shelf.medals.take(FEW)).forEachIndexed { i, medal ->
            if (i > 0) RowDivider()
            MedalRow(medal)
        }
        if (shelf.medals.size > FEW) {
            RowDivider()
            ForgeTextAction(if (all) StudioText.t("Show less") else StudioText.t("Show all %lld", shelf.medals.size)) { all = !all }
        }
        shelf.ahead.forEach {
            RowDivider()
            AheadRow(it)
        }
    }
}

@Composable
private fun MedalRow(medal: CoreMedals.Entry) {
    Row(Modifier.fillMaxWidth().padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(medal.title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(medal.detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (medal.isNew) Text(StudioText.t("New"), style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold),
                                  color = Forge.colors.trainingAccent.legibleText())
        }
        medal.value?.let { ForgeFigureText(it, forgeFigureStyle(22f), Forge.colors.text) }
    }
}

@Composable
private fun AheadRow(next: CoreMedals.Next) {
    Column(Modifier.fillMaxWidth().padding(vertical = 12.dp).semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text(next.title, Modifier.weight(1f), style = Forge.type.subhead, color = Forge.colors.textSecondary)
            Text(next.progress, style = Forge.type.captionNumber, color = Forge.colors.textSecondary)
        }
        ForgeShareBar(next.have.toDouble() / next.need.coerceAtLeast(1), Forge.colors.trainingAccent, 4.dp)
    }
}
