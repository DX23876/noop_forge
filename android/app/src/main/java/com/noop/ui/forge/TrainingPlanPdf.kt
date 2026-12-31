package com.noop.ui.forge

import android.content.Context
import android.graphics.Color
import android.graphics.Paint
import android.graphics.pdf.PdfDocument
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import com.noop.core.CoreTrainingExchange
import java.io.File
import java.time.LocalDate

/**
 * The training plan on A4 pages, after iOS `TrainingPlanPDFPage`: the week, then every routine. The words come from the
 * core; a plan longer than a page goes on the next one, and an exercise is cut in two only where its note alone fills a page.
 */
internal object TrainingPlanPdf {
    private const val W = 595
    private const val H = 842
    private const val MARGIN = 36f
    private const val GREY = Color.DKGRAY

    fun write(context: Context, sheet: CoreTrainingExchange.Sheet): File? = runCatching {
        val doc = PdfDocument()
        Pages(doc).run {
            text(sheet.title, 20f, bold = true)
            text(sheet.generated, 9f, GREY)
            gap(12f)
            text(sheet.weekTitle, 9f, GREY, bold = true)
            sheet.days.forEach { (day, routines) -> pair(day, routines) }
            gap(12f)
            sheet.empty?.let { text(it, 11f, GREY) }
            sheet.routines.forEach(::routine)
            text(sheet.footer, 8f, GREY)
            close()
        }
        val file = File(File(context.cacheDir, "exports").apply { mkdirs() }, "Forge-Training-Plan-${LocalDate.now()}.pdf")
        file.outputStream().use { doc.writeTo(it) }
        doc.close()
        file
    }.getOrNull()

    /** How many lines from [first] on fit into [room]; [bottom] is where a line ends, in the block's own height. */
    fun linesThatFit(first: Int, count: Int, room: Float, bottom: (Int) -> Int): Int {
        val top = if (first == 0) 0 else bottom(first - 1)
        var end = first
        while (end < count && bottom(end) - top <= room) end++
        return end - first
    }

    private class Pages(private val doc: PdfDocument) {
        private var number = 1
        private var page = start()
        private var y = MARGIN

        private fun start() = doc.startPage(PdfDocument.PageInfo.Builder(W, H, number++).create()).also { it.canvas.drawColor(Color.WHITE) }

        fun close() = doc.finishPage(page)

        fun gap(height: Float) { y += height }

        private fun layout(text: String, size: Float, color: Int, bold: Boolean, width: Float,
                           alignment: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL): StaticLayout {
            val ink = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { textSize = size; this.color = color; isFakeBoldText = bold }
            return StaticLayout.Builder.obtain(text, 0, text.length, ink, width.toInt()).setAlignment(alignment).build()
        }

        private fun draw(layout: StaticLayout, x: Float) = with(page.canvas) {
            save(); translate(x, y); layout.draw(this); restore()
        }

        /** A new page unless [height] still fits; what is taller than a page starts one and runs on ([flow]). */
        private fun room(height: Float) {
            if (y + height <= H - MARGIN || y <= MARGIN) return
            turn()
        }

        private fun turn() {
            doc.finishPage(page)
            page = start()
            y = MARGIN
        }

        /** Draws [block] from here down, line by line over as many pages as it takes. */
        private fun flow(block: StaticLayout, x: Float) {
            var line = 0
            while (line < block.lineCount) {
                val fits = linesThatFit(line, block.lineCount, H - MARGIN - y, block::getLineBottom)
                if (fits == 0 && y > MARGIN) { turn(); continue }
                val end = line + maxOf(fits, 1)
                val top = block.getLineTop(line)
                val height = block.getLineTop(end) - top
                with(page.canvas) {
                    save(); clipRect(x, y, x + block.width, y + height); translate(x, y - top); block.draw(this); restore()
                }
                y += height
                line = end
            }
        }

        fun text(text: String, size: Float, color: Int = Color.BLACK, bold: Boolean = false) {
            val block = layout(text, size, color, bold, W - 2 * MARGIN)
            room(block.height.toFloat())
            flow(block, MARGIN)
            y += 4
        }

        fun pair(label: String, value: String) {
            val left = layout(label, 11f, Color.BLACK, true, 110f)
            val right = layout(value, 11f, GREY, false, W - 2 * MARGIN - 118)
            val height = maxOf(left.height, right.height)
            room(height.toFloat())
            draw(left, MARGIN)
            draw(right, MARGIN + 118)
            y += height + 5
        }

        fun routine(routine: CoreTrainingExchange.Routine) {
            room(90f)  // a title is not left alone at the foot of a page
            text(routine.title, 15f, bold = true)
            text(routine.count, 9f, GREY)
            routine.notes?.let { text(it, 9f, GREY) }
            gap(4f)
            routine.exercises.forEachIndexed { index, exercise -> exercise(index + 1, exercise) }
            gap(14f)
        }

        private fun exercise(number: Int, exercise: CoreTrainingExchange.Exercise) {
            val x = MARGIN + 24
            val width = W - x - MARGIN - 110
            val lines = listOfNotNull(layout(exercise.name, 11f, Color.BLACK, true, width), layout(exercise.sets, 9f, GREY, false, width),
                                      exercise.progression?.let { layout(it, 9f, GREY, false, width) },
                                      exercise.note?.let { layout(it, 9f, GREY, false, width) })
            room(lines.sumOf { it.height + 2 }.toFloat())
            draw(layout("$number", 11f, GREY, true, 22f), MARGIN)
            draw(layout(exercise.rest, 9f, GREY, false, 100f, Layout.Alignment.ALIGN_OPPOSITE), W - MARGIN - 100)
            lines.forEach { flow(it, x); y += 2 }
            y += 7
        }
    }
}
