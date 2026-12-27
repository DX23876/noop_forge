package com.noop.ui.forge

import android.graphics.Picture
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.noop.R
import androidx.compose.ui.res.stringResource
import com.noop.analytics.BalanceRead
import com.noop.analytics.WeeklyDigest
import com.noop.analytics.WeeklyFocalPoint
import com.noop.analytics.WeeklyMetric
import com.noop.core.StudioText
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.text.NumberFormat

/**
 * The shown week as one picture to share (iOS `WeeklyDigestContent` as `ForgeTrendsView.shareWeek` renders it): its
 * dates, the three means and what stood out. The wearer sees it first; it leaves the phone only through the share sheet.
 *
 * Analysis migration required: no.
 */
@Composable
internal fun WeekPictureSheet(digest: WeeklyDigest, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val recording = remember { Picture() }
    StrengthSheet(StudioText.t("Share recap"), onDismiss, confirm = StudioText.t("Share"),
                  onConfirm = {
                      scope.launch(Dispatchers.Main.immediate + kotlinx.coroutines.NonCancellable) {
                          sharePicture(context, recording, "forge-recap-${digest.weekStart}.png")
                      }
                  }) {
        Column(Modifier.fillMaxWidth().recordInto(recording).background(Forge.colors.canvas).padding(ForgeMetrics.space4),
               verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) { WeekPicture(digest) }
    }
}

@Composable
private fun WeekPicture(digest: WeeklyDigest) {
    val colors = Forge.colors
    ForgeCard(Modifier.fillMaxWidth()) {
        Row(verticalAlignment = Alignment.Bottom) {
            Column(Modifier.weight(1f)) {
                Text(StudioText.t("Week in review"), style = Forge.type.overline, color = colors.textSecondary)
                Text(weekRange(digest.weekStart, digest.weekEnd), style = Forge.type.title2, color = colors.text)
            }
            Text(StudioText.t("%lld/7 days", digest.daysWithData), style = Forge.type.footnote, color = colors.textSecondary)
        }
    }
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        BoxWithConstraints(Modifier.fillMaxWidth().padding(horizontal = HeroRingLayout.horizontalPadding, vertical = ForgeMetrics.space4)) {
            val diameter = HeroRingLayout.diameter(maxWidth)
            Row(Modifier.fillMaxWidth()) {
                val charge = digest.summary(WeeklyMetric.CHARGE)
                WeekRing(R.string.forge_charge, charge,
                         charge?.thisWeek?.takeIf { it.n > 0 }?.mean?.let { colors.chargeRing(it) } ?: colors.charge,
                         OrganicMetric.Charge, diameter, colors.charge, Modifier.weight(1f))
                WeekRing(R.string.forge_effort, digest.summary(WeeklyMetric.EFFORT), colors.effort, OrganicMetric.Effort,
                         diameter, colors.effort, Modifier.weight(1f), rememberEffortFormat())
                WeekRing(R.string.forge_rest, digest.summary(WeeklyMetric.REST), colors.rest, OrganicMetric.Rest,
                         diameter, colors.rest, Modifier.weight(1f))
            }
        }
    }
    if (digest.focalDetails.isNotEmpty()) ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            digest.focalDetails.forEach { point ->
                Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                    Icon(Icons.Rounded.AutoAwesome, null, tint = colors.accent, modifier = Modifier.size(16.dp))
                    Text(point.line(), style = Forge.type.subhead, color = colors.text)
                }
            }
        }
    }
    Text(stringResource(R.string.app_name), style = Forge.type.caption, color = colors.textTertiary)
}

/** The statement in the reader's language (iOS `WeeklyFocalPoint.localizedLine`). */
private fun WeeklyFocalPoint.line(): String = when (this) {
    is WeeklyFocalPoint.Mover -> {
        val label = metric.localizedLabel()
        val amount = percent?.let { NumberFormat.getPercentInstance().format(it / 100.0) } ?: run {
            val number = oneDecimal(points ?: 0.0)
            if (metric.unit.isEmpty()) StudioText.t("%@ points", number) else "$number ${metric.unit}"
        }
        val line = if (rising) StudioText.t("%@ is up %@ on last week (average %lld, was %lld).", label, amount, thisAverage, lastAverage)
                   else StudioText.t("%@ is down %@ on last week (average %lld, was %lld).", label, amount, thisAverage, lastAverage)
        when (goodness) {
            1 -> line + " " + StudioText.t("A good sign.")
            -1 -> line + " " + StudioText.t("Worth a look.")
            else -> line
        }
    }
    is WeeklyFocalPoint.Balance -> when (read) {
        BalanceRead.OVERREACHING -> StudioText.t("Your Effort outpaced your Charge this week. Watch for a dip in recovery.")
        BalanceRead.BALANCED -> StudioText.t("Effort and Charge tracked together this week, a load you can keep up.")
        BalanceRead.UNDERLOADED -> StudioText.t("You carried more Charge than you spent this week, so there is room to push if you want it.")
        BalanceRead.INSUFFICIENT -> StudioText.t("Not enough Effort and Charge days this week to read your balance.")
    }
    is WeeklyFocalPoint.TooEarly -> StudioText.t("Day %lld of this week, too early to compare it with last week.", days)
    is WeeklyFocalPoint.LastWeekSparse -> StudioText.t("Last week has data for only %lld of 7 days, so the comparison is rough.", days)
    is WeeklyFocalPoint.SteadyRest -> StudioText.t("A steady week: Rest held even (±%@ points) and nothing moved much.", oneDecimal(spread))
    WeeklyFocalPoint.Steady -> StudioText.t("A steady week: nothing moved much from last week.")
}

private fun oneDecimal(value: Double): String =
    NumberFormat.getNumberInstance().apply { minimumFractionDigits = 1; maximumFractionDigits = 1 }.format(value)

private fun WeeklyMetric.localizedLabel(): String = when (this) {
    WeeklyMetric.CHARGE -> StudioText.t("Charge")
    WeeklyMetric.EFFORT -> StudioText.t("Effort")
    WeeklyMetric.REST -> StudioText.t("Rest")
    WeeklyMetric.RHR -> StudioText.t("Resting HR")
    WeeklyMetric.HRV -> StudioText.t("HRV")
}
