package com.noop.ingest

/** The files a workout can be given on as. The shared core builds them (`export.route`). */
object RouteExport {
    enum class Format(val ext: String) { GPX("gpx"), FIT("fit") }
}
