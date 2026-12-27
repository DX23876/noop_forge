package com.noop.ui.forge

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import com.noop.R
import com.noop.core.CoreFood
import com.noop.core.CoreFoodMore
import com.noop.core.StudioText
import com.noop.ui.uiPlural
import com.noop.ui.uiString
import java.io.File
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.math.roundToInt

/** The food report's two A4 pages, after iOS `FoodReportPDF`: the summary, then every nutrient against its target. */
internal object FoodReportPdf {
    private const val W = 595
    private const val H = 842
    private const val MARGIN = 36f

    fun write(context: Context, report: CoreFoodMore.Report): File? = runCatching {
        val doc = PdfDocument()
        val system = com.noop.ui.UnitPrefs.system(context)
        listOf<(Canvas) -> Unit>({ summary(it, report, system) }, { nutrients(it, report) }).forEachIndexed { index, draw ->
            val page = doc.startPage(PdfDocument.PageInfo.Builder(W, H, index + 1).create())
            page.canvas.drawColor(Color.WHITE)
            draw(page.canvas)
            doc.finishPage(page)
        }
        val file = File(File(context.cacheDir, "exports").apply { mkdirs() }, "NOOP-Food-${report.from}-${report.to}.pdf")
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
        file
    }.getOrNull()

    private fun ink(size: Float, color: Int = Color.BLACK, bold: Boolean = false) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        textSize = size
        this.color = color
        isFakeBoldText = bold
    }

    /** Text down the page: every call moves [y]. */
    private class Pen(val canvas: Canvas) {
        var y = MARGIN + 16
        fun title(text: String) { canvas.drawText(text, MARGIN, y, ink(20f, bold = true)); y += 20 }
        fun heading(text: String) { y += 8; canvas.drawText(text, MARGIN, y, ink(12f, bold = true)); y += 16 }
        fun paragraph(text: String, size: Float = 9f) {
            val layout = StaticLayout.Builder.obtain(text, 0, text.length, ink(size, Color.DKGRAY), (W - 2 * MARGIN).toInt())
                .setAlignment(Layout.Alignment.ALIGN_NORMAL).build()
            canvas.save()
            canvas.translate(MARGIN, y - size)
            layout.draw(canvas)
            canvas.restore()
            y += layout.height + 5
        }
        fun row(label: String, value: String, note: String = "", size: Float = 10f, step: Float = 15f) {
            val black = ink(size)
            canvas.drawText(TextUtils.ellipsize(label, black, 300f, TextUtils.TruncateAt.END).toString(), MARGIN, y, black)
            right(note, W - MARGIN - 100, ink(size, Color.DKGRAY))
            right(value, W - MARGIN, black)
            y += step
        }
        fun right(text: String, x: Float, paint: TextPaint) = canvas.drawText(text, x - paint.measureText(text), y, paint)
        fun footer() { y = H - MARGIN; paragraph(StudioText.t("Made with NOOP Forge from the user's own food log. Not a medical device, no diagnosis."), 8f) }
    }

    private fun day(key: String): String =
        runCatching { LocalDate.parse(key).format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)) }.getOrDefault(key)
    private fun name(key: String): String = nutrientNameRes(key)?.let { uiString(it) } ?: key
    private fun percent(share: Double): String = "${(share * 100).roundToInt()} %"

    private fun summary(canvas: Canvas, r: CoreFoodMore.Report, system: com.noop.ui.UnitSystem) = with(Pen(canvas)) {
        title(StudioText.t("Food report"))
        paragraph("${day(r.from)} – ${day(r.to)}", 10f)
        paragraph(StudioText.t("Logged on %lld of %lld days, %lld of them marked as complete. Averages count logged days only.", r.loggedDays, r.days, r.completeDays))
        if (r.estimatedShare >= 0.05) paragraph(StudioText.t("%@ of the energy comes from estimated entries.", percent(r.estimatedShare)))
        r.energy?.let { e ->
            heading(StudioText.t("Average per day"))
            row(name("energy_kcal"), nutrientAmount(e.kcal, "energy_kcal"), "${kcalText(e.lowKcal)} – ${kcalText(e.highKcal)}")
            e.macros.forEach { (key, grams, percent) -> row(name(key), nutrientAmount(grams, key), percent?.let { percent(it / 100) } ?: "") }
            r.nutrients?.netCarbs?.takeIf { it.fiberKnown }?.let { row(StudioText.t("Carbohydrate with fibre"), nutrientAmount(it.withFiber, "carbs_g")) }
        }
        val ratios = r.nutrients?.ratios.orEmpty().filter { it.enough }
        if (ratios.isNotEmpty()) {
            heading(StudioText.t("Ratios"))
            ratios.forEach { ratio -> ratioName(ratio.kind)?.let { row(it, ratioText(ratio.value)) } }
        }
        r.weight?.let { w ->
            heading(uiString(R.string.forge_body_weight))
            row(day(w.firstDay), dietWeight(w.firstKg, system))
            row(day(w.lastDay), dietWeight(w.lastKg, system))
        }
        if (r.foods.isNotEmpty()) {
            heading(StudioText.t("Most logged foods"))
            r.foods.forEach { row(it.name, percent(it.energyShare), uiPlural(R.plurals.trends_n_days, it.days, it.days)) }
            paragraph(StudioText.t("The percentage is the food's share of all logged energy."), 8f)
        }
        footer()
    }

    private fun nutrients(canvas: Canvas, r: CoreFoodMore.Report) = with(Pen(canvas)) {
        title(StudioText.t("Nutrients per day"))
        foodNutrientGroups.forEach { (group, keys) ->
            heading(uiString(group))
            keys.mapNotNull { key -> r.nutrients?.rows?.firstOrNull { it.nutrient == key } }.forEach { row ->
                val black = ink(9f)
                val grey = ink(9f, Color.DKGRAY)
                canvas.drawText(name(row.nutrient), MARGIN, y, black)
                right(nutrientAmount(row.average, row.nutrient), 320f, black)
                right(target(row), 450f, grey)
                right(percent(row.coverage), W - MARGIN, grey)
                y += 13.5f
            }
        }
        y += 8
        paragraph(StudioText.t("Columns: average per logged day, target, and how much of the logged energy came from foods that state the nutrient. Below 70 percent the average is too low to judge. An asterisk marks a target set by the user; the others are the reference intakes of EFSA and WHO for adults."), 8f)
        val supplemented = r.nutrients?.rows.orEmpty().filter { it.fromSupplements > 0 }
        if (supplemented.isNotEmpty()) {
            paragraph(StudioText.t("From supplements, included above: %@.", supplemented.joinToString(", ") { name(it.nutrient) + " " + nutrientAmount(it.fromSupplements, it.nutrient) }), 8f)
        }
        footer()
    }

    private fun target(row: CoreFood.NutrientRow): String {
        val amount = row.reference ?: return "–"
        return (if (row.atMost) "≤ " else "≥ ") + nutrientAmount(amount, row.nutrient) + if (row.source == "own") " *" else ""
    }
}
