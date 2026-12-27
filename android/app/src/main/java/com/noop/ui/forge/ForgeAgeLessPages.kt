package com.noop.ui.forge

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.DirectionsRun
import androidx.compose.material.icons.automirrored.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.Bed
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.NorthEast
import androidx.compose.material.icons.rounded.Schedule
import androidx.compose.material.icons.rounded.SportsGymnastics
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathMeasure
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.noop.core.ChartFigure
import com.noop.core.CoreAgeLess
import com.noop.core.StudioText
import com.noop.ui.forge.studio.SessionSheet
import com.noop.ui.rememberPoseStill
import kotlin.math.abs

/** A measure's picture (iOS `ForgeDriverExplainer.picture`): the symbol on the disc and its small motif. */
private fun measurePicture(component: String): Pair<ImageVector, ImageVector> = when (component) {
    "sleepDuration" -> Icons.Rounded.Bedtime to Icons.Rounded.Bed
    "sleepConsistency" -> Icons.Rounded.Schedule to Icons.Rounded.DarkMode
    "dailySteps" -> Icons.AutoMirrored.Rounded.DirectionsWalk to Icons.AutoMirrored.Rounded.DirectionsRun
    "zone13" -> Icons.AutoMirrored.Rounded.DirectionsRun to Icons.Rounded.Favorite
    "zone45" -> Icons.Rounded.MonitorHeart to Icons.Rounded.LocalFireDepartment
    "strength" -> Icons.Rounded.FitnessCenter to Icons.Rounded.SportsGymnastics
    "vo2max" -> Icons.Rounded.Favorite to Icons.Rounded.Air
    "restingHR" -> Icons.Rounded.Favorite to Icons.Rounded.MonitorHeart
    else -> Icons.Rounded.Accessibility to Icons.Rounded.MonitorWeight
}

/**
 * iOS's `ForgeAgeLessDriverView`: one measure behind the AgeLess age, the years it adds or takes off, where it stands on
 * its curve, why it matters, which way the last weeks moved it and what changing it would bring.
 */
@Composable
internal fun AgeLessDriverPage(output: CoreAgeLess.Output, week: CoreAgeLess.Week, component: String,
                               onGoal: (CoreAgeLess.Lever) -> Unit, onBack: () -> Unit) {
    val colors = Forge.colors
    val measure = output.measure(component) ?: return
    val detail = week.detail(component) ?: return
    val years = detail.years ?: 0.0
    val helps = years <= 0
    SettingsColumn {
        PageTitle(measure.name, onBack)
        AgelessCard(wash = ageTint(years)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                AgelessLabel(measure.name, Modifier.weight(1f))
                detail.place?.let {
                    Text(StudioText.t("Number %lld of %lld", it, detail.of), style = Forge.type.caption, color = colors.textSecondary)
                }
            }
            Text(signedYears(years), color = ageColor(years),
                 style = Forge.type.title1.copy(fontSize = ForgeDisplaySize.heroLarge, fontWeight = FontWeight.Bold))
            Text(detail.sentence, style = Forge.type.title2.copy(fontSize = ForgeDisplaySize.stat, fontWeight = FontWeight.SemiBold), color = colors.text)
        }
        val note = listOfNotNull(detail.note, if (detail.thin) StudioText.t("thin data") else null).joinToString(" · ")
        if (detail.valueText != null || note.isNotEmpty()) AgelessCard {
            ForgeDriverScale(measure, detail)
            if (note.isNotEmpty()) Text(note, style = Forge.type.caption, color = colors.textSecondary)
        }
        AgelessCard {
            AgelessLabel(StudioText.t("Why it matters"))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                val (main, accent) = measurePicture(component)
                ForgeCoachPicture(main, accent, ageTint(years), Modifier.size(CoachPictureSize.medium))
                Text(measure.fact, style = Forge.type.title2.copy(fontWeight = FontWeight.SemiBold), color = colors.text, modifier = Modifier.weight(1f))
            }
            Text(measure.why, style = Forge.type.body, color = colors.textSecondary)
        }
        LastWeeks(output, component)
        AgelessCard {
            AgelessLabel(StudioText.t("What helps"))
            Text(measure.how, style = Forge.type.body, color = colors.text)
            week.levers.firstOrNull { it.component == component }?.let { lever ->
                Row(Modifier.fillMaxWidth().background(colors.inset, RoundedCornerShape(ForgeMetrics.cardRadius)).padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(StudioText.t("%@ → %@", lever.currentText, lever.nextText), color = colors.text,
                             style = Forge.type.title2.copy(fontWeight = FontWeight.Bold))
                        LeverActions(lever, onGoal, plan = false)
                    }
                    LeverYears(lever)
                }
            }
            (if (helps) output.helping else output.against)?.let {
                Text(it, style = Forge.type.body.copy(fontWeight = FontWeight.SemiBold), color = ageColor(years))
            }
        }
    }
}

/** The years a measure carried in each of the last ten stored weeks, with what they say; from three weeks on. */
@Composable
private fun LastWeeks(output: CoreAgeLess.Output, component: String) {
    val shown = output.weeks.takeLast(10)
    val points = shown.mapIndexedNotNull { i, w ->
        w.detail(component)?.takeIf { it.valueText != null }?.years?.let { Triple(i, w.label, it) }
    }
    if (points.size < 3) return
    val colors = Forge.colors
    val change = points.last().third - points.first().third
    val steady = abs(change) < 0.1
    val tint = ageTint(points.last().third)
    val surface = colors.surface
    val rule = colors.divider
    val title = StudioText.t("Last weeks")
    val low = minOf(-0.3, points.minOf { it.third })
    val high = maxOf(0.3, points.maxOf { it.third })
    AgelessCard {
        AgelessLabel(title)
        Text(when {
                 steady -> StudioText.t("Steady over these weeks.")
                 change < 0 -> StudioText.t("Moving in your favour over these weeks.")
                 else -> StudioText.t("Moving against you over these weeks.")
             },
             style = Forge.type.headline.copy(fontWeight = FontWeight.SemiBold), color = colors.text)
        Canvas(Modifier.fillMaxWidth().height(84.dp).spokenChart(title, points.map { it.third }, ChartFigure.Number(1))) {
            val pad = 6.dp.toPx()
            fun y(v: Double) = pad + ((high - v) / (high - low)).toFloat() * (size.height - 2 * pad)
            drawLine(rule, Offset(0f, y(0.0)), Offset(size.width, y(0.0)), 1.dp.toPx())
            val at = points.map { (i, _, v) -> Offset(pad + i / (shown.size - 1f) * (size.width - 2 * pad), y(v)) }
            forgeTrendLine(at, tint, surface, floor = null)
        }
        if (!steady) AgelessChip(StudioText.t("%@ since %@", signedYears(change), points.first().second), ageColor(change), ageTint(change))
        Text(StudioText.t("Years this measure added or took off, week by week."), style = Forge.type.caption, color = colors.textSecondary)
    }
}

/** iOS's `ForgeAgeLessMethodView`: which measures AgeLess reads right now, and what the number is not. */
@Composable
internal fun AgeLessMethodPage(output: CoreAgeLess.Output, onBack: () -> Unit) {
    val colors = Forge.colors
    val week = output.weeks.lastOrNull() ?: return
    SettingsColumn {
        PageTitle(StudioText.t("How this is figured"), onBack)
        Text(StudioText.t("It is a model, and you should know what it is made of."), color = Forge.sceneInk.text,
             style = Forge.type.title2.copy(fontSize = ForgeDisplaySize.figureSmall, fontWeight = FontWeight.SemiBold))
        ForgeCard(Modifier.fillMaxWidth(), radius = ForgeMetrics.groupedRadius, contentPadding = 0.dp) {
            output.measures.forEach { m ->
                val d = week.detail(m.component)
                val has = d?.valueText != null
                val thin = d?.thin == true
                Row(Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(horizontal = 16.dp).semantics(mergeDescendants = true) { },
                    verticalAlignment = Alignment.CenterVertically) {
                    Text(m.name, style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
                    when {
                        !has -> AgelessChip(StudioText.t("Missing"), colors.textSecondary, colors.inset, alpha = 1f)
                        thin -> AgelessChip(StudioText.t("Partial"), colors.effortInk, colors.effort)
                        else -> AgelessChip(StudioText.t("Reading"), colors.chargeInk, colors.charge)
                    }
                }
            }
        }
        Text(StudioText.t("%lld of %lld measures are reading. A missing one is left out, never guessed.",
                          week.details.count { it.valueText != null }, output.measures.size),
             style = Forge.type.body, color = Forge.sceneInk.secondary)
        AgelessCard {
            AgelessLabel(StudioText.t("What it is not"))
            listOf("Not a prediction about you. It compares your recent weeks with people of your age and sex.",
                   "Not a diagnosis, and not a screen for anything. A good number does not rule anything out.",
                   "Not blood work. Signals from the wrist cannot see your cholesterol, and this does not pretend to.").forEach {
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Box(Modifier.padding(top = 9.dp).size(5.dp).background(colors.textTertiary, CircleShape))
                    Text(StudioText.t(it), style = Forge.type.body, color = colors.text)
                }
            }
        }
        Text(StudioText.t("Everything on this page was computed on this phone. Nothing was sent anywhere to produce it."),
             style = Forge.type.caption, color = Forge.sceneInk.tertiary)
    }
}

/** Each measure with the study behind it, as iOS's `AgeLessAboutSheet` lists them. Citations stay as published. */
private val STUDIES = listOf(
    Triple("Sleep consistency", "Windred et al., Sleep 2024", "10.1093/sleep/zsad253"),
    Triple("Hours of sleep", "Saint-Maurice et al., Sleep 2024", "10.1093/sleep/zsad312"),
    Triple("Daily steps", "Paluch et al., Lancet Public Health 2022", "10.1016/S2468-2667(21)00302-9"),
    Triple("Moderate activity", "Lee et al., Circulation 2022", "10.1161/CIRCULATIONAHA.121.058162"),
    Triple("Vigorous activity", "Ahmadi et al., Eur Heart J 2022", "10.1093/eurheartj/ehac572"),
    Triple("Strength activity", "Momma et al., Br J Sports Med 2022", "10.1136/bjsports-2021-105061"),
    Triple("VO₂max", "Kodama et al., JAMA 2009", "10.1001/jama.2009.681"),
    Triple("Average sleeping heart rate", "Zhang et al., CMAJ 2016", "10.1503/cmaj.150535"),
    Triple("Lean body mass", "Jayedi et al., Int J Obes 2022", "10.1038/s41366-022-01165-5"),
)

/** How mortality risk becomes an age: the "effective age" method. */
private const val METHOD_DOI = "10.1186/s12911-016-0342-z"

/** iOS's `AgeLessAboutSheet`: what AgeLess is in plain words, the studies it rests on and the method folded away. */
@Composable
internal fun AgeLessAboutSheet(onDismiss: () -> Unit) {
    val colors = Forge.colors
    val uri = LocalUriHandler.current
    var method by remember { mutableStateOf(false) }
    fun read(doi: String) { runCatching { uri.openUri("https://doi.org/$doi") } }
    SessionSheet(StudioText.t("About AgeLess"), onDismiss, trailing = StudioText.t("Done") to onDismiss) {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
            AgeLessIllustration()
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Text(StudioText.t("AgeLess"), style = Forge.type.title1, color = colors.text)
                Text(StudioText.t("How young does your everyday life keep you?"), style = Forge.type.headline, color = colors.chargeInk)
            }
            Text(StudioText.t("AgeLess shows how old your body seems, measured by sleep, movement and fitness. Sleep well, move a lot, stay fit, and the number gets younger."),
                 style = Forge.type.body, color = colors.textSecondary)
            AboutSection("Getting younger is possible", "Small steps count. AgeLess shows you which one helps you most.")
            AboutSection("Your pace", "Aging speed shows where your last month is taking you.")
            AgelessCard {
                AboutSection("Built on science", "Each of the nine measures is linked to a long, healthy life in large studies with tens of thousands of people. Tap a study to read it.")
                STUDIES.forEach { (name, citation, doi) ->
                    Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { read(doi) }.padding(vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(StudioText.t(name), style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = colors.text)
                            Text(citation, style = Forge.type.caption, color = colors.textSecondary)
                        }
                        Icon(Icons.Rounded.NorthEast, null, tint = colors.chargeInk, modifier = Modifier.size(16.dp))
                    }
                }
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { read(METHOD_DOI) }.padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Description, null, tint = colors.chargeInk, modifier = Modifier.size(18.dp))
                    Text(StudioText.t("Method: effective age, Spiegelhalter, BMC Med Inform Decis Mak 2016"), style = Forge.type.subhead, color = colors.chargeInk)
                }
            }
            AgelessCard {
                Row(Modifier.fillMaxWidth().clickable(role = Role.Button) { method = !method }, verticalAlignment = Alignment.CenterVertically) {
                    Text(StudioText.t("How it's calculated"), style = Forge.type.headline, color = colors.text, modifier = Modifier.weight(1f))
                    Icon(if (method) Icons.Rounded.KeyboardArrowUp else Icons.Rounded.KeyboardArrowDown, null, tint = colors.textTertiary)
                }
                if (method) listOf(
                    "Nine measures of sleep, activity and fitness over the last six months, each compared with a recommendation for good long-term health. Large studies link every measure to all-cause mortality; the difference in risk is turned into years. Meeting every recommendation reads exactly at your age.",
                    "Moderate activity counts minutes in workouts at 40 to 80 % of your heart-rate reserve, vigorous activity above 80 %. The reserve runs from your average sleeping heart rate to your maximum heart rate.",
                    "Aging speed assumes your last 30 days continue for six months: 1.0× ages with the calendar, below 1.0× slower, below 0 you get younger.",
                    "Computed on your device from the studies above. It is an estimate to motivate healthy habits, not a medical or biological age and not a prediction of lifespan.",
                ).forEach { Text(StudioText.t(it), style = Forge.type.subhead, color = colors.textSecondary) }
            }
            Text(StudioText.t("Beta. Not a medical value."), style = Forge.type.caption, color = colors.textTertiary)
        }
    }
}

@Composable
private fun AboutSection(title: String, text: String) {
    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
        Text(StudioText.t(title), style = Forge.type.headline, color = Forge.colors.text)
        Text(StudioText.t(text), style = Forge.type.body, color = Forge.colors.textSecondary)
    }
}

/**
 * iOS's `AgeLessIllustration`: a heartbeat line that rises out of a calm night, beats once and grows into a leaf. It
 * draws itself in once; Reduce motion shows it whole.
 */
@Composable
private fun AgeLessIllustration() {
    val still = rememberPoseStill()
    val drawn = remember { Animatable(if (still) 1f else 0f) }
    LaunchedEffect(still) { if (still) drawn.snapTo(1f) else drawn.animateTo(1f, tween(1_600, easing = FastOutSlowInEasing)) }
    val young = ForgeTokens.StrandPalette.agelessYoung.resolve()
    val deep = ForgeTokens.StrandPalette.agelessYoungDeep.resolve()
    val warm = ForgeTokens.StrandPalette.agelessOld.resolve()
    Canvas(Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(ForgeMetrics.cardRadius)).background(Forge.colors.surface)
               .clearAndSetSemantics { }) {
        val w = size.width
        val h = size.height
        val shown = drawn.value
        fun p(x: Float, y: Float) = Offset(x * w, y * h)
        drawRect(Brush.radialGradient(listOf(young.copy(alpha = 0.28f), young.copy(alpha = 0f)), p(0.62f, 0.55f), w * 0.45f))
        drawRect(Brush.radialGradient(listOf(deep.copy(alpha = 0.22f), deep.copy(alpha = 0f)), p(0.18f, 0.35f), w * 0.3f))
        // The moon: night and sleep.
        val centre = p(0.14f, 0.26f)
        val r = h * 0.11f
        fun disc(c: Offset, radius: Float) = Path().apply { addOval(Rect(c, radius)) }
        drawPath(Path.combine(PathOperation.Difference, disc(centre, r), disc(Offset(centre.x + h * 0.07f, centre.y - h * 0.04f), r * 0.9f)),
                 deep.copy(alpha = 0.85f * minOf(1f, shown * 3)))
        // The line: rest, one heartbeat, then up into a leaf.
        val line = Path().apply {
            fun to(x: Float, y: Float) = lineTo(x * w, y * h)
            moveTo(0.04f * w, 0.72f * h)
            to(0.30f, 0.72f); to(0.35f, 0.62f); to(0.39f, 0.86f); to(0.42f, 0.22f); to(0.46f, 0.80f); to(0.50f, 0.72f)
            cubicTo(0.58f * w, 0.72f * h, 0.64f * w, 0.70f * h, 0.70f * w, 0.62f * h)
            cubicTo(0.74f * w, 0.30f * h, 0.86f * w, 0.18f * h, 0.94f * w, 0.18f * h)
            cubicTo(0.96f * w, 0.40f * h, 0.86f * w, 0.62f * h, 0.70f * w, 0.62f * h)
            to(0.86f, 0.34f)
        }
        val measure = PathMeasure().apply { setPath(line, false) }
        val part = Path().also { measure.getSegment(0f, measure.length * shown, it, true) }
        drawPath(part, young.copy(alpha = 0.18f), style = Stroke(12.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        drawPath(part, Brush.horizontalGradient(listOf(deep, young)), style = Stroke(4.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        // The warm spark where the heart beats.
        if (shown > 0.45f) drawCircle(warm, 4.5.dp.toPx(), p(0.42f, 0.22f))
    }
}
