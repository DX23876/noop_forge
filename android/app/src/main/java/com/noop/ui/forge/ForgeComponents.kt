package com.noop.ui.forge

import com.noop.R
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.RemoveCircle
import androidx.compose.ui.res.stringResource
import androidx.compose.foundation.clickable
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.height
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.foundation.Canvas
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.BlurEffect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInWindow
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.noop.ui.CardAppearance
import com.noop.ui.legibleOnWash
import com.noop.ui.legibleText

/**
 * A page's picture: a photo across the width, rounded like a card and cropped from the top, above an empty state's
 * title or at the head of a page. Decorative only, so a screen reader skips it.
 */
@Composable
fun ForgePagePhoto(@androidx.annotation.DrawableRes photo: Int, modifier: Modifier = Modifier, height: Dp = 200.dp) {
    androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(photo), contentDescription = null,
        contentScale = androidx.compose.ui.layout.ContentScale.Crop, alignment = Alignment.TopCenter,
        modifier = modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(ForgeMetrics.cardRadius)))
}

/**
 * Whether Today's rings stand on a card like every other one instead of the glass panel: under a theme with flat cards
 * (no light edge from above, or a rim of its own without a shadow; iOS `ThemeCardStyle.isFlat`).
 */
internal fun ringsOnFlatCard(): Boolean = ForgeDesign.preview &&
    ForgeColorProfile.current.theme.card.let { !it.topHighlight || (it.borderWidth > 0f && !it.shadow) }

/**
 * A card as the iOS screens draw it (`NoopCardChrome` with iOS's quiet edges and quiet rims): an opaque raised
 * surface with no rim, resting on a soft shadow in the light appearance and on its fill alone in the dark. A
 * [glass] card (Today's hero, the tab bar) shows the scene behind it instead, blurred under the translucent [fill]
 * on Android 12 and later and nearly opaque earlier or with no scene behind it, and keeps a hairline rim, as a
 * transparent card does on iOS.
 */
@Composable
fun ForgeCard(modifier: Modifier = Modifier, radius: Dp = ForgeMetrics.cardRadius,
              fill: Color? = null, glass: Boolean = false,
              contentPadding: Dp = ForgeMetrics.cardPadding,
              wash: Color? = null,
              minimumOpacity: Float = 0f,
              content: @Composable ColumnScope.() -> Unit) {
    // A theme with open groups ([ThemeCardTint.OPEN]) draws no card: the content stands on the page itself.
    if (ForgeDesign.preview && ForgeMetrics.controls.cards == ThemeCardTint.OPEN) {
        Column(modifier.padding(horizontal = 6.dp, vertical = contentPadding), content = content)
        return
    }
    val colors = Forge.colors
    val shape = RoundedCornerShape(radius)
    val scene = if (glass) LocalSceneGlass.current else null
    val blur = scene != null && blurSupported
    val position = remember { mutableStateOf(Offset.Zero) }
    // "Card transparency" (`StrandCard`): the whole surface fades by the wearer's opacity, fill, rim and shadow
    // alike, while the content stays solid. A see-through card gets the hairline rim back (`NoopCardChrome`).
    // The new design (preview) draws its cards as iOS's `ForgeCardModifier`: its own glass until a transparency is
    // chosen, no rim at any transparency, and the shadow fading with the fill.
    val newDesign = ForgeDesign.preview
    // The theme's card style (iOS `ThemeCardStyle` in `ForgeCardModifier`): Colorful keeps the shadow and
    // the top-lit rim and have no flat rim or glass, so they draw as before.
    val cardStyle = ForgeColorProfile.current.theme.card
    val opacity = if (glass) 1f else forgeCardOpacity().coerceAtLeast(minimumOpacity)
    val transparent = opacity < 1f && !newDesign
    val surface = when {
        !glass -> (fill ?: colors.surface).let { it.copy(alpha = it.alpha * opacity) }
        blur -> fill ?: colors.heroFill
        else -> (fill ?: colors.heroFill).let { it.copy(alpha = maxOf(it.alpha, 0.92f)) }
    }
    // iOS: opacity 0.06, radius 8, y 5 under an opaque card in the light appearance (`NoopCardChrome`).
    val lifted = !glass && !colors.dark && opacity > 0f && (!newDesign || cardStyle.shadow)
    // The new design rests on iOS's warm shadow tint (`NoopVisualStyle.shadowTint`) at 0.12 instead of neutral black.
    val shadow = (if (newDesign) colors.shadowTint.let { it.copy(alpha = it.alpha * 0.16f) } else CARD_SHADOW).let { it.copy(alpha = it.alpha * opacity) }
    val rim = when {
        glass -> colors.heroBorder
        transparent -> colors.divider.copy(alpha = colors.divider.alpha * opacity)
        else -> null
    }
    Box(modifier
            .then(when {
                // The new design draws iOS's two soft warm shadows OUTSIDE the card only: a framework shadow shows
                // through the translucent glass as a second, square-looking card inside it.
                lifted && newDesign -> Modifier.drawBehind {
                    val rr = androidx.compose.ui.geometry.RoundRect(0f, 0f, size.width, size.height,
                        androidx.compose.ui.geometry.CornerRadius(radius.toPx()))
                    val outline = androidx.compose.ui.graphics.Path().apply { addRoundRect(rr) }
                    clipPath(outline, androidx.compose.ui.graphics.ClipOp.Difference) {
                        drawIntoCanvas { canvas ->
                            val paint = android.graphics.Paint().apply { isAntiAlias = true }
                            fun layer(blur: Float, dy: Float, alpha: Float) {
                                paint.setShadowLayer(blur.dp.toPx(), 0f, dy.dp.toPx(),
                                    colors.shadowTint.let { it.copy(alpha = it.alpha * alpha * opacity) }.toArgb())
                                paint.color = android.graphics.Color.BLACK
                                canvas.nativeCanvas.drawRoundRect(0f, 0f, size.width, size.height, radius.toPx(), radius.toPx(), paint)
                            }
                            layer(3f, 1f, 0.10f); layer(18f, 8f, 0.12f)
                        }
                    }
                }
                lifted -> Modifier.shadow(6.dp, shape, ambientColor = shadow, spotColor = shadow)
                else -> Modifier
            })
            .clip(shape).onGloballyPositioned { position.value = it.positionInWindow() }) {
        if (blur && scene != null) {
            Box(Modifier.matchParentSize().graphicsLayer {
                renderEffect = BlurEffect(60f, 60f, TileMode.Clamp)
                clip = true
            }.drawBehind { with(scene) { drawScene(position.value) } })
        }
        // The surface and rim fill the whole card, not just its content: a card stretched to its row (Today's tiles)
        // otherwise ended where its content did, its lower corners cut square under the full-size shadow and clip.
        Box(Modifier.matchParentSize().background(surface)
                .then(if (rim != null) Modifier.border(BorderStroke(ForgeMetrics.hairline, rim), shape) else Modifier))
        // The card's own colour over its surface, or its tab's, fainter, under a theme with tinted cards (iOS
        // `ThemeCardTint`).
        val tinted = if (newDesign && !glass && ForgeMetrics.controls.cards == ThemeCardTint.TINTED)
            wash ?: forgeTabTint(LocalForgeTab.current) else null
        val tintShare = (if (wash == null) 0.4f else 1f) * opacity
        if (tinted != null) {
            Box(Modifier.matchParentSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(
                listOf(tinted.copy(alpha = (if (colors.dark) 0.34f else 0.24f) * tintShare),
                       tinted.copy(alpha = (if (colors.dark) 0.17f else 0.12f) * tintShare)))))
        }
        // A theme's glass: a faint white from the top edge down, over the fill.
        val themeGlass = cardStyle.glass
        if (newDesign && !glass && themeGlass != null) {
            Box(Modifier.matchParentSize().background(androidx.compose.ui.graphics.Brush.verticalGradient(
                colors.cardHighlight.let { listOf(it.copy(alpha = it.alpha * themeGlass.top), it.copy(alpha = it.alpha * themeGlass.bottom)) })))
        }
        // A theme's flat white rim (none for the calm and colourful profiles).
        if (newDesign && !glass && cardStyle.borderWidth > 0f) {
            Box(Modifier.matchParentSize().border(
                BorderStroke(cardStyle.borderWidth.dp, (tinted ?: colors.cardHighlight).let { it.copy(alpha = it.alpha * cardStyle.borderOpacity) }), shape))
        }
        // iOS's Forge card catches light from above: a 1 px white rim fading out by a third of the height (light only).
        if (newDesign && !colors.dark && !glass && cardStyle.topHighlight) {
            Box(Modifier.matchParentSize().drawBehind {
                val w = 1.dp.toPx()
                drawRoundRect(
                    androidx.compose.ui.graphics.Brush.verticalGradient(
                        colors.cardHighlight.let { listOf(it.copy(alpha = it.alpha * 0.9f * opacity), it.copy(alpha = 0f)) },
                        startY = 0f, endY = size.height * 0.35f),
                    topLeft = Offset(w / 2, w / 2), size = androidx.compose.ui.geometry.Size(size.width - w, size.height - w),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(radius.toPx()),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(w))
            })
        }
        Column(
            Modifier.fillMaxWidth().padding(contentPadding),
            content = content,
        )
    }
}

private val CARD_SHADOW = Color.Black.copy(alpha = 0.06f)

/**
 * How solid a card's surface is, on every page, Today included (one slider since 2026-12-12): the new design's glass
 * until a Card transparency is chosen, else the chosen one. The one reading [ForgeCard] and [forgeCardSurface] share, as iOS's
 * `ForgeCardModifier` and `ForgeCardSurface` share theirs.
 */
@Composable
internal fun forgeCardOpacity(): Float {
    return when {
        ForgeDesign.preview && !CardAppearance.chosen -> NEW_DESIGN_GLASS
        else -> CardAppearance.opacity
    }
}

/**
 * A card's plain surface for content laid out by hand (routines, area tiles, a favourite), iOS's `ForgeCardSurface`:
 * [tone] (the card's own by default) at the same transparency as [ForgeCard], so a clear setting leaves no solid box.
 */
@Composable
internal fun forgeCardSurface(tone: Color = Forge.colors.surface): Color = tone.copy(alpha = tone.alpha * forgeCardOpacity())

/** The new design's card fill when no Card transparency was chosen (iOS `ForgeCardModifier.defaultGlassPercent`). */
private const val NEW_DESIGN_GLASS = 0.78f

/** The Charge band a score falls in (`ChargeBand.of`): below 25, 50, 70 and 88. */
enum class ChargeBand { Depleted, Low, Moderate, Primed, Peak;
    companion object {
        fun of(score: Double): ChargeBand = when {
            score < 25 -> Depleted
            score < 50 -> Low
            score < 70 -> Moderate
            score < 88 -> Primed
            else -> Peak
        }
    }
}

/** The ring colour of a Charge score: its band's colour in the chosen chart style (iOS `chargeRingColor`). */
fun ForgeColors.chargeRing(score: Double): Color = chargeBands[ChargeBand.of(score).ordinal]

/** The least height of a key metric tile (iOS `ForgeMetricTile.minHeight`). */
internal val METRIC_TILE_MIN_HEIGHT = 132.dp

/** A key metric tile: icon plate, small caps label, the value with its unit. */
@Composable
fun MetricTile(icon: ImageVector, tint: Color, label: String, value: String?, unit: String?, noData: String,
               modifier: Modifier = Modifier, delta: String? = null,
               /** The day an older figure was measured (`CoreTile.Reading.line`), under the figure. */
               dated: String? = null, below: (@Composable () -> Unit)? = null) {
    val colors = Forge.colors
    val newDesignTile = ForgeDesign.preview
    ForgeCard(modifier, contentPadding = 14.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            // iOS's `TodayMetricTile`: a round plate at 13 % of the tint.
            Box(Modifier.size(30.dp).background(tint.copy(alpha = 0.13f), CircleShape),
                contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = null, tint = tint.legibleOnWash(0.13f), modifier = Modifier.size(16.dp))
            }
            Spacer(Modifier.width(ForgeMetrics.space2 + ForgeMetrics.space1))
            // Two lines before it gives way: a longer name ("Effort this week", German "Blutsauerstoff") reads whole
            // instead of ending in an ellipsis in a half-width tile.
            // The new design names the tile in sentence case in the text colour, as iOS's `ForgeMetricTile`; the
            // shipped design keeps its small caps.
            // A long single word ("Ruheherzfrequenz") breaks at a syllable with a hyphen, never mid-letter.
            if (newDesignTile) Text(label, style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold,
                                    hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                                    lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph), color = colors.text,
                                    maxLines = 2, overflow = TextOverflow.Ellipsis)
            else Text(label, style = Forge.type.overline.copy(hyphens = androidx.compose.ui.text.style.Hyphens.Auto,
                      lineBreak = androidx.compose.ui.text.style.LineBreak.Paragraph), color = colors.textSecondary, maxLines = 2,
                      overflow = TextOverflow.Ellipsis)
        }
        Spacer(Modifier.padding(top = ForgeMetrics.space2 + ForgeMetrics.space1))
        // Loading is not empty (`ForgeLoadPhase`, W2-7): before the page's first read, a calm bar in the figure's place.
        if (ForgeLoadPhase.of(read = !LocalForgeLoading.current, hasValue = value != null) == ForgeLoadPhase.Loading) {
            val loadingLabel = stringResource(R.string.forge_a_loading)
            Box(Modifier.semantics { contentDescription = loadingLabel }, contentAlignment = Alignment.BottomStart) {
                // Held at the height of a value line, as the empty tile below, so the row keeps its height.
                Text(noData, style = metricTileFigure(), color = Color.Transparent, maxLines = 1, softWrap = false,
                     modifier = Modifier.width(1.dp).clearAndSetSemantics {})
                // Scaled with the figure (28 to 22, calm round 2026-12-18).
                ForgeLoadingBar(50.dp, 17.dp, Modifier.padding(bottom = 4.dp))
            }
        } else if (value == null) {
            // Held at the height of a value line, so a tile without data stays as tall as its neighbour.
            Box(contentAlignment = Alignment.BottomStart) {
                Text(noData, style = metricTileFigure(), color = Color.Transparent, maxLines = 1, softWrap = false,
                     modifier = Modifier.width(1.dp).clearAndSetSemantics {})
                // Two lines, so a longer quiet line ("Not synced yet") wraps in a narrow tile instead of being cut.
                Text(noData, style = Forge.type.subhead, color = colors.textTertiary, maxLines = 2,
                     overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(bottom = 4.dp))
            }
        } else {
            Row(verticalAlignment = Alignment.Bottom) {
                // The value and unit give way first, shrinking together until they fit (a narrow phone, a large
                // font); the change chip always shows whole.
                val title = metricTileFigure()
                ForgeFigureText(value, title, colors.text, Modifier.weight(1f), unit.orEmpty(), MIN_TILE_SCALE)
                if (delta != null && !newDesignTile) {
                    Text(delta, style = Forge.type.captionNumber, color = colors.textSecondary, maxLines = 1,
                         softWrap = false,
                         modifier = Modifier.padding(bottom = 4.dp)
                             .background(colors.inset.copy(alpha = 0.6f), RoundedCornerShape(ForgeMetrics.mRadius))
                             .padding(horizontal = 5.dp, vertical = 2.dp))
                }
            }
        }
        // In the new design the change sits under the figure on its own line, as iOS draws it, so the figure keeps
        // the tile's width in three columns.
        if (delta != null && newDesignTile && value != null) {
            Spacer(Modifier.padding(top = ForgeMetrics.space1))
            Text(delta, style = Forge.type.captionNumber, color = colors.textSecondary, maxLines = 1, softWrap = false,
                 modifier = Modifier.background(colors.inset.copy(alpha = 0.6f), RoundedCornerShape(ForgeMetrics.mRadius))
                     .padding(horizontal = 6.dp, vertical = 2.dp))
        }
        if (dated != null && value != null) {
            Text(dated, style = Forge.type.footnote, color = colors.textTertiary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        if (below != null) {
            Spacer(Modifier.padding(top = ForgeMetrics.space2))
            below()
        }
    }
}

/** A key metric tile's figure: 22 rather than the title's 28 (calm round, 2026-12-18, as iOS's `ForgeMetricTile`). */
@Composable
private fun metricTileFigure() = Forge.type.title1.copy(fontSize = ForgeDisplaySize.title2)

/** The smallest a tile value shrinks to before it is cut. */
private const val MIN_TILE_SCALE = 0.6f

/** Small caps section header, as the iOS screens title their sections. */
@Composable
fun SectionHeader(text: String, modifier: Modifier = Modifier) {
    // The new design heads its sections as iOS's ForgeSectionTitle (`ForgeFont.section`, 20 pt bold), in sentence case.
    // A theme's section label (iOS `themedSectionLabel`, Lumen's tracked capitals) replaces it; the others keep it.
    if (ForgeDesign.preview) ForgeSectionLabel(text, Forge.type.title2, Forge.colors.text,
                                               modifier.fillMaxWidth().padding(top = 12.dp))
    else Text(text, style = Forge.type.overline, color = Forge.colors.textSecondary,
              modifier = modifier.fillMaxWidth())
}

/**
 * Forge pages shown over the tabs (Settings, pairing), drawn in the app's own edge-to-edge window by
 * [ForgeOverlayHost] rather than in a dialog window, which kept the screen behind showing under the navigation
 * bar and drew its own status bar.
 */
@Stable
class ForgeOverlay {
    /** One open page. Pages stack: a page opened from another lies over it, and closing it shows the one below. */
    internal class Entry(val page: @Composable () -> Unit, val dismiss: () -> Unit)

    // A single slot let the page opened second (ECG from Heart and vitals) replace the first, and its closing
    // emptied the slot, so Back from ECG landed on the Health tab instead of the area it came from (2026-12-02).
    private val entries = androidx.compose.runtime.mutableStateListOf<Entry>()
    internal val pages: List<Entry> get() = entries
    internal fun dismiss() { entries.lastOrNull()?.dismiss?.invoke() }
    internal fun open(page: @Composable () -> Unit, dismiss: () -> Unit): Any = Entry(page, dismiss).also { entries.add(it) }
    internal fun close(token: Any) { entries.remove(token) }
}

val LocalForgeOverlay = staticCompositionLocalOf { ForgeOverlay() }

/**
 * True while a page lies fully over this content (an overlay page, the new design's More page): what animates
 * every frame, as the score rings do, pauses there instead of drawing for nobody.
 */
val LocalForgeCovered = androidx.compose.runtime.compositionLocalOf { false }

/**
 * Whether what animates here is covered and should hold its pose: a page lies over it ([LocalForgeCovered]), or a
 * sheet, dialog or menu took the window's focus. Every Forge sheet and dialog opens its own window, so this covers all
 * of them without each call site saying so (the Log sheet over Today's rings kept a slow device's input queue full
 * and ended in an input-dispatch ANR). What is drawn inside the sheet reads its own, focused window and runs on.
 */
@Composable
internal fun rememberForgeCovered(): Boolean =
    LocalForgeCovered.current || !androidx.compose.ui.platform.LocalWindowInfo.current.isWindowFocused

/** Draws [content] and, over it, the page a [ForgeOverlayPage] has open; Back closes that page. */
@Composable
fun ForgeOverlayHost(content: @Composable () -> Unit) {
    val overlay = remember { ForgeOverlay() }
    CompositionLocalProvider(LocalForgeOverlay provides overlay) {
        Box(Modifier.fillMaxSize()) {
            // The first page slides in over the tab and the last one slides out to it, as the pages inside a
            // stack already do; the closing page keeps drawing until its exit has run.
            val open = overlay.pages.toList()
            val current = open.lastOrNull()
            var shown by remember { mutableStateOf<ForgeOverlay.Entry?>(null) }
            val progress = remember { Animatable(0f) }
            // A page fully in covers the tabs; while it slides in or out they still show. Derived, so the content
            // sees one change at the end of the slide, not one per frame.
            val pageIn by remember { androidx.compose.runtime.derivedStateOf { overlay.pages.isNotEmpty() && progress.value >= 1f } }
            val coveredBelow = LocalForgeCovered.current
            // A page fully in also takes the tabs out of TalkBack, as a pushed page on iOS hides the one under it:
            // the screen reader read Today behind Settings and the theme editor.
            Box(Modifier.fillMaxSize().then(if (pageIn) Modifier.clearAndSetSemantics {} else Modifier)) {
                CompositionLocalProvider(LocalForgeCovered provides (coveredBelow || pageIn)) { content() }
            }
            LaunchedEffect(current) {
                if (current != null) {
                    shown = current
                    progress.animateTo(1f, tween(280))
                } else {
                    progress.animateTo(0f, tween(220))
                    shown = null
                }
            }
            val drawn = open.ifEmpty { listOfNotNull(shown) }
            if (drawn.isNotEmpty()) {
                Box(Modifier.fillMaxSize().graphicsLayer {
                    translationX = (1f - progress.value) * size.width
                    alpha = progress.value
                }) {
                    // Every open page stays composed. Drawing only the top one dropped the page below, and with it the
                    // page it had just opened: a letter tapped in the inbox closed before it was seen (2026-12-23).
                    drawn.forEach { entry ->
                        androidx.compose.runtime.key(entry) {
                            // Registered before the page's own handlers and after those of the pages below it, so Back
                            // reaches the page on top first.
                            BackHandler(enabled = entry === current) { overlay.dismiss() }
                            CompositionLocalProvider(LocalForgeCovered provides (coveredBelow || (current != null && entry !== current))) {
                                // Takes the touches its page leaves, so none reaches a page underneath.
                                Box(Modifier.fillMaxSize().pointerInput(Unit) {
                                    awaitPointerEventScope { while (true) awaitPointerEvent() }
                                }) { entry.page() }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Opens [content] full screen over the tabs while this is in the composition; [onDismiss] runs on Back. */
@Composable
fun ForgeOverlayPage(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    val overlay = LocalForgeOverlay.current
    val page by rememberUpdatedState(content)
    val dismiss by rememberUpdatedState(onDismiss)
    // The host draws the page above the place that opened it, where the way to another tab is not set: a routine opened
    // from the search closed its page and then went nowhere. The page takes the way along from where it was opened.
    val select by rememberUpdatedState(LocalForgeTabSelect.current)
    // And the tab it was opened from, so its backdrop's glow keeps that tab's colour ([LocalForgeTab]).
    val openedFrom by rememberUpdatedState(LocalForgeTab.current)
    DisposableEffect(overlay) {
        val token = overlay.open(
            page = { CompositionLocalProvider(LocalForgeTabSelect provides { tab -> select(tab) },
                                              LocalForgeTab provides openedFrom) { page() } },
            dismiss = { dismiss() })
        onDispose { overlay.close(token) }
    }
}

/** The tone of a [ForgeBadgePill], as iOS's `ForgeBadge.Tone`. */
internal enum class ForgeBadgeTone { Good, Attention, Critical, Neutral }

/** iOS `ForgeBadge`: a short judgement on a tinted capsule, green for good, orange to look at, grey otherwise. */
@Composable
internal fun ForgeBadgePill(text: String, tone: ForgeBadgeTone) {
    val colors = Forge.colors
    val (ink, wash) = when (tone) {
        ForgeBadgeTone.Good -> colors.charge.legibleOnWash(0.14f) to colors.charge.copy(alpha = 0.14f)
        // A theme's warning colour (`palette.status.warning`, iOS `ForgeBadge`) over Effort's orange.
        ForgeBadgeTone.Attention -> forgeWarning(or = colors.effort).let { it.legibleOnWash(0.14f) to it.copy(alpha = 0.14f) }
        ForgeBadgeTone.Critical -> com.noop.ui.Palette.statusCritical.legibleOnWash(0.14f) to com.noop.ui.Palette.statusCritical.copy(alpha = 0.14f)
        ForgeBadgeTone.Neutral -> colors.textSecondary to colors.inset
    }
    // Never cut at a large font scale (review 2026-12-17): the verdict wraps in a rounded box instead.
    Text(text, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = ink,
         modifier = Modifier.background(wash, androidx.compose.foundation.shape.RoundedCornerShape(ForgeMetrics.innerRadius))
             .padding(horizontal = 10.dp, vertical = 3.dp))
}

/** A small line over a large one at the head of a page, as iOS's `ForgeTabHero`. */
@Composable
internal fun ForgeTabHero(overline: String, headline: String) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(overline, style = Forge.type.subhead.copy(fontWeight = FontWeight.Medium), color = Forge.colors.textSecondary)
        Text(headline, style = Forge.type.title2.copy(fontWeight = FontWeight.Bold), color = Forge.colors.text)
    }
}

/**
 * iOS `ForgeDirection`: what a factor did to a score, said as what it means and not as a direction. A resting heart
 * rate that fell and an HRV that rose both "help", so an arrow up or down would contradict one of them.
 */
@Composable
internal fun ForgeDirection(delta: Int) {
    val colors = Forge.colors
    val (icon, word, tint) = when {
        delta > 0 -> Triple(androidx.compose.material.icons.Icons.Rounded.CheckCircle, com.noop.core.StudioText.t("helps"), colors.charge)
        delta < 0 -> Triple(androidx.compose.material.icons.Icons.Rounded.RemoveCircle, com.noop.core.StudioText.t("holds back"), colors.effort)
        else -> Triple(androidx.compose.material.icons.Icons.Rounded.RadioButtonUnchecked, com.noop.core.StudioText.t("neutral"), colors.textSecondary)
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        androidx.compose.material3.Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(14.dp))
        Text(word, style = Forge.type.footnote.copy(fontWeight = FontWeight.SemiBold), color = tint.legibleText(), maxLines = 1)
    }
}
