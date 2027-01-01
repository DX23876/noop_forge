package com.noop.ingest

import android.content.Context
import android.net.Uri
import com.noop.core.CoreImport
import com.noop.core.ImportFailures
import com.noop.core.StudioText
import com.noop.data.ImportSummary

/** The workout file a wearer picks (GPX, TCX or FIT): the core reads and stores it (`import.file`), the same on both phones. */
object ActivityFileImporter {

    /** The device id the workouts stand under, the core's `ActivityFileImporter.sourceId`. */
    const val SOURCE_ID = "activity-file"

    private const val SOURCE_LABEL = "Workout file"

    suspend fun importExport(context: Context, uri: Uri): ImportSummary {
        val summary = CoreImport.importFile(context, uri, CoreImport.Kind.ACTIVITY, SOURCE_ID, SOURCE_LABEL)
            ?: return ImportFailures.of(SOURCE_LABEL, ImportFailures.Source.ACTIVITY, ImportFailures.Problem.STORE_UNAVAILABLE)
        return if (summary.failed) summary else summary.copy(message = StudioText.t("Imported 1 workout"))
    }
}
