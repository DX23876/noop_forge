package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.Row
import androidx.compose.ui.Alignment
import com.noop.R
import com.noop.core.StudioText

/*
 * Fork (DX23876), navigation round 2026-12-17 (package F), as iOS's `ForgeNavigation.swift`: every function has one
 * home and one page. Each tab ends in an "All in <tab>" list naming everything it holds, one tap each, and every tab's
 * header carries the same controls (search, plus, coach, settings; the bell on Today only).
 * Analysis migration required: no.
 */

/**
 * One row of a tab's "All in" list: a page, an action, or a Lab feature (marked "From the Lab"). [hue] is the row's
 * menu colour, written at each entry as `MenuTopic.<topic>.hue` or, where the footer already carries that colour,
 * as an explicit `MenuHue.<hue>` override, so a script can read it (the menu-colour rule, [MenuTopic]). [subtitle] is
 * the row's line in the iPhone's words (its catalogue key), so both lists explain a page alike.
 */
internal class AllInEntry(val title: String, val icon: ImageVector, val hue: MenuHue, val lab: Boolean = false,
                          val subtitle: String? = null, val onClick: () -> Unit)

/** A titled group of rows in a tab's "All in" list. */
internal class AllInGroup(val title: String, val entries: List<AllInEntry>)

/** A [MoreDest] as an "All in" row, under its own name and symbol. */
@Composable
internal fun MoreDest.allIn(hue: MenuHue, subtitle: String, lab: Boolean = false, onOpen: (MoreDest) -> Unit): AllInEntry =
    AllInEntry(stringResource(titleRes), icon, hue, lab, subtitle) { onOpen(this) }

/**
 * The foot of a tab's start page, as iOS's `ForgeAllInFooter`: the tab's title, then its groups as quiet cards of rows
 * whose symbols carry each entry's menu hue. Empty groups are left out. It stands at the foot of the page, on the canvas
 * and not on the scene, so it takes the canvas ink: scene white was all but invisible under a light Today at night.
 */
@Composable
internal fun ForgeAllInFooter(title: String, groups: List<AllInGroup>) {
    val colors = Forge.colors
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space3), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Text(title, style = Forge.type.headline.copy(fontWeight = FontWeight.Bold), color = colors.text,
             modifier = Modifier.semantics { heading() })
        groups.filter { it.entries.isNotEmpty() }.forEach { group ->
            Text(group.title, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = colors.textSecondary,
                 modifier = Modifier.padding(top = ForgeMetrics.space2, start = ForgeMetrics.space1))
            Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(22.dp)).background(forgeCardSurface(colors.surface))) {
                group.entries.forEach { e ->
                    HealthLinkRow(e.icon, e.hue.symbol(), e.title, e.subtitle?.let {
                        if (e.lab) StudioText.t("From the Lab · %@", StudioText.t(it)) else StudioText.t(it)
                    }, e.onClick)
                }
            }
        }
    }
}

/** A request to open the Log sheet from a tab other than Today, consumed by Today, which owns the sheet. */
internal object ForgeLogRequest {
    var pending by mutableStateOf(false)
}

/**
 * The plus of every tab's header, as iOS's `ForgeTabActions`: the Log sheet. Today owns the sheet, so the plus on
 * another tab moves to Today and opens it there.
 */
@Composable
internal fun HeaderPlusButton() {
    val select = LocalForgeTabSelect.current
    val label = stringResource(R.string.f_log)
    Box(Modifier.size(ForgeMetrics.minHitTarget).clickable(role = Role.Button) {
            ForgeLogRequest.pending = true
            select(ForgeTab.Today)
        }.semantics { contentDescription = label },
        contentAlignment = Alignment.Center) {
        // The same glass circle as the other controls, the glyph in the accent (calm round, 2026-12-18, as iOS).
        HeaderCircle {
            Icon(Icons.Rounded.Add, contentDescription = null, tint = Forge.colors.accent, modifier = Modifier.size(HEADER_GLYPH + 2.dp))
        }
    }
    Spacer(Modifier.size(ForgeMetrics.space1))
}
