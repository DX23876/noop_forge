package com.noop.ingest

import android.content.Context
import android.net.Uri
import com.noop.core.CoreImport
import com.noop.core.ImportFailures
import com.noop.data.ImportSummary

/** The nutrition file a wearer picks: the core reads and stores it (`import.file`), the same on both phones. */
object NutritionCsvImporter {

    /** The device id the values stand under, the core's `NutritionCsvImporter.sourceId`. */
    const val SOURCE_ID = "nutrition-csv"

    private const val SOURCE_LABEL = "Nutrition"

    suspend fun importCsv(context: Context, uri: Uri): ImportSummary =
        CoreImport.importFile(context, uri, CoreImport.Kind.NUTRITION, SOURCE_ID, SOURCE_LABEL)
            ?: ImportFailures.of(SOURCE_LABEL, ImportFailures.Source.NUTRITION, ImportFailures.Problem.STORE_UNAVAILABLE)
}
