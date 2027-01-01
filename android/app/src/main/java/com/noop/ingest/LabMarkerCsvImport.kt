package com.noop.ingest

import android.content.Context
import android.net.Uri
import com.noop.core.CoreImport
import com.noop.core.ImportFailures
import com.noop.data.ImportSummary
import java.text.Normalizer

/** The file of lab values a wearer picks: the core reads and stores it (`import.file`), the same on both phones. */
object LabMarkerCsvImport {

    /** The strap device id Lab Book rows live under (matches LabBookScreen). */
    private const val LAB_STRAP_DEVICE_ID = "my-whoop"

    private const val SOURCE_LABEL = "Lab Book CSV"

    suspend fun importCsv(context: Context, uri: Uri): ImportSummary =
        CoreImport.importFile(context, uri, CoreImport.Kind.MARKERS, LAB_STRAP_DEVICE_ID, SOURCE_LABEL)
            ?: ImportFailures.of(SOURCE_LABEL, ImportFailures.Source.MARKERS, ImportFailures.Problem.STORE_UNAVAILABLE)

    /**
     * The `custom_<slug>` key for an unrecognised marker name. MUST stay byte-identical
     * to the manual editor's MarkerUnits.slug (ui/MarkerEditorScreen.kt) so a CSV custom
     * marker folds onto a hand-added one (the editor delegates here). Returns "" for a name
     * with no usable characters.
     *
     * "%" becomes its own `pct` token: a lab export lists a white-cell differential as both a
     * count and a percentage ("LYMPH" 1.9 and "LYMPH %" 31.2), and mapping "%" to "_" like any
     * other punctuation gave both `custom_lymph`, so the second row of the day overwrote the
     * first. The token is joined to a letter/digit neighbour by one "_" (a non-alphanumeric
     * neighbour already maps to "_"), so "LYMPH %", "LYMPH%" and "Lymph (%)" all give
     * `custom_lymph_pct`. Names without "%" keep their keys except those containing Unicode
     * number letters or other numbers, which Android previously replaced with underscores (#2351).
     * Swift twin: `LabMarkerCsvImport.customKey`. NFC-composable names produce the same key;
     * Swift's grapheme clusters and Kotlin's code points can differ for uncomposed marks.
     */
    internal fun customKey(name: String): String {
        val lowered = Normalizer.normalize(name, Normalizer.Form.NFC).trim().lowercase()
        // Swift Character.isNumber also keeps Unicode letter/other numbers (e.g. Ⅻ, ²).
        // Swift twin: `LabMarkerCsvImport.isWordChar`.
        fun isWordChar(cp: Int): Boolean = Character.isLetterOrDigit(cp) ||
            Character.getType(cp) == Character.LETTER_NUMBER.toInt() ||
            Character.getType(cp) == Character.OTHER_NUMBER.toInt()
        val chars = lowered.codePoints().toArray()
        val mapped = buildString {
            chars.forEachIndexed { i, ch ->
                if (ch == '%'.code) {
                    if (i > 0 && isWordChar(chars[i - 1])) append('_')
                    append("pct")
                    if (i + 1 < chars.size && isWordChar(chars[i + 1])) append('_')
                } else {
                    if (isWordChar(ch)) appendCodePoint(ch) else append('_')
                }
            }
        }
        val collapsed = mapped.replace("__", "_").trim('_')
        return if (collapsed.isEmpty()) "" else "custom_$collapsed"
    }
}
