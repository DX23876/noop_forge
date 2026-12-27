package com.noop.ui.forge

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.pdf.PdfRenderer
import android.media.ExifInterface
import android.net.Uri
import com.googlecode.tesseract.android.TessBaseAPI
import com.noop.core.CoreInput
import java.io.File
import kotlin.coroutines.coroutineContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext

/**
 * Turns the pages of a report into words on this phone, with Tesseract and the bundled German and English models. Every page is
 * read twice, once laid out as one block and once as single words, because what both readings agree on is what the core calls
 * certain (`LabReport.read(scans:)`). A PDF is drawn page by page and read as a picture, since Android has no reader for its text.
 * Keeps nothing and sends nothing.
 *
 * Analysis migration required: no.
 */
internal object ForgeLabReportReader {
    /** The core's `LabReportSheet.maxPages`, which also says that only these were read. */
    private const val MAX_PAGES = 12
    /** Enough for print on a page, small enough for the memory of a phone. */
    private const val LONG_SIDE = 3_500

    /** [readings]: all pages as one block, all pages as single words. [pages]: how many there were. */
    class Pages(val readings: List<List<CoreInput.Word>>, val pages: Int)

    /** Photos or one PDF; null when nothing of it could be opened. */
    suspend fun read(context: Context, files: List<Uri>): Pages? = withContext(Dispatchers.IO) {
        val pdf = files.singleOrNull()?.takeIf { isPdf(context, it) }
        if (pdf != null) return@withContext scan(context, pdf)
        val block = mutableListOf<CoreInput.Word>()
        val single = mutableListOf<CoreInput.Word>()
        var read = 0
        tesseract(context) { api ->
            files.take(MAX_PAGES).forEachIndexed { page, uri ->
                coroutineContext.ensureActive()
                val bitmap = photo(context, uri) ?: return@forEachIndexed
                try { twice(api, bitmap, page, block, single); read++ } finally { bitmap.recycle() }
            }
        }
        if (read == 0) null else Pages(listOf(block, single), files.size)
    }

    private fun isPdf(context: Context, uri: Uri): Boolean =
        context.contentResolver.getType(uri) == "application/pdf" || uri.toString().endsWith(".pdf", ignoreCase = true)

    private suspend fun scan(context: Context, uri: Uri): Pages? {
        // The renderer owns the descriptor and closes it with itself. A PDF with a password or a broken one does not open.
        val renderer = runCatching { context.contentResolver.openFileDescriptor(uri, "r")?.let(::PdfRenderer) }.getOrNull() ?: return null
        val block = mutableListOf<CoreInput.Word>()
        val single = mutableListOf<CoreInput.Word>()
        renderer.use {
            val pages = renderer.pageCount
            tesseract(context) { api ->
                for (index in 0 until minOf(pages, MAX_PAGES)) {
                    coroutineContext.ensureActive()
                    renderer.openPage(index).use { page ->
                        // Three pixels a point: print of 10 points stands about 30 pixels high.
                        val scale = minOf(3f, LONG_SIDE.toFloat() / maxOf(page.width, page.height, 1))
                        val bitmap = Bitmap.createBitmap((page.width * scale).toInt().coerceAtLeast(1), (page.height * scale).toInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
                        try {
                            Canvas(bitmap).drawColor(Color.WHITE)
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            twice(api, bitmap, index, block, single)
                        } finally { bitmap.recycle() }
                    }
                }
            }
            return Pages(listOf(block, single), pages)
        }
    }

    private fun twice(api: TessBaseAPI, bitmap: Bitmap, page: Int, block: MutableList<CoreInput.Word>, single: MutableList<CoreInput.Word>) {
        block += words(api, bitmap, page, TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK)
        single += words(api, bitmap, page, TessBaseAPI.PageSegMode.PSM_SPARSE_TEXT)
    }

    private fun words(api: TessBaseAPI, bitmap: Bitmap, page: Int, mode: Int): List<CoreInput.Word> {
        api.setPageSegMode(mode)
        // Paper lies in uneven light, so black and white are told apart from place to place.
        api.setVariable("thresholding_method", "2")
        api.setImage(bitmap)
        // Asking for the text is what starts the recognition; the words with their places come after it.
        api.getUTF8Text()
        val found = api.getResultIterator() ?: return emptyList()
        val level = TessBaseAPI.PageIteratorLevel.RIL_WORD
        val out = mutableListOf<CoreInput.Word>()
        try {
            found.begin()
            do {
                val text = found.getUTF8Text(level)?.trim().orEmpty()
                val box = found.getBoundingRect(level) ?: continue
                if (text.isNotEmpty()) out += CoreInput.Word(text, box.left.toDouble(), box.top.toDouble(), box.width().toDouble(), box.height().toDouble(),
                                                             found.confidence(level).toDouble(), page)
            } while (found.next(level))
        } finally { found.delete() }
        api.clear()
        return out
    }

    /** One recogniser for all pages: starting it takes longer than a page. */
    private suspend fun tesseract(context: Context, work: suspend (TessBaseAPI) -> Unit) {
        val root = File(context.filesDir, "tesseract")
        val data = File(root, "tessdata").apply { mkdirs() }
        for (name in listOf("deu.traineddata", "eng.traineddata")) {
            val target = File(data, name)
            if (!target.isFile || target.length() == 0L) context.assets.open("tessdata/$name").use { input -> target.outputStream().use { input.copyTo(it) } }
        }
        val api = TessBaseAPI()
        try { if (api.init(root.absolutePath, "deu+eng")) work(api) } finally { api.recycle() }
    }

    /** Upright, whatever way the phone was held, and no larger than needed. */
    private fun photo(context: Context, uri: Uri): Bitmap? = runCatching {
        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= LONG_SIDE) sample *= 2
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        val degrees = runCatching {
            when (ExifInterface(bytes.inputStream()).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)) {
                ExifInterface.ORIENTATION_ROTATE_90 -> 90f
                ExifInterface.ORIENTATION_ROTATE_180 -> 180f
                ExifInterface.ORIENTATION_ROTATE_270 -> 270f
                else -> 0f
            }
        }.getOrDefault(0f)
        if (degrees == 0f) decoded else Bitmap.createBitmap(decoded, 0, 0, decoded.width, decoded.height, Matrix().apply { postRotate(degrees) }, true)
            .also { if (it !== decoded) decoded.recycle() }
    }.getOrNull()
}
