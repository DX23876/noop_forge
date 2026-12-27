package com.noop.ui.forge

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.noop.core.CoreWhatIsComing
import com.noop.ui.ProfileStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/** What is still coming in the first weeks: the page the first-week message on Today opens (iOS `ForgeWhatIsComingPage`). */
@Composable
internal fun ForgeWhatIsComingPage(onBack: () -> Unit) {
    val context = LocalContext.current
    val revision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val page by produceState<CoreWhatIsComing.Page?>(null, revision) {
        value = withContext(Dispatchers.IO) { CoreWhatIsComing.read(ProfileStore.from(context.applicationContext).sex) }
    }
    SettingsColumn {
        PageTitle(page?.title.orEmpty(), onBack)
        val shown = page ?: return@SettingsColumn
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
            Column {
                shown.rows.forEachIndexed { i, row ->
                    if (i > 0) HorizontalDivider(color = Forge.colors.border)
                    WhatIsComingRow(row)
                }
            }
        }
        Text(shown.footer, style = Forge.type.caption, color = Forge.colors.textSecondary)
    }
}

@Composable
private fun WhatIsComingRow(row: CoreWhatIsComing.Row) {
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth().padding(vertical = 12.dp).semantics(mergeDescendants = true) {},
        horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(row.name, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
            Text(row.detail, style = Forge.type.caption, color = colors.textSecondary)
        }
        if (row.ready) Icon(Icons.Rounded.Check, contentDescription = null, tint = colors.accent, modifier = Modifier.size(16.dp))
        Text(row.status, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), textAlign = TextAlign.End,
             color = if (row.ready) colors.accent else colors.text)
    }
}
