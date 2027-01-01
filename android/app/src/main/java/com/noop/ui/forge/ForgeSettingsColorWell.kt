package com.noop.ui.forge

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import com.noop.R
import com.noop.ui.AccentColor
import kotlin.math.roundToInt

/** The colour at a hue, saturation and brightness, through the framework converter (Material 3 has no HSV helper). */
private fun hsv(h: Float, s: Float, v: Float): Color =
    Color(android.graphics.Color.HSVToColor(floatArrayOf(h.coerceIn(0f, 360f), s.coerceIn(0f, 1f), v.coerceIn(0f, 1f))))

/** `#RRGGBB` as hue, saturation and brightness. */
private fun hsvOf(hex: String): FloatArray = FloatArray(3).also {
    val c = AccentColor.parseHex(hex, Color(ForgeTokens.NoopVisualStyle.mint.light))
    android.graphics.Color.RGBToHSV((c.red * 255).roundToInt(), (c.green * 255).roundToInt(), (c.blue * 255).roundToInt(), it)
}

/** What a colour code field shows after the wearer typed or pasted [text]: its first six hex digits, in capitals. */
internal fun colourCodeDigits(text: String): String =
    text.uppercase(java.util.Locale.ROOT).filter { it in '0'..'9' || it in 'A'..'F' }.take(6)

/**
 * The colour well under "Custom colour" and a theme's colours, the counterpart of the SwiftUI `ColorPicker` on iOS: a
 * square for saturation and brightness over a rail for the hue, and the colour's code to read or type, which Apple's
 * picker has under its sliders. [onHexChange] gets `#RRGGBB` on every move and for every complete code. A [hex] that
 * changed somewhere else (the editor's other appearance, a reset) moves the well along.
 */
@Composable
internal fun ForgeColorWell(hex: String, onHexChange: (String) -> Unit) {
    val seed = remember { hsvOf(hex) }
    var hue by remember { mutableFloatStateOf(seed[0]) }
    var sat by remember { mutableFloatStateOf(seed[1]) }
    var value by remember { mutableFloatStateOf(seed[2]) }
    var code by remember { mutableStateOf(colourCodeDigits(hex)) }
    // The colour the well stands for. Its own moves are noted here, so they never come back as a change from outside:
    // a grey would lose its hue on the way through the hex.
    var shown by remember { mutableStateOf(hex) }
    val change by rememberUpdatedState(onHexChange)
    fun show(new: String) {
        hsvOf(new).let { hue = it[0]; sat = it[1]; value = it[2] }
        shown = new
    }
    LaunchedEffect(hex) {
        if (hex.equals(shown, ignoreCase = true)) return@LaunchedEffect
        show(hex)
        code = colourCodeDigits(hex)
    }
    fun emit() {
        val c = hsv(hue, sat, value)
        val new = String.format(java.util.Locale.ROOT, "#%02X%02X%02X", (c.red * 255).roundToInt(), (c.green * 255).roundToInt(), (c.blue * 255).roundToInt())
        shown = new
        code = colourCodeDigits(new)
        change(new)
    }
    val density = LocalDensity.current
    val colors = Forge.colors
    val ring = colors.surface
    Column(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space2), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        BoxWithConstraints(Modifier.fillMaxWidth().height(150.dp).clip(RoundedCornerShape(ForgeMetrics.buttonRadius))
            .border(ForgeMetrics.hairline, colors.border, RoundedCornerShape(ForgeMetrics.buttonRadius))) {
            val widthPx = constraints.maxWidth.toFloat()
            val heightPx = constraints.maxHeight.toFloat()
            Box(Modifier.matchParentSize()
                .background(Brush.horizontalGradient(listOf(Color.White, hsv(hue, 1f, 1f))))  // theme-ok: data colour
                .background(Brush.verticalGradient(listOf(Color.Transparent, Color.Black)))  // theme-ok: data colour
                .pointerInput(widthPx, heightPx) {
                    awaitEachGesture {
                        // The first touch is taken so the scrolling page cannot steal a drag inside the square.
                        val down = awaitFirstDown().also { it.consume() }
                        fun move(x: Float, y: Float) {
                            sat = (x / widthPx).coerceIn(0f, 1f)
                            value = (1f - y / heightPx).coerceIn(0f, 1f)
                            emit()
                        }
                        move(down.position.x, down.position.y)
                        drag(down.id) { move(it.position.x, it.position.y); it.consume() }
                    }
                })
            Box(Modifier
                .offset(x = with(density) { (sat * widthPx).toDp() } - 9.dp, y = with(density) { ((1f - value) * heightPx).toDp() } - 9.dp)
                .size(18.dp).clip(CircleShape).background(hsv(hue, sat, value)).border(2.dp, ring, CircleShape))
        }
        BoxWithConstraints(Modifier.fillMaxWidth().height(22.dp).clip(RoundedCornerShape(50))) {
            val widthPx = constraints.maxWidth.toFloat()
            Box(Modifier.matchParentSize()
                .background(Brush.horizontalGradient((0..6).map { hsv(it * 60f, 1f, 1f) }))
                .pointerInput(widthPx) {
                    awaitEachGesture {
                        val down = awaitFirstDown().also { it.consume() }
                        fun move(x: Float) {
                            hue = (x / widthPx).coerceIn(0f, 1f) * 360f
                            emit()
                        }
                        move(down.position.x)
                        drag(down.id) { move(it.position.x); it.consume() }
                    }
                })
            Box(Modifier.offset(x = with(density) { ((hue / 360f) * widthPx).toDp() } - 11.dp)
                .size(22.dp).clip(CircleShape).background(hsv(hue, 1f, 1f)).border(2.dp, ring, CircleShape))
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            val label = stringResource(R.string.tl_colour_code)
            Text(label, style = Forge.type.body, color = colors.text, modifier = Modifier.weight(1f))
            val focus = LocalFocusManager.current
            OutlinedTextField(
                code,
                { typed ->
                    code = colourCodeDigits(typed)
                    // A half-typed code changes nothing yet.
                    if (code.length == 6 && !"#$code".equals(shown, ignoreCase = true)) { show("#$code"); change("#$code") }
                },
                singleLine = true, prefix = { Text("#", style = Forge.type.body, color = colors.textSecondary) },
                textStyle = Forge.type.body, colors = forgeFieldColors(),
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Characters, autoCorrect = false,
                                                  keyboardType = KeyboardType.Ascii, imeAction = ImeAction.Done),
                keyboardActions = KeyboardActions(onDone = { focus.clearFocus() }),
                // A code left half typed goes back to the colour that is set.
                modifier = Modifier.widthIn(max = 160.dp).onFocusChanged { if (!it.isFocused) code = colourCodeDigits(shown) }
                    .semantics { contentDescription = label })
        }
    }
}
