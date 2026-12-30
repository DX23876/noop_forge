package com.noop.ui.forge

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.core.CoreGoals
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

private fun badgeDate(day: String): String = runCatching {
    LocalDate.parse(day).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.getDefault()))
}.getOrDefault(day)

private fun steps(value: Int): String = java.text.NumberFormat.getIntegerInstance(Locale.getDefault()).format(value)

/**
 * The growing medals and the personal records (iOS `GoalBadgesView`). The core works both out from the wearer's own data and words
 * them; this only draws.
 */
@Composable
internal fun GoalBadgesPage(motivation: CoreGoals.Motivation?, read: Boolean, onBack: () -> Unit) {
    // Opening the page counts as seeing every earned badge, as on iOS.
    LaunchedEffect(motivation?.earnedIds) {
        val ids = motivation?.earnedIds.orEmpty()
        if (ids.isNotEmpty()) withContext(Dispatchers.IO) { CoreGoals.changeMotivation(seen = ids) }
    }
    SettingsColumn {
        PageTitle(stringResource(R.string.forge_gm_achievements), onBack)
        Text(stringResource(R.string.forge_gm_page_subtitle), style = Forge.type.subhead, color = Forge.sceneInk.secondary)
        val m = motivation ?: run {
            if (!read) ForgePageLoading()
            else Text(StudioText.t("Medals are switched off in the goal settings."), style = Forge.type.footnote, color = Forge.sceneInk.secondary)
            return@SettingsColumn
        }
        MedalCollection()
        GoalSectionHeader(stringResource(R.string.forge_gm_records))
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius) {
            m.bestStepDay?.let { RecordLine(stringResource(R.string.forge_gm_best_day),
                                            stringResource(R.string.forge_gm_steps, steps(it)), m.bestStepDayOn) }
            m.bestStepWeek?.let { RecordLine(stringResource(R.string.forge_gm_best_week),
                                             stringResource(R.string.forge_gm_steps, steps(it)), m.bestStepWeekStart) }
            m.mostWorkoutsWeek?.let { RecordLine(stringResource(R.string.forge_gm_most_workouts), "$it", m.mostWorkoutsWeekStart) }
            if (m.longestStepStreak > 0) {
                RecordLine(stringResource(R.string.forge_gm_longest), stringResource(R.string.forge_gm_days, m.longestStepStreak), null)
            }
            if (m.bestStepDay == null && m.mostWorkoutsWeek == null) {
                Text(stringResource(R.string.forge_gm_records_empty), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }
}

@Composable
private fun RecordLine(label: String, value: String, day: String?) {
    Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Rounded.EmojiEvents, contentDescription = null, tint = ForgeTokens.StrandPalette.statusWarningForeground.resolve(),
             modifier = Modifier.size(20.dp))
        Spacer(Modifier.width(ForgeMetrics.space3))
        Column(Modifier.weight(1f)) {
            Text(label, style = Forge.type.footnote, color = Forge.colors.text)
            day?.let { Text(badgeDate(it), style = Forge.type.caption, color = Forge.colors.textTertiary) }
        }
        Text(value, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold), color = Forge.colors.text)
    }
}
