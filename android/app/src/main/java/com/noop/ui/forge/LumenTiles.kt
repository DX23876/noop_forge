package com.noop.ui.forge

import androidx.compose.ui.graphics.Color
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import com.noop.R
import com.noop.alarm.WindDownStore
import com.noop.core.CoreEnergyDetail
import com.noop.core.CoreForgeDisplay
import com.noop.core.CoreLumen
import com.noop.core.CoreRead
import com.noop.core.CoreScoreDay
import com.noop.core.CoreStress
import com.noop.core.CoreTile
import com.noop.notif.CyclePagePrefs
import com.noop.ui.AppViewModel
import com.noop.ui.NoopPrefs
import com.noop.ui.StressBand
import com.noop.ui.UnitFormatter
import com.noop.ui.UnitPrefs
import com.noop.ui.logicalDayKeyNow
import com.noop.ui.logicalDayNow
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.time.ZoneId

// Analysis migration required: no. Presentation of stored values; the two derived facts come from the core.

/** What a tile draws: its title and line, the accessory, and a tint or a beat where the figure changes them. */
private data class LumenFace(val title: String, val subtitle: String,
                             val accessory: LumenAccessory = LumenAccessory.None,
                             val tint: Color? = null, val beat: Int? = null, val due: Boolean = false)

/**
 * One half-width tile of the Lumen set (iOS `LumenTileView`), bound to the figure the page it opens reads: the rings'
 * own values for Charge, Effort and Rest ([LocalLumenRings]), `CoreTile.history` for steps, weight and sleep debt (as
 * the measure tiles), the energy, nutrition, stress and cycle readers of their pages. Each read opens on what it held
 * when Today was last shown and reads again on a data change.
 */
@Composable
internal fun LumenTile(piece: LumenPiece, viewModel: AppViewModel, nav: LumenNav) {
    var score by remember { mutableStateOf<CoreScoreDay.Kind?>(null) }
    var cycleOpen by remember { mutableStateOf(false) }
    var energyOpen by remember { mutableStateOf(false) }
    val rings = LocalLumenRings.current
    val face = when (piece) {
        LumenPiece.Heart -> heartFace(viewModel)
        LumenPiece.Effort -> effortFace(rings)
        LumenPiece.Charge -> chargeFace(rings)
        LumenPiece.Sleep -> sleepFace(rings)
        LumenPiece.Steps -> stepsFace()
        LumenPiece.Calories -> caloriesFace()
        LumenPiece.Stress -> stressFace()
        LumenPiece.Bedtime -> bedtimeFace(viewModel)
        LumenPiece.Debt -> debtFace()
        LumenPiece.Workout -> workoutFace()
        LumenPiece.Weight -> weightFace()
        LumenPiece.Cycle -> cycleFace(viewModel)
        LumenPiece.Food -> foodFace()
        LumenPiece.Breathe -> LumenFace(stringResource(R.string.lumen_t_breathe), stringResource(R.string.lumen_two_minutes))
        LumenPiece.Rhythm -> LumenFace(stringResource(R.string.lumen_rhythm), stringResource(R.string.lumen_rhythm_sub))
        else -> LumenFace("—", lumenGalleryTitle(piece))
    }
    val stepsLabel = stringResource(R.string.lumen_t_steps)
    val debtLabel = stringResource(R.string.lumen_debt_label)
    LumenSlotTile(piece.icon, face.tint ?: piece.tint, face.title, face.subtitle, face.accessory, face.beat,
                  dimmed = face.title == "—", due = face.due) {
        when (piece) {
            LumenPiece.Heart -> nav.openDest(MoreDest.Live)
            LumenPiece.Effort -> score = CoreScoreDay.Kind.Effort
            LumenPiece.Charge -> score = CoreScoreDay.Kind.Charge
            LumenPiece.Sleep -> score = CoreScoreDay.Kind.Rest
            LumenPiece.Steps -> nav.openMeasure("steps", stepsLabel)
            LumenPiece.Debt -> nav.openMeasure("sleep_debt_min", debtLabel)
            LumenPiece.Weight -> nav.openDest(MoreDest.Weight)
            LumenPiece.Calories -> energyOpen = true
            LumenPiece.Stress -> nav.openDest(MoreDest.Stress)
            LumenPiece.Bedtime -> nav.openDest(MoreDest.Alarms)
            LumenPiece.Workout -> nav.openDest(MoreDest.WeekPlan)
            LumenPiece.Cycle -> cycleOpen = true
            LumenPiece.Breathe -> nav.openDest(MoreDest.Breathe)
            LumenPiece.Food -> nav.openDest(MoreDest.Food)
            LumenPiece.Rhythm -> nav.openDest(MoreDest.RhythmAge)
            else -> Unit
        }
    }
    score?.let { kind -> LumenScorePage(kind, viewModel, rings.rest) { score = null } }
    if (cycleOpen) ForgeCycleOverlay(viewModel, onDismiss = { cycleOpen = false })
    if (energyOpen) LumenEnergyPage { energyOpen = false }
}

/**
 * A score's own page, as the rings open it (`Hero` in ForgeToday): Charge, Effort with today's own Charge, or Rest at
 * [rest]; History opens its trend.
 */
@Composable
internal fun LumenScorePage(kind: CoreScoreDay.Kind, viewModel: AppViewModel, rest: Double?, onDismiss: () -> Unit) {
    val rings = LocalLumenRings.current
    var history by remember { mutableStateOf<CoreRead.Metric?>(null) }
    ForgeOverlayPage(onDismiss = onDismiss) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) {
            androidx.activity.compose.BackHandler(onBack = onDismiss)
            ForgeScoreDayHost(kind, viewModel, onBack = onDismiss) {
                when (kind) {
                    CoreScoreDay.Kind.Charge -> ForgeChargePage(viewModel, onBack = onDismiss,
                                                                onHistory = { history = CoreRead.Metric.Charge })
                    CoreScoreDay.Kind.Effort -> ForgeEffortPage(viewModel, rings.effortStored, rings.ownCharge, onBack = onDismiss,
                                                                onHistory = { history = CoreRead.Metric.Effort })
                    else -> ForgeRestPage(viewModel, rest, onBack = onDismiss, onHistory = { history = CoreRead.Metric.Rest },
                                          carriedCaption = rings.restCaption)
                }
            }
        }
    }
    ForgeMetricDetail(history, viewModel) { history = null }
}

/** The Energy page the Today energy card opens. */
@Composable
internal fun LumenEnergyPage(onDismiss: () -> Unit) {
    ForgeOverlayPage(onDismiss = onDismiss) {
        ForgeSceneBackdrop(ForgeBackdrop.Sky) { ForgeEnergyDetailPage(onBack = onDismiss) }
    }
}

// MARK: - Shared reads

/** Today's energy summary through the Today energy card's own read and cache (`TodayEnergy`). */
@Composable
internal fun rememberLumenEnergy(): Pair<CoreEnergyDetail.Summary?, Boolean> {
    val context = LocalContext.current
    val key = "today.w.energy.${logicalDayNow()}"
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val summary by produceCachedState<CoreEnergyDetail.Summary?>(key, null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context); CoreEnergyDetail.today(context, dismissedTrainingWorkouts(context))
        }
    }
    return summary to ForgeTabCache.isRead(key)
}

/** Today's stress: the stretch scored as "now", the high minutes so far and the hourly curve (iOS `LumenStress.summary`). */
internal data class LumenStressRead(val now: Double?, val highMinutes: Int, val timeline: List<com.noop.analytics.DaytimeStress.HourPoint>)

/**
 * Today's stress through the one curve the Stress page draws (`CoreStress.day`) and the one summary the day-heart card
 * prints from it (`CoreForgeDisplay.daySummary`), read once for the tile, the row and the card together.
 */
@Composable
internal fun rememberLumenStress(): LumenStressRead? {
    val context = LocalContext.current
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val read by produceCachedState<LumenStressRead?>("lumen.stress.${logicalDayNow()}", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val timeline = CoreStress.day(NoopPrefs.stressPersonalBaseline(context))?.result?.timeline.orEmpty()
            val s = CoreForgeDisplay.daySummary(emptyList(), null, null, null, timeline.map { it.startTs to it.level },
                                                System.currentTimeMillis() / 1000)
            LumenStressRead(s?.stressNow, s?.highStressMinutes ?: 0, timeline)
        }
    }
    return read
}

/** The stress step's colour on a card: low, medium, high, by the Stress page's own bands ([StressBand]). */
internal fun lumenStressColor(level: Double): androidx.compose.ui.graphics.Color = when (StressBand.forScore(level)) {
    StressBand.Low -> LumenPalette.stressLow
    StressBand.Medium -> LumenPalette.stressMedium
    StressBand.High -> LumenPalette.stressHigh
}

// MARK: - Faces

@Composable
private fun heartFace(viewModel: AppViewModel): LumenFace {
    val context = LocalContext.current
    val label = stringResource(R.string.lumen_t_big_heart)
    val live by viewModel.live.collectAsState()
    val bpm = live.heartRate?.takeIf { live.connected && it > 0 }
    // Today's last stored beat, the five-minute means the day's heart trace reads (`CoreRead.heartRate`).
    val key = "lumen.heart.${LocalDate.now()}"
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val last by produceCachedState<CoreRead.HeartPoint?>(key, null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val midnight = LocalDate.now().atStartOfDay(ZoneId.systemDefault()).toEpochSecond()
            CoreRead.heartRate(midnight, System.currentTimeMillis() / 1000).lastOrNull()
        }
    }
    if (bpm != null) return LumenFace(stringResource(R.string.lumen_bpm, bpm), label, LumenAccessory.Live, beat = bpm)
    last?.let { return LumenFace(stringResource(R.string.lumen_bpm, Math.round(it.bpm).toInt()),
                                 stringResource(R.string.lumen_at, lumenClock(it.ts))) }
    if (!ForgeTabCache.isRead(key)) return LumenFace("—", label)
    return LumenFace("—", stringResource(R.string.lumen_strap_off))
}

@Composable
private fun effortFace(rings: LumenRings): LumenFace {
    val label = stringResource(R.string.lumen_t_effort)
    val format = rememberEffortFormat()
    // Asked every time, as the rings ask it, so the target is resolved once the guidance comes.
    val target = todayEffortTarget(rings.ownCharge)
    val stored = rings.effortStored ?: return LumenFace("—", label)
    val text = format(stored)
    if (target == null) return LumenFace(text, label, LumenAccessory.Progress(stored / 100))
    val line = when (effortTargetWord(stored, target)) {
        R.string.forge_a_below_target -> stringResource(R.string.lumen_target, format(target.start), format(target.endInclusive))
        R.string.forge_a_above_target -> stringResource(R.string.lumen_past_target)
        else -> stringResource(R.string.lumen_on_target)
    }
    return LumenFace(text, line, LumenAccessory.Target(stored / 100, lumenShare(target.start / 100),
                                                       lumenShare(target.endInclusive / 100)))
}

@Composable
private fun chargeFace(rings: LumenRings): LumenFace {
    val label = stringResource(R.string.forge_charge)
    val charge = rings.charge?.takeIf { rings.ready } ?: return LumenFace("—", label)
    return LumenFace(stringResource(R.string.lumen_percent, Math.round(charge).toInt()), label, LumenAccessory.Progress(charge / 100))
}

@Composable
private fun sleepFace(rings: LumenRings): LumenFace {
    val label = stringResource(R.string.lumen_t_sleep)
    // The newest night of the last three days, the one the Last night card reads.
    val night = rememberLastNight(lastNightKey())
    val m = night?.minutes ?: return LumenFace("—", label)
    val asleep = Math.round((m["deep"] ?: 0.0) + (m["light"] ?: 0.0) + (m["rem"] ?: 0.0)).toDouble()
    return LumenFace(lumenDuration(asleep), label, LumenAccessory.Progress((rings.rest ?: 0.0) / 100))
}

@Composable
private fun stepsFace(): LumenFace {
    val context = LocalContext.current
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val today = logicalDayKeyNow()
    val facts by produceCachedState<CoreLumen.TileFacts?>("lumen.steps.$today", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreLumen.tileFacts(CoreTile.history("steps"), today, CoreTile.History.none, "", "")
        }
    }
    val steps = facts?.todaySteps ?: return LumenFace("—", stringResource(R.string.lumen_steps_today))
    val usual = facts?.usualSteps ?: return LumenFace(lumenGrouped(steps), stringResource(R.string.lumen_steps_today))
    return LumenFace(lumenGrouped(steps), stringResource(R.string.lumen_t_steps),
                     LumenAccessory.Progress(Math.round(steps) / maxOf(1.0, Math.round(usual).toDouble())))
}

@Composable
private fun caloriesFace(): LumenFace {
    val burned = rememberLumenEnergy().first?.total ?: return LumenFace("—", stringResource(R.string.lumen_kcal_today))
    return LumenFace(lumenGrouped(burned), stringResource(R.string.lumen_kcal_so_far))
}

@Composable
private fun stressFace(): LumenFace {
    val label = stringResource(R.string.lumen_t_stress)
    val level = rememberLumenStress()?.now ?: return LumenFace("—", label)
    val band = StressBand.forScore(level)
    return LumenFace(band.title, label, tint = LumenPalette.stressSteps[band.ordinal])
}

@Composable
private fun bedtimeFace(viewModel: AppViewModel): LumenFace {
    val context = LocalContext.current
    var now by remember { mutableLongStateOf(System.currentTimeMillis() / 1000) }
    LaunchedEffect(Unit) { while (true) { delay(60_000); now = System.currentTimeMillis() / 1000 } }
    // The Tonight card's own reading: the Sleep tab's wake time less the sleep need.
    val need = remember(now) { WindDownStore.from(context).sleepNeedMinutes }
    val bed = rememberTomorrowWake(viewModel).minusMinutes(need.toLong())
    val title = bed.format(rememberClockFormatter())
    val minutes = (bed.toEpochSecond() - now) / 60
    // Within four hours the tile says what the Tonight card says, in its words and rounding.
    if (minutes > 4 * 60) return LumenFace(title, stringResource(R.string.lumen_t_bedtime))
    return LumenFace(title, tonightBedLine(bed.toEpochSecond(), now, need), due = minutes <= 90)
}

@Composable
private fun debtFace(): LumenFace {
    val context = LocalContext.current
    val label = stringResource(R.string.lumen_debt_label)
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val debt by produceCachedState<Double?>("lumen.debt.${logicalDayNow()}", null, coreRevision) {
        withContext(Dispatchers.IO) { CoreRead.open(context); CoreTile.history("sleep_debt_min").values.lastOrNull() }
    }
    return debt?.let { LumenFace(lumenDuration(it), label) } ?: LumenFace("—", label)
}

/**
 * Today's planned routine by name, the one the next-session card names for today (`plannedRoutine`): null until read,
 * "" for a day without one. Shared by the workout tile and the session card.
 */
@Composable
internal fun rememberLumenRoutine(): String? {
    val context = LocalContext.current
    val coreRevision = rememberDataKey("strength", "workouts", "profile")
    val routine by produceCachedState<String?>("lumen.routine.${logicalDayNow()}", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val s = com.noop.core.CoreTraining.snapshot(days = 14) ?: return@withContext null
            plannedRoutine(s, logicalDayNow())?.title ?: ""
        }
    }
    return routine
}

@Composable
private fun workoutFace(): LumenFace {
    val r = rememberLumenRoutine() ?: return LumenFace("—", stringResource(R.string.lumen_t_workout))
    if (r.isNotEmpty()) return LumenFace(r, stringResource(R.string.lumen_today))
    return LumenFace(stringResource(R.string.lumen_rest_day), stringResource(R.string.lumen_no_plan))
}

/** The latest weight in kilograms and its thirty-day change, from the weight tile's own history. */
private data class LumenWeight(val latestKg: Double?, val changeKg: Double?)

@Composable
private fun weightFace(): LumenFace {
    val context = LocalContext.current
    val system = UnitPrefs.system(context)
    val coreRevision by com.noop.core.CoreShadow.dataRevision.collectAsState()
    val read by produceCachedState<LumenWeight?>("lumen.weight.${LocalDate.now()}", null, coreRevision) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            val today = LocalDate.now()
            val history = CoreTile.history("weight", from = today.minusDays(120).toString())
            val facts = CoreLumen.tileFacts(CoreTile.History.none, "", history, today.minusDays(30).toString(),
                                            today.minusDays(45).toString())
            LumenWeight(history.values.lastOrNull(), facts?.weightChange)
        }
    }
    val latest = read?.latestKg ?: return LumenFace("—", stringResource(R.string.lumen_log_weight))
    val title = UnitFormatter.massFromKilograms(latest, system)
    val change = read?.changeKg ?: return LumenFace(title, stringResource(R.string.lumen_t_weight))
    val shown = UnitFormatter.mass(change, system)
    val figure = String.format(java.util.Locale.getDefault(), "%.1f", kotlin.math.abs(shown))
    return LumenFace(title, stringResource(R.string.lumen_weight_change, lumenSign(shown), figure))
}

@Composable
private fun cycleFace(viewModel: AppViewModel): LumenFace {
    val context = LocalContext.current
    // The phase and cycle day the cycle card and page read (`rememberCycle`).
    val loaded = rememberCycle(viewModel, 0, showFertile = remember { CyclePagePrefs.showFertile(context) })
    val snap = loaded?.snap
    if (snap == null || loaded?.starts.isNullOrEmpty()) {
        return LumenFace(stringResource(R.string.lumen_learning), stringResource(R.string.lumen_t_cycle))
    }
    return LumenFace(snap.phase?.let { stringResource(it.title) } ?: stringResource(R.string.lumen_learning),
                     snap.cycleDayText.text())
}

@Composable
private fun foodFace(): LumenFace {
    // The Food tile's own reading, with the goal the core resolves for the Food page.
    val reading = rememberNutritionReading(0)
    val goal = reading?.goalKcal ?: return LumenFace("—", stringResource(R.string.lumen_t_food))
    val left = goal - (reading.eatenKcal ?: 0.0)
    if (left < 0) return LumenFace(stringResource(R.string.lumen_kcal, lumenGrouped(-left)), stringResource(R.string.lumen_over_goal),
                                   LumenAccessory.Progress(1.0), tint = LumenPalette.foodOver)
    return LumenFace(stringResource(R.string.lumen_kcal, lumenGrouped(left)), stringResource(R.string.lumen_left_today),
                     LumenAccessory.Progress(reading.eatenShare ?: 0.0))
}
