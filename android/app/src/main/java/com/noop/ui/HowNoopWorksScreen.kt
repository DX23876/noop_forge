package com.noop.ui

import com.noop.R
import com.noop.core.StudioText
import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bedtime
import androidx.compose.material.icons.filled.Calculate
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Insights
import androidx.compose.material.icons.filled.Sensors
import androidx.compose.material.icons.filled.Verified
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp

// MARK: - HowNoopWorksScreen ("How Forge works" primer)
//
// COMPONENT 5 of the sleep-guidance / explainability layer
// (docs/superpowers/specs/2026-06-20-sleep-guidance-explainability.md): a short,
// skimmable, plain-English primer reachable from a "?" in Settings → About. It
// answers the four questions the explainability layer raises across the app —
// how sleep gets sorted, how the scores + calibration work, what "recording"
// means, and where each number comes from (the provenance badges).
//
// Presented as a full-screen sheet, mirroring ScoringGuideScreen / WhatsNewSheet:
// a fixed scenic header with a close button, a scrollable column of cards, and a
// "Got it" footer. The four section bodies are the single approved source of truth,
// shared VERBATIM across macOS / iOS / Android — do not paraphrase or re-wrap the
// wording; keep it identical to the Swift HowNoopWorks primer. Honest per the
// explainability spec: nothing here promises a number NOOP won't show. No em-dashes.

/**
 * The four primer sections, in render order. Each carries its own glyph + accent so a
 * glance maps a card to the part of the app it explains (sleep purple, scores gold,
 * recording sensor-blue, provenance verified-cyan). Mirror the macOS/iOS section order
 * exactly so the three platforms stay in lockstep.
 */
private enum class PrimerSection(
    val title: String,
    val body: String,
    val icon: ImageVector,
) {
    SLEEP(
        title = uiString(R.string.l10n_how_noop_works_screen_how_your_sleep_is_sorted_6a8e82e0),
        body = uiString(R.string.l10n_how_noop_works_screen_noop_picks_your_main_sleep_as_your_longe),
        icon = Icons.Filled.Bedtime,
    ),
    SCORES(
        title = uiString(R.string.l10n_how_noop_works_screen_how_your_scores_work_21a0e2be),
        body = uiString(R.string.l10n_how_noop_works_screen_charge_effort_and_rest_are_scored_on_you),
        icon = Icons.Filled.Insights,
    ),
    SCORE_RECIPE(
        title = uiString(R.string.l10n_how_noop_works_screen_how_your_scores_are_computed_1b2d6c30),
        body = uiString(R.string.l10n_how_noop_works_screen_recovery_compares_five_signals),
        icon = Icons.Filled.Calculate,
    ),
    RECORDING(
        title = uiString(R.string.l10n_how_noop_works_screen_what_recording_means_b896c422),
        body = uiString(R.string.l10n_how_noop_works_screen_when_your_strap_is_connected_noop_is_sav),
        icon = Icons.Filled.Sensors,
    ),
    PROVENANCE(
        title = uiString(R.string.l10n_how_noop_works_screen_where_your_numbers_come_from_e169963a),
        body = uiString(R.string.l10n_how_noop_works_screen_a_badge_shows_whether_a_number_was_score),
        icon = Icons.Filled.Verified,
    );

    /** The accent each section uses — matched to the surface it explains for continuity. */
    val accent: Color
        get() = when (this) {
            SLEEP -> Palette.metricPurple        // sleep world
            SCORES -> Palette.accent             // the daily scores' gold
            SCORE_RECIPE -> Palette.chargeColor  // the Charge world the recipe explains
            RECORDING -> Palette.metricCyan      // live / sensor signal
            PROVENANCE -> Palette.metricCyan     // the By-Day provenance badge tint
        }
}

/**
 * The "How Forge works" primer sheet. [onClose] dismisses. Pure presentation — it reads
 * nothing and writes nothing; every line is static approved copy.
 */
@Composable
fun HowNoopWorksScreen(onClose: () -> Unit) {
    val scroll = rememberScrollState()

    // Fork: inside the Forge Settings only the cards are drawn, in the host's chrome (one look, as on iOS).
    val body: @Composable ColumnScope.() -> Unit = {
        IntroCard()
        PrimerSection.values().forEach { section ->
            PrimerCard(section)
        }
        FooterNote()
    }
    HostedSheet(scroll, body) {
        Surface(modifier = Modifier.fillMaxSize(), color = Palette.surfaceBase) {
            Column(modifier = Modifier.fillMaxSize()) {
                // A scenic Charge-tinted hero behind the title region, the same premium backdrop
                // ScoringGuideScreen opens over, so the two explainers feel like one family.
                Box {
                    ScenicHeroBackground(
                        modifier = Modifier.matchParentSize(),
                        domain = DomainTheme.Charge,
                        starCount = 28,
                    )
                    Header(onClose = onClose)
                }
                Hairline()

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .verticalScroll(scroll)
                        .padding(20.dp),
                    verticalArrangement = Arrangement.spacedBy(Metrics.sectionGap),
                ) {
                    body()
                }

                Hairline()
                Footer(onClose = onClose)
            }
        }
    }
}

// MARK: - Header ("How Forge works" + tagline + close X)

@Composable
private fun Header(onClose: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(20.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Overline(uiString(R.string.l10n_how_noop_works_screen_the_basics), color = Palette.textTertiary)
            Text(uiString(R.string.l10n_how_noop_works_screen_how_noop_works_3396b27a), style = NoopType.display(26f), color = Palette.textPrimary)
            Text(
                uiString(R.string.l10n_how_noop_works_screen_sleep_scores_recording_where_your_numbers_1b3e981f),
                style = NoopType.caption,
                color = Palette.textSecondary,
            )
        }
        IconButton(onClick = onClose, modifier = Modifier.size(36.dp)) {
            Icon(
                Icons.Filled.Close,
                contentDescription = uiString(R.string.l10n_how_noop_works_screen_close_bbfa773e),
                tint = Palette.textTertiary,
                modifier = Modifier.size(22.dp),
            )
        }
    }
}

// MARK: - Intro card (the one-line frame + accent legend)

@Composable
private fun IntroCard() {
    NoopCard(padding = 20.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Overline(uiString(R.string.l10n_how_noop_works_screen_the_one_rule))
            Text(
                uiString(R.string.l10n_how_noop_works_screen_noop_never_shows_you_a_number_d1db9958),
                style = NoopType.subhead,
                color = Palette.textSecondary,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                PrimerSection.values().forEach { LegendDot(it) }
            }
        }
    }
}

@Composable
private fun LegendDot(section: PrimerSection) {
    Box(
        modifier = Modifier
            .size(8.dp)
            .clip(CircleShape)
            .background(section.accent),
    )
}

// MARK: - Primer card (tinted glyph/headline + body)

@Composable
private fun PrimerCard(section: PrimerSection) {
    NoopCard(padding = 20.dp, tint = section.accent) {
        Column(
            modifier = Modifier.semantics(mergeDescendants = true) {},
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Icon(
                    section.icon,
                    contentDescription = null,
                    tint = section.accent,
                    modifier = Modifier.size(18.dp),
                )
                Text(section.title, style = NoopType.headline, color = Palette.textPrimary)
            }
            Text(section.body, style = NoopType.subhead, color = Palette.textSecondary)
            if (section == PrimerSection.SCORE_RECIPE) ScoreMethods()
        }
    }
}

/** What stands behind the other three scores, one plain sentence each (iOS `ScoreMethod`); the card's text is Recovery's. */
@Composable
private fun ScoreMethods() {
    ScoreMethod(StudioText.t("Effort"), Palette.effortColor,
        StudioText.t("A cardiovascular load: each minute of heart rate weighs more the closer it sits to your maximum heart rate, summed over the day and placed on a 0-100 curve fitted on 3,760 workouts. The day counts heart rate above half your heart-rate reserve and never reads less than its strongest workout."))
    ScoreMethod(StudioText.t("Rest"), Palette.restColor,
        StudioText.t("Sleep scored from how long you slept versus how much you needed, how efficient the night was, and the restorative (deep and REM) share of it."))
    ScoreMethod(StudioText.t("Fitness Age"), Palette.accent,
        StudioText.t("An estimated VO2max from the Nes / HUNT Fitness Study model (resting heart rate, age and activity), read against population norms to express it as a fitness age."))
    Text(StudioText.t("Each score follows a published method, computed on your device. We name the method family so you can read up on it, and we never claim to reproduce another company's number exactly."),
         style = NoopType.footnote, color = Palette.textTertiary)
}

@Composable
private fun ScoreMethod(name: String, tint: Color, text: String) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(name, style = NoopType.subhead, color = tint.legibleText())
        Text(text, style = NoopType.footnote, color = Palette.textSecondary)
    }
}

// MARK: - Footer note (muted honesty line) + footer bar ("Got it")

@Composable
private fun FooterNote() {
    Text(
        uiString(R.string.l10n_how_noop_works_screen_noop_never_makes_up_a_number_da29aca5),
        style = NoopType.footnote,
        color = Palette.textTertiary,
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 4.dp),
    )
}

@Composable
private fun Footer(onClose: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(16.dp),
        horizontalArrangement = Arrangement.End,
    ) {
        Button(
            onClick = onClose,
            colors = solidButtonColors(),
        ) {
            Text(uiString(R.string.l10n_how_noop_works_screen_got_it_5b8027fa), style = NoopType.captionNumber)
        }
    }
}

// MARK: - Hairline divider (mirrors ScoringGuideScreen's Hairline)

@Composable
private fun Hairline() {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(1.dp)
            .background(Palette.hairline),
    )
}
