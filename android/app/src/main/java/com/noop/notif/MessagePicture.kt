package com.noop.notif

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import com.noop.core.CoreNotificationPicture
import com.noop.core.CoreStudio.str
import com.noop.core.StudioText
import com.noop.ui.NoopPrefs
import com.noop.ui.forge.ForgeColors
import com.noop.ui.forge.forgeColors
import com.noop.ui.forge.jsonItems
import org.json.JSONObject
import java.time.LocalDate
import java.time.format.TextStyle

/**
 * The small picture beside the morning's message and the weekly review: the night in its phases, or the week day by day (iOS
 * `MessagePicture`). What it holds, and whether there is one today, is the core's (`NotificationPicture`); this draws it.
 *
 * Off until the wearer turns it on. Without a picture the words go out as they always did. A phone that hides what notifications say
 * on the lock screen hides the picture with them. Blocking: ask on a background thread.
 *
 * Analysis migration required: no.
 */
object MessagePicture {
    /** The key the iPhone keeps the switch under. */
    const val KEY = "noop.report.withPicture"

    /** The picture and what a screen reader says for it. */
    class Drawn(val bitmap: Bitmap, val text: String)

    fun isOn(context: Context): Boolean = NoopPrefs.of(context).getBoolean(KEY, false)

    /** The locks of the app are for single private pages; none covers sleep or training, so no lock holds a picture back here. */
    fun night(context: Context, voice: String): Drawn? = drawn(context) {
        val week = NoopPrefs.of(context).getBoolean(WeekRecapNotifier.KEY_NOTIFY, false)
        val o = CoreNotificationPicture.night(context, voice, privacyLock = false, weekNotifies = week).json
        o?.optJSONObject("night")?.let { night -> paint(o.str("text").orEmpty()) { c -> drawNight(night, o.optJSONArray("rows").jsonItems(), c) } }
    }

    fun week(context: Context): Drawn? = drawn(context) {
        val dismissed = kotlinx.coroutines.runBlocking { com.noop.ui.forge.dismissedTrainingWorkouts(context) }
        val o = CoreNotificationPicture.week(context, privacyLock = false, dismissed = dismissed).json
        o?.optJSONObject("week")?.let { week -> paint(o.str("text").orEmpty()) { c -> drawWeek(week, c) } }
    }

    /** Only after a notification went out with its picture: one a morning. */
    fun shown(context: Context) { runCatching { CoreNotificationPicture.shown(context) } }

    private fun drawn(context: Context, read: () -> Drawn?): Drawn? = if (!isOn(context)) null else runCatching(read).getOrNull()

    // MARK: Drawing, on the iPhone's 360 by 180

    private const val W = 360f
    private const val H = 180f
    private const val SCALE = 3f
    private const val EDGE = 16f
    private const val FLOOR = H - EDGE - 24f

    private class Sheet(val canvas: Canvas, val colors: ForgeColors) {
        fun fill(color: Color) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color.toArgb() }
        val words = fill(colors.textSecondary).apply { textSize = 13f }
        fun bar(left: Float, top: Float, right: Float, bottom: Float, radius: Float, color: Color) =
            canvas.drawRoundRect(RectF(left, top, right, bottom), radius, radius, fill(color))
    }

    private fun paint(text: String, draw: (Sheet) -> Unit): Drawn {
        val bitmap = Bitmap.createBitmap((W * SCALE).toInt(), (H * SCALE).toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap).apply { scale(SCALE, SCALE) }
        val sheet = Sheet(canvas, forgeColors(dark = true))
        canvas.drawColor(sheet.colors.surface.toArgb())
        draw(sheet)
        val words = Paint(sheet.words)
        val wide = words.measureText(text)
        if (wide > W - 2 * EDGE) words.textSize *= (W - 2 * EDGE) / wide
        canvas.drawText(text, EDGE, H - EDGE - 3f, words)
        return Drawn(bitmap, text)
    }

    private fun drawNight(night: JSONObject, rows: List<JSONObject>, s: Sheet) {
        val names = rows.associate { it.getString("phase") to name(it.getString("phase")) }
        val left = EDGE + names.values.maxOf { s.words.measureText(it) } + 10f
        val high = (FLOOR - EDGE) / rows.size
        val row = rows.associate { it.getString("phase") to it.getInt("row") }
        row.forEach { (phase, at) -> s.canvas.drawText(names.getValue(phase), EDGE, EDGE + (at + 0.5f) * high + 4.5f, s.words) }
        // What was not recorded stays empty.
        night.getJSONArray("pieces").jsonItems().forEach { p ->
            val from = left + p.getDouble("from").toFloat() * (W - EDGE - left)
            val wide = maxOf(3f, (p.getDouble("to") - p.getDouble("from")).toFloat() * (W - EDGE - left))
            val middle = EDGE + (row.getValue(p.getString("phase")) + 0.5f) * high
            s.bar(from, middle - 8f, from + wide, middle + 8f, minOf(4f, wide / 2), color(p.getString("phase"), s.colors))
        }
    }

    private fun name(phase: String): String = when (phase) {
        "awake" -> StudioText.t("Awake")
        "rem" -> StudioText.t("REM")
        "light" -> StudioText.t("Light")
        else -> StudioText.t("Deep")
    }

    private fun color(phase: String, c: ForgeColors): Color = when (phase) {
        "awake" -> c.sleepAwake
        "rem" -> c.sleepRem
        "light" -> c.sleepLight
        else -> c.sleepDeep
    }

    private fun drawWeek(week: JSONObject, s: Sheet) {
        var x = EDGE
        for ((word, color) in listOf(StudioText.t("Sleep") to s.colors.rest, StudioText.t("Training") to s.colors.effort)) {
            s.canvas.drawCircle(x + 3.5f, EDGE + 6f, 3.5f, s.fill(color))
            s.canvas.drawText(word, x + 12f, EDGE + 10.5f, s.words)
            x += 12f + s.words.measureText(word) + 14f
        }
        val days = week.getJSONArray("days").jsonItems()
        val wide = (W - 2 * EDGE) / days.size
        val foot = FLOOR - 18f
        val high = foot - EDGE - 22f
        days.forEachIndexed { i, day ->
            val middle = EDGE + (i + 0.5f) * wide
            // No bar for a night nobody knows; a day without training is a rest day and gets a dot.
            if (day.has("asleepShare") && !day.isNull("asleepShare")) {
                s.bar(middle - 14f, foot - maxOf(4f, day.getDouble("asleepShare").toFloat() * high), middle - 2f, foot, 3f, s.colors.rest)
            }
            if (day.getInt("trainingMinutes") > 0) {
                s.bar(middle + 2f, foot - maxOf(4f, day.getDouble("trainingShare").toFloat() * high), middle + 14f, foot, 3f, s.colors.effort)
            } else s.canvas.drawCircle(middle + 8f, foot - 2.5f, 2.5f, s.fill(s.colors.textTertiary))
            val letter = LocalDate.parse(day.getString("day")).dayOfWeek.getDisplayName(TextStyle.NARROW_STANDALONE, java.util.Locale.getDefault())
            s.canvas.drawText(letter, middle - s.words.measureText(letter) / 2, FLOOR, s.words)
        }
    }
}

/** The words, with [picture] below them when the notification is opened up and small beside them when it is not. */
internal fun NotificationCompat.Builder.words(body: String, picture: MessagePicture.Drawn?): NotificationCompat.Builder =
    if (picture == null) setStyle(NotificationCompat.BigTextStyle().bigText(body))
    else setLargeIcon(picture.bitmap).setStyle(NotificationCompat.BigPictureStyle().bigPicture(picture.bitmap)
        .bigLargeIcon(null as Bitmap?).setSummaryText(body).setContentDescription(picture.text))
