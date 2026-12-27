package com.noop.ui.forge

import com.noop.ui.DashboardCard

/**
 * Where a tile or card leads, as the iPhone's `TileTarget` names it. Which tile goes where is one table for both phones
 * (`Strand/Data/TileTargets.swift`); [TileTargets] keeps Android's copy, held against it by
 * `tile_targets.json` (`TileTargetsTest`).
 */
internal sealed interface TileTarget {
    /** The target as the shared table writes it. */
    val text: String

    /** A page of the app's list of pages. */
    data class Page(val dest: MoreDest) : TileTarget { override val text get() = "page:${dest.page}" }
    /** One measure's page, by its catalogue key. */
    data class Measure(val key: String) : TileTarget { override val text get() = "measure:$key" }
    data object Effort : TileTarget { override val text = "effort" }
    data object Rest : TileTarget { override val text = "rest" }
    data object Battery : TileTarget { override val text = "battery" }
    data object SleepBalance : TileTarget { override val text = "sleepBalance" }
    data object Sleep : TileTarget { override val text = "sleep" }
    /** The session the card shows, else the list of workouts. */
    data object LatestWorkout : TileTarget { override val text = "latestWorkout" }
    /** Today's session: the recorded workout, else the planned routine, else Training. */
    data object TodaysSession : TileTarget { override val text = "todaysSession" }
    /** The day as one line; Android has no such page, so its card is not offered ([DashboardCard.offered]). */
    data object Coupled : TileTarget { override val text = "coupled" }
    /** The card is used where it stands and opens nothing. */
    data object Here : TileTarget { override val text = "here" }
}

/** Every `when` names all of its tiles, so a new one does not compile before it has a place to lead to. */
internal object TileTargets {
    fun card(kind: TodayWidget.Kind, wide: Boolean = false): TileTarget? = when (kind) {
        TodayWidget.Kind.TrainingLoad -> TileTarget.Page(MoreDest.TrainingLoad)
        TodayWidget.Kind.Goals -> TileTarget.Page(MoreDest.Goals)
        TodayWidget.Kind.Energy -> TileTarget.Page(MoreDest.EnergyDay)
        TodayWidget.Kind.Water -> TileTarget.Page(MoreDest.Hydration)
        TodayWidget.Kind.LiveHeart -> TileTarget.Page(if (wide) MoreDest.HeartDay else MoreDest.Live)
        TodayWidget.Kind.Momentum -> TileTarget.Page(MoreDest.Momentum)
        TodayWidget.Kind.LastNight, TodayWidget.Kind.SleepWeek -> TileTarget.Rest
        TodayWidget.Kind.WeekPlan -> TileTarget.Page(MoreDest.WeekPlan)
        TodayWidget.Kind.CoachNote -> TileTarget.Page(MoreDest.Coach)
        TodayWidget.Kind.AgeLess -> TileTarget.Page(MoreDest.AgeLess)
        TodayWidget.Kind.LastWorkout -> TileTarget.LatestWorkout
        TodayWidget.Kind.Cycle -> TileTarget.Page(MoreDest.Cycle)
        TodayWidget.Kind.Tonight -> TileTarget.Page(MoreDest.Alarms)
        TodayWidget.Kind.Breathe -> TileTarget.Page(MoreDest.Breathe)
        TodayWidget.Kind.NextSession -> TileTarget.Page(MoreDest.Strength)
        TodayWidget.Kind.Changes -> TileTarget.Page(MoreDest.Trends)
        TodayWidget.Kind.WhatWorks -> TileTarget.Page(MoreDest.Insights)
        TodayWidget.Kind.Strap -> TileTarget.Battery
        TodayWidget.Kind.DietGoal, TodayWidget.Kind.Nutrition -> TileTarget.Page(MoreDest.Food)
        TodayWidget.Kind.DayHeart -> TileTarget.Page(MoreDest.HeartDay)
        // Named by their key: [measure], [piece], [pageCard].
        TodayWidget.Kind.Measure, TodayWidget.Kind.Lumen, TodayWidget.Kind.Page -> null
    }

    fun pageCard(card: PageCard): TileTarget = when (card) {
        PageCard.Enough, PageCard.Fasting, PageCard.Bedtime, PageCard.FreeDays -> TileTarget.Here
        PageCard.Muscles -> TileTarget.Page(MoreDest.Muscles)
        PageCard.Nutrients -> TileTarget.Page(MoreDest.Food)
        PageCard.Balance -> TileTarget.SleepBalance
        PageCard.Week -> TileTarget.Page(MoreDest.Trends)
    }

    fun piece(piece: LumenPiece): TileTarget = when (piece) {
        LumenPiece.Heart, LumenPiece.BigHeart -> TileTarget.Page(MoreDest.Live)
        LumenPiece.Effort -> TileTarget.Effort
        LumenPiece.Steps -> TileTarget.Measure("steps")
        LumenPiece.Calories, LumenPiece.Energy -> TileTarget.Page(MoreDest.EnergyDay)
        LumenPiece.Stress, LumenPiece.StressRow, LumenPiece.StressCard -> TileTarget.Page(MoreDest.Stress)
        LumenPiece.Bedtime -> TileTarget.Page(MoreDest.Alarms)
        LumenPiece.Debt -> TileTarget.Measure("sleep_debt_min")
        LumenPiece.Workout -> TileTarget.Page(MoreDest.WeekPlan)
        LumenPiece.Weight -> TileTarget.Page(MoreDest.Weight)
        LumenPiece.Cycle -> TileTarget.Page(MoreDest.Cycle)
        LumenPiece.Breathe, LumenPiece.Orb -> TileTarget.Page(MoreDest.Breathe)
        LumenPiece.Charge -> TileTarget.Page(MoreDest.Charge)
        LumenPiece.Sleep, LumenPiece.LastNight, LumenPiece.RestRow -> TileTarget.Rest
        LumenPiece.Food -> TileTarget.Page(MoreDest.Food)
        LumenPiece.Rhythm -> TileTarget.Page(MoreDest.RhythmAge)
        LumenPiece.Day, LumenPiece.HeartRow -> TileTarget.Page(MoreDest.HeartDay)
        LumenPiece.Session -> TileTarget.TodaysSession
        LumenPiece.Coach -> TileTarget.Page(MoreDest.Coach)
        LumenPiece.VitalsRow -> TileTarget.Page(MoreDest.Vitals)
    }

    /** The Health tab's tiles, by [VitalTilePrefs]'s keys; null for a key it does not offer. */
    fun vital(key: String): TileTarget? = when (key) {
        "ageless" -> TileTarget.Page(MoreDest.AgeLess)
        "resp" -> measure("resp_rate")
        "skin" -> measure("skin_temp")
        "hrv", "rhr", "spo2", "vo2max", "weight", "stress", "steps" -> measure(key)
        else -> null
    }

    fun dashboard(card: DashboardCard): TileTarget = when (card) {
        DashboardCard.HRV -> measure("hrv")
        DashboardCard.RESTING_HR -> measure("rhr")
        DashboardCard.RESPIRATORY -> measure("resp_rate")
        DashboardCard.STEPS, DashboardCard.STEPS_AVERAGE_30 -> measure("steps")
        DashboardCard.STRESS -> measure("stress")
        DashboardCard.FITNESS_AGE -> measure("fitness_age")
        DashboardCard.VO2MAX -> measure("vo2max")
        DashboardCard.VITALITY -> measure("vitality")
        DashboardCard.BLOOD_OXYGEN -> measure("spo2")
        DashboardCard.SKIN_TEMP -> measure("skin_temp")
        DashboardCard.SLEEP -> TileTarget.Sleep
        DashboardCard.CALORIES -> TileTarget.Page(MoreDest.EnergyDay)
        DashboardCard.HYDRATION -> TileTarget.Page(MoreDest.Hydration)
        DashboardCard.COUPLED -> TileTarget.Coupled
        DashboardCard.WEIGHT -> measure("weight")
        DashboardCard.COACH -> TileTarget.Page(MoreDest.Coach)
    }

    /** A measure's tile, by its catalogue key. */
    fun measure(key: String): TileTarget = when (key) {
        "weight" -> TileTarget.Page(MoreDest.Weight)
        "stress" -> TileTarget.Page(MoreDest.Stress)
        "mood" -> TileTarget.Page(MoreDest.Mood)
        // The day's whole burn, which the Calories tile and the Energy page state.
        "energy_kcal" -> TileTarget.Page(MoreDest.EnergyDay)
        else -> TileTarget.Measure(key)
    }

    /** The measure behind a tile's stored key: Android's Calories tile states the whole burn, not the active part alone. */
    fun shownMeasure(storedKey: String): String =
        if (storedKey == com.noop.ui.KeyMetric.CALORIES.raw) "energy_kcal"
        else com.noop.ui.KeyMetric.fromRaw(storedKey)?.catalogKey() ?: storedKey
}
