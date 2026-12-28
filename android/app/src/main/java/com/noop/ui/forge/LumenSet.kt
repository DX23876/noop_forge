package com.noop.ui.forge

import androidx.compose.ui.graphics.Color
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.material.icons.outlined.ChatBubbleOutline
import androidx.compose.material.icons.outlined.LocalFireDepartment
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.BubbleChart
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FavoriteBorder
import com.noop.ui.Dumbbell
import androidx.compose.material.icons.rounded.FlashOn
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.KingBed
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.NightsStay
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.TripOrigin
import androidx.compose.material.icons.rounded.WbTwilight
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.R
import com.noop.ui.AppViewModel

// Analysis migration required: no. Presentation of the Lumen theme's Today set; nothing is stored or rescored.

/** The id a theme names its Today set by (`Theme.widgetSet`). */
internal const val LUMEN_SET_ID = "lumen"

/** The same pieces in the Forge theme's own colours ([LumenTones.forgeLight], [LumenTones.forgeDark]). */
internal const val FORGE_SET_ID = "forge"

/**
 * Whether the chosen theme offers the Lumen set (iOS `LumenSet.isOffered`). The theme is snapshot state, so a body that
 * reads this follows a theme change. Only the new design draws the set.
 */
internal fun lumenSetOffered(): Boolean = ForgeDesign.preview && ForgeColorProfile.current.theme.widgetSet in setOf(LUMEN_SET_ID, FORGE_SET_ID)

/** Whether the chosen theme draws the set in Forge's colours (iOS `LumenSet.isForge`). */
internal fun forgeSetOffered(): Boolean = ForgeDesign.preview && ForgeColorProfile.current.theme.widgetSet == FORGE_SET_ID

/**
 * One piece of the Lumen set, the `key` of a [TodayWidget.Kind.Lumen] widget (iOS `LumenPiece`, same raw keys and
 * order): fifteen half-width tiles, then the cards and rows.
 */
internal enum class LumenPiece(val raw: String, val icon: ImageVector, val tint: Color, val gallerySub: Int) {
    Heart("tile.heart", Icons.Rounded.Favorite, LumenPalette.heart, R.string.lumen_s_heart),
    Effort("tile.effort", Icons.Rounded.Bolt, LumenPalette.effort, R.string.lumen_s_effort),
    Steps("tile.steps", Icons.Rounded.DirectionsWalk, LumenPalette.steps, R.string.lumen_s_steps),
    Calories("tile.calories", Icons.Rounded.LocalFireDepartment, LumenPalette.calories, R.string.lumen_s_calories),
    Stress("tile.stress", Icons.Rounded.GraphicEq, LumenPalette.stress, R.string.lumen_s_stress),
    Bedtime("tile.bedtime", Icons.Rounded.Bedtime, LumenPalette.bedtime, R.string.lumen_s_bedtime),
    Debt("tile.debt", Icons.Rounded.HourglassBottom, LumenPalette.debt, R.string.lumen_s_debt),
    Workout("tile.workout", Icons.Rounded.Dumbbell, LumenPalette.workout, R.string.lumen_s_workout),
    Weight("tile.weight", Icons.Rounded.MonitorWeight, LumenPalette.weight, R.string.lumen_s_weight),
    Cycle("tile.cycle", Icons.Rounded.TripOrigin, LumenPalette.cycle, R.string.lumen_s_cycle),
    Breathe("tile.breathe", Icons.Rounded.Air, LumenPalette.breathe, R.string.lumen_s_breathe),
    Charge("tile.charge", Icons.Rounded.FlashOn, LumenPalette.charge, R.string.lumen_s_charge),
    Sleep("tile.sleep", Icons.Rounded.NightsStay, LumenPalette.sleep, R.string.lumen_s_sleep),
    Food("tile.food", Icons.Rounded.Restaurant, LumenPalette.food, R.string.lumen_s_food),
    Rhythm("tile.rhythm", Icons.Rounded.WbTwilight, LumenPalette.rhythm, R.string.lumen_s_rhythm),
    Day("card.day", Icons.Rounded.MonitorHeart, LumenPalette.heart, R.string.lumen_s_day),
    Energy("card.energy", Icons.Outlined.LocalFireDepartment, LumenPalette.calories, R.string.lumen_s_energy),
    Session("card.session", Icons.Rounded.DirectionsRun, LumenPalette.effort, R.string.lumen_s_session),
    LastNight("card.lastNight", Icons.Outlined.Bedtime, LumenPalette.bedtime, R.string.lumen_s_last_night),
    Coach("card.coach", Icons.Outlined.ChatBubbleOutline, LumenPalette.breathe, R.string.lumen_s_coach),
    HeartRow("row.heart", Icons.Rounded.FavoriteBorder, LumenPalette.heart, R.string.lumen_s_heart_row),
    VitalsRow("row.vitals", Icons.Rounded.Air, LumenPalette.breathe, R.string.lumen_s_vitals),
    StressRow("row.stress", Icons.Rounded.Speed, LumenPalette.stress, R.string.lumen_s_stress_row),
    RestRow("row.rest", Icons.Rounded.KingBed, LumenPalette.bedtime, R.string.lumen_s_rest_row),
    BigHeart("card.bigHeart", Icons.Rounded.FavoriteBorder, LumenPalette.heart, R.string.lumen_s_big_heart),
    StressCard("card.stress", Icons.Rounded.Speed, LumenPalette.stress, R.string.lumen_s_stress_card),
    Orb("card.orb", Icons.Rounded.BubbleChart, LumenPalette.breathe, R.string.lumen_s_orb);

    /** A half-width pill; the rest are cards across the row. */
    val isTile: Boolean get() = raw.startsWith("tile.")

    companion object {
        fun of(key: String?): LumenPiece? = entries.firstOrNull { it.raw == key }

        /** Whether a placed piece shows: a known one, the cycle tile only while cycle tracking is on (as the cycle card). */
        fun shows(key: String?, cycle: Boolean): Boolean {
            val piece = of(key) ?: return false
            return piece != Cycle || cycle
        }
    }
}

/** The piece's name in the add sheet; Charge and Rest by the app's own names for them. */
@Composable
internal fun lumenGalleryTitle(piece: LumenPiece): String = stringResource(when (piece) {
    LumenPiece.Heart -> R.string.lumen_t_heart
    LumenPiece.Effort -> R.string.lumen_t_effort
    LumenPiece.Steps -> R.string.lumen_t_steps
    LumenPiece.Calories -> R.string.lumen_t_calories
    LumenPiece.Stress -> R.string.lumen_t_stress
    LumenPiece.Bedtime -> R.string.lumen_t_bedtime
    LumenPiece.Debt -> R.string.lumen_t_debt
    LumenPiece.Workout -> R.string.lumen_t_workout
    LumenPiece.Weight -> R.string.lumen_t_weight
    LumenPiece.Cycle -> R.string.lumen_t_cycle
    LumenPiece.Breathe -> R.string.lumen_t_breathe
    LumenPiece.Charge -> R.string.forge_charge
    LumenPiece.Sleep -> R.string.lumen_t_sleep
    LumenPiece.Food -> R.string.lumen_t_food
    LumenPiece.Rhythm -> R.string.lumen_t_rhythm
    LumenPiece.Day -> R.string.lumen_t_day
    LumenPiece.Energy -> R.string.lumen_t_energy
    LumenPiece.Session -> R.string.lumen_t_session
    LumenPiece.LastNight -> R.string.lumen_t_last_night
    LumenPiece.Coach -> R.string.lumen_t_coach
    LumenPiece.HeartRow -> R.string.lumen_t_heart_row
    LumenPiece.VitalsRow -> R.string.lumen_t_vitals
    LumenPiece.StressRow -> R.string.lumen_t_stress_row
    LumenPiece.RestRow -> R.string.forge_rest
    LumenPiece.BigHeart -> R.string.lumen_t_big_heart
    LumenPiece.StressCard -> R.string.lumen_t_stress_card
    LumenPiece.Orb -> R.string.lumen_t_orb
})

/**
 * The rings' own figures as Today drew them, so a tile shows exactly what the ring above it shows: the same read, the
 * same gates (iOS `LumenTodayRings`, provided by `ForgeToday` from `TodayScores`).
 */
@Immutable
internal data class LumenRings(
    val ready: Boolean = false,
    /** Charge as the ring prints it, carried or today's own. */
    val charge: Double? = null,
    /** Today's own Charge only; null when carried, calibrating or missing (sets no Effort target). */
    val ownCharge: Double? = null,
    val rest: Double? = null,
    /** Effort on the stored 0 to 100 axis, live where Today refined it. */
    val effortStored: Double? = null,
    /** Whose night a carried Rest is, for the Rest page the tiles open, as the ring hands it on. */
    val restCaption: String? = null,
)

internal val LocalLumenRings = compositionLocalOf { LumenRings() }

/** Where the set's pieces open, handed in by the widget area: a tile's place ([TileTargets]) and the Training tab. */
internal class LumenNav(val openTarget: (TileTarget) -> Unit, val openTraining: () -> Unit) {
    fun open(piece: LumenPiece) = openTarget(TileTargets.piece(piece))
}

/** One placed piece, drawn by its own composable (iOS `LumenPieceView`); an unknown key draws nothing. */
@Composable
internal fun LumenPieceView(key: String?, viewModel: AppViewModel, nav: LumenNav) {
    val piece = LumenPiece.of(key) ?: return
    when (piece) {
        LumenPiece.Day -> LumenDayCard(viewModel, nav)
        LumenPiece.Energy -> LumenEnergyCard()
        LumenPiece.Session -> LumenSessionCard(viewModel, nav)
        LumenPiece.LastNight -> LumenLastNightLine(viewModel)
        LumenPiece.Coach -> LumenCoachCard(nav)
        LumenPiece.BigHeart -> LumenBigHeartCard(viewModel, nav)
        LumenPiece.StressCard -> LumenStressCard(nav)
        LumenPiece.Orb -> LumenOrbCard(viewModel, nav)
        LumenPiece.HeartRow, LumenPiece.VitalsRow, LumenPiece.StressRow, LumenPiece.RestRow -> LumenRowWidget(piece, viewModel, nav)
        else -> LumenTile(piece, viewModel, nav)
    }
}

/** The set's corners and sizes, as the original draws them (iOS `LumenMetrics`). */
internal object LumenMetrics {
    val rowRadius: Dp = 20.dp
    val panelRadius: Dp = 22.dp
    val ribbonRadius: Dp = 24.dp
    val barRadius: Dp = 3.dp
    val swatchRadius: Dp = 2.dp
    val cardPadding: Dp = 16.dp
    val tileHeight: Dp = 80.dp

    // The set's type steps, in sp: eyebrow, caption, footnote, subhead, title 3 and title 2.
    const val eyebrow = 12f
    const val caption = 14f
    const val footnote = 15f
    const val subhead = 17f
    const val title3 = 24f
    const val title2 = 30f
}

/**
 * Running text in the theme's body role (Instrument Sans in Lumen), a regular weight drawn medium as the original
 * does (iOS `LumenType.sans`). Sizes in sp, so they follow the system's font scale.
 */
internal fun lumenSans(size: Float, weight: FontWeight = FontWeight.Normal): TextStyle =
    Forge.type.body.copy(fontSize = size.sp, lineHeight = (size * 1.25f).sp,
                         fontWeight = if (weight == FontWeight.Normal) FontWeight.Medium else weight)

/** Figures in the theme's figure role (Outfit in Lumen), iOS `LumenType.outfit`. */
internal fun lumenFigure(size: Float, weight: FontWeight = FontWeight.Normal): TextStyle =
    Forge.type.heroNumber.copy(fontSize = size.sp * forgeFigureScale, lineHeight = (size * 1.15f).sp, fontWeight = weight)
