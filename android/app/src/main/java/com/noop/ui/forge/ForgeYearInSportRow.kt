package com.noop.ui.forge

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.CoreYear

/**
 * The way to the year in sport, above the sessions of the Training tab (iOS `YearInSportRow`): a picture around the turn of the
 * year, a row the rest of the time and nothing before there is a page (`year.entry`). Package W7.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun YearInSportRow() {
    val open = LocalForgeOpenDest.current
    if (open == null || !pageReady("yearInSport")) return
    val context = LocalContext.current
    var door by remember { mutableStateOf(lastDoor) }
    LaunchedEffect(rememberDataKey("workouts", "strength")) {
        val answer = CoreYear.entry(context)
        // Not readable now: the way that was there stays.
        if (answer.ok) { lastDoor = CoreYear.door(answer); door = lastDoor }
    }
    val shown = door ?: return
    if (shown.isPicture) YearDoorPicture(shown.photo, shown.title, shown.detail) { open(MoreDest.YearInSport) }
    else ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        PictureRow(shown.photo, shown.title, shown.detail) { open(MoreDest.YearInSport) }
    }
}

/** Kept while the app runs, so the list under it does not move each time Training opens. */
private var lastDoor: CoreYear.Door? = null

@Composable
internal fun YearDoorPicture(photo: String, title: String, detail: String?, onOpen: () -> Unit) {
    YearPhoto(photo, Modifier.fillMaxWidth().clip(RoundedCornerShape(ForgeMetrics.cardRadius)).clickable(role = Role.Button, onClick = onOpen)) {
        Column(Modifier.heightIn(min = 170.dp).padding(20.dp).align(Alignment.BottomStart), verticalArrangement = Arrangement.Bottom) {
            Text(title, style = Forge.type.title2, color = Forge.colors.onDark)
            Row(verticalAlignment = Alignment.CenterVertically) {
                detail?.let { Text(it, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.onDarkSecondary) }
                Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.onDarkSecondary, modifier = Modifier.size(20.dp))
            }
        }
    }
}

/** A small picture, a name with a line under it and the way on. */
@Composable
internal fun PictureRow(photo: String, title: String, detail: String, onOpen: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen).padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        SmallPicture(photo)
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(title, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
            Text(detail, style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        Icon(Icons.Rounded.ChevronRight, contentDescription = null, tint = Forge.colors.textTertiary)
    }
}

@Composable
private fun SmallPicture(photo: String) {
    Box(Modifier.size(width = 60.dp, height = 44.dp).clip(RoundedCornerShape(ForgeMetrics.sRadius))) {
        ForgeMessagePictures.remember(photo)?.let {
            androidx.compose.foundation.Image(it, contentDescription = null, contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                                              alignment = Alignment.CenterEnd, modifier = Modifier.matchParentSize())
        }
    }
}
