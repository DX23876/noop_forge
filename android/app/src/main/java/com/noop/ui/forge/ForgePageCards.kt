package com.noop.ui.forge

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ShowChart
import androidx.compose.material.icons.rounded.AccessibilityNew
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.CheckCircleOutline
import androidx.compose.material.icons.rounded.Eco
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.Timer
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import com.noop.core.CoreFood
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.data.DailyMetric
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

/*
 * Cards of other pages on Today (iOS `ForgePageCards.swift`). The wearer can put a card of Training, Nutrition, Sleep or
 * Health on Today: the page's own card on the page's own read, never a copy, so the two can never say different things. A
 * card reads only while it is placed.
 * Analysis migration required: no.
 */

/** A card of another page, stored as the widget's key; the same words as iOS's `ForgePageCard`
 *  (`Tools/test_today_tile_gallery.py` compares the two). [title] and [sub] are keys of the shared catalogue. */
internal enum class PageCard(val raw: String, val title: String, val sub: String, val icon: ImageVector) {
    Enough("training.enough", "Enough this week?", "Wide · active minutes and strength days", Icons.Rounded.CheckCircleOutline),
    Muscles("training.muscles", "Muscles", "Wide · what each muscle has done", Icons.Rounded.AccessibilityNew),
    Nutrients("food.nutrients", "Nutrients", "Wide · your pinned nutrients today", Icons.Rounded.Eco),
    Fasting("food.fasting", "Fasting timer", "Wide · start and end a fast", Icons.Rounded.Timer),
    Balance("sleep.balance", "Sleep balance", "Wide · hours slept against your need", Icons.Rounded.MonitorWeight),
    Bedtime("sleep.bedtime", "Steady bedtime", "Wide · how steady your bedtime is", Icons.Rounded.Schedule),
    FreeDays("sleep.freeDays", "Free days and work days", "Wide · your nights before free days", Icons.Rounded.CalendarMonth),
    Week("health.week", "Trends", "Wide · Charge, Effort and Rest as rings", Icons.AutoMirrored.Rounded.ShowChart);

    companion object { fun of(raw: String?) = entries.firstOrNull { it.raw == raw } }
}

/** One of those cards as Today draws it. A key of a newer build draws nothing. */
@Composable
internal fun PageCardView(key: String?, days: List<DailyMetric>, onOpen: (TileTarget) -> Unit) {
    val card = PageCard.of(key)
    val tap = { card?.let { onOpen(TileTargets.pageCard(it)) } ?: Unit }
    when (card) {
        PageCard.Enough -> EnoughOnToday()
        PageCard.Muscles -> MusclesOnToday(tap)
        PageCard.Nutrients -> NutrientsOnToday(tap)
        PageCard.Fasting -> FoodFastingCard(undo = null, pageRevision = Unit)
        PageCard.Balance -> SleepBalanceOnToday()
        PageCard.Bedtime -> ForgeBedtimeRegularityCard()
        PageCard.FreeDays -> ForgeFreeDaySleepCard(placed = true)
        PageCard.Week -> HealthWeekInRings(days, tap)
        null -> Unit
    }
}

/** A card's place while its page's read is still out ([text] null), or its one line while there is nothing yet. */
@Composable
private fun PageCardWaiting(card: PageCard, text: String?) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Text(StudioText.t(card.title), style = Forge.type.headline, color = Forge.colors.text)
            if (text == null) ForgeLinesLoading() else Text(text, style = Forge.type.body, color = Forge.colors.textSecondary)
        }
    }
}

@Composable
private fun EnoughOnToday() {
    var changed by remember { mutableIntStateOf(0) }
    val guidance = rememberTrainingGuidance(changed)
    when {
        guidance == null -> PageCardWaiting(PageCard.Enough, null)
        guidance.thisWeek == null -> PageCardWaiting(PageCard.Enough, StudioText.t("Workouts you record or import appear here."))
        else -> ForgeCard(Modifier.fillMaxWidth()) { ForgeEnoughCard(guidance, embedded = true, onChanged = { changed++ }) }
    }
}

/** On the snapshot the Training tab reads and keeps. */
@Composable
private fun MusclesOnToday(onOpen: () -> Unit) {
    val context = LocalContext.current
    var snapshot by remember { mutableStateOf(ForgeTabCache.get<CoreTraining.Snapshot>("training.snapshot")) }
    val revision = rememberDataKey("strength", "workouts", "soreness", "profile", "daily")
    LaunchedEffect(revision) {
        val dismissed = withContext(Dispatchers.IO) { dismissedTrainingWorkouts(context) }
        snapshot = ForgeTabCache.put("training.snapshot", core(context) { CoreTraining.snapshot(dismissed) })
    }
    val s = snapshot ?: return PageCardWaiting(PageCard.Muscles, null)
    ForgeCard(Modifier.fillMaxWidth()) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            Column(Modifier.clickable(role = Role.Button, onClick = onOpen)) {
                ForgeTileHeader(StudioText.t(PageCard.Muscles.title), PageCard.Muscles.icon, Forge.colors.trainingAccent)
            }
            MuscleAnalyticsSurface(s.muscles, compact = true) { _, _ -> onOpen() }
        }
    }
}

/** Nutrition's pinned nutrients for today; null rows while nothing was read, none while nothing was logged. */
@Composable
private fun NutrientsOnToday(onOpen: () -> Unit) {
    val context = LocalContext.current
    val today = com.noop.ui.logicalDayKeyNow()
    val revision = rememberDataKey("food", "body", "profile")
    val goal = rememberNutritionReading()?.goalKcal
    val key = "today.w.nutrients.$today"
    val report by produceCachedState<CoreFood.NutrientReport?>(key, null, revision to goal) {
        withContext(Dispatchers.IO) {
            val p = com.noop.ui.ProfileStore.from(context)
            runCatching { CoreFood.nutrients(today, p.sex, p.age, p.weightKg, p.heightCm, goal, span = "day") }.getOrNull()
        }
    }
    val logged = report?.rows?.any { it.today > 0 } == true
    ForgeCard(Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onOpen)) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
            ForgeTileHeader(StudioText.t(PageCard.Nutrients.title), PageCard.Nutrients.icon, Forge.colors.food)
            when {
                logged -> FoodPinnedRows(report, foodPinned(context))
                ForgeTabCache.isRead(key) -> Text(StudioText.t("Nothing logged today"), style = Forge.type.body, color = Forge.colors.textSecondary)
                else -> ForgeLinesLoading(lines = 3)
            }
        }
    }
}

/** Sleep's balance, and its own page over the tabs. */
@Composable
private fun SleepBalanceOnToday() {
    var open by remember { mutableStateOf(false) }
    SleepDebtLedger { open = true }
    if (open) ForgeOverlayPage(onDismiss = { open = false }) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            BackHandler { open = false }
            ForgeSleepDebtPage(onBack = { open = false })
        }
    }
}
