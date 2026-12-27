package com.noop.location

import android.content.Context
import com.noop.core.CoreForeground
import java.io.File
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * What only the phone knows of the running workout, on disk while it runs: the way with its times, heights and exactness, where it was
 * broken off, and the guided plan's state (iOS `ActiveRouteJournal`). The pulse, the pauses and the start stand in the core's journal beside
 * it (`ActiveWorkoutJournal`), the taps of a running track with [com.noop.ui.LiveExtras]. A phone that kills the app therefore loses nothing
 * but the last seconds.
 *
 * Lines are only ever added, so an interrupted write costs its last line at most and an hour's run stays as cheap as its first minute. They are
 * gathered in memory and written every [INTERVAL_MS], and at once at a pause, a lap, a change of the plan and when the app leaves the screen.
 *
 * It lies under `noBackupFilesDir`, leaves the phone in no backup, and goes once the finished recording is kept elsewhere.
 *
 * Analysis migration required: no.
 */
class WorkoutTrail(private val file: File, private val executor: ExecutorService, private val clock: () -> Long = System::currentTimeMillis) {
    /** A workout read back. [breaks] are the points the way to which is not known, after a pause or a loss. */
    data class Kept(val startMs: Long, val sport: String, val hasRoute: Boolean, val points: List<RoutePoint> = emptyList(), val breaks: List<Int> = emptyList(),
                    val seaLevelM: Double? = null, val guidance: String? = null)

    private val lock = Any()
    private val waiting = StringBuilder()
    private var writtenMs = 0L

    /** A workout begins; whatever stood here belonged to another one. */
    fun begin(startMs: Long, sport: String, hasRoute: Boolean) {
        synchronized(lock) { waiting.setLength(0); writtenMs = clock() }
        executor.execute { runCatching { file.parentFile?.mkdirs(); file.writeText(header(startMs, sport, hasRoute)) } }
    }

    fun point(p: RoutePoint) = add(line(p))
    fun seaLevel(offsetM: Double) = add("s,$offsetM\n")
    fun broken() = add("b\n", now = true)
    fun guidance(json: String) = add("g," + json.replace('\n', ' ') + "\n", now = true)

    private fun add(line: String, now: Boolean = false) {
        val due = synchronized(lock) { waiting.append(line); now || clock() - writtenMs >= INTERVAL_MS }
        if (due) flush()
    }

    /** Writes what waits. */
    fun flush() {
        val text = synchronized(lock) { waiting.toString().also { waiting.setLength(0); writtenMs = clock() } }
        if (text.isEmpty()) return
        // Only beside its own first line: after [clear] nothing may come back.
        executor.execute { runCatching { if (file.exists()) file.appendText(text) } }
    }

    fun clear() {
        synchronized(lock) { waiting.setLength(0) }
        executor.execute { file.delete() }
    }

    /** Reads the workout back, after everything written so far. */
    fun load(): Kept? = runCatching {
        flush()
        executor.submit<Kept?> {
            if (!file.exists()) return@submit null
            val text = file.readText()
            // A line cut off by the end of the app is closed, so that the next one stands alone.
            if (!text.endsWith("\n")) file.appendText("\n")
            parse(text)
        }.get()
    }.getOrNull()

    companion object {
        const val INTERVAL_MS = 5_000L

        @Volatile private var instance: WorkoutTrail? = null

        /** The one of the process, written when the app leaves the screen. */
        fun shared(context: Context): WorkoutTrail = instance ?: synchronized(this) {
            instance ?: WorkoutTrail(File(context.noBackupFilesDir, "active-session/trail.log"),
                                     Executors.newSingleThreadExecutor { r -> Thread(r, "workout-trail").apply { isDaemon = true } }).also { trail ->
                instance = trail
                CoreForeground.addBackgroundListener { trail.flush() }
            }
        }

        internal fun header(startMs: Long, sport: String, hasRoute: Boolean) = "w,$startMs,${if (hasRoute) 1 else 0},${sport.replace('\n', ' ')}\n"
        internal fun line(p: RoutePoint) = "p,${p.tMs},${p.lat},${p.lon},${p.altitudeM ?: "-"},${p.accuracyM ?: "-"}\n"

        /** null without a first line that names the workout. A line that is not whole is left out. */
        internal fun parse(text: String): Kept? {
            val lines = text.split('\n')
            val head = lines.first().split(',', limit = 4).takeIf { it.size == 4 && it[0] == "w" } ?: return null
            val startMs = head[1].toLongOrNull()?.takeIf { it > 0 } ?: return null
            val points = mutableListOf<RoutePoint>(); val breaks = mutableListOf<Int>()
            var sea: Double? = null; var guidance: String? = null
            // The last piece has no line end: it is empty, or was cut off.
            for (l in lines.subList(1, lines.size - 1)) when {
                l.startsWith("p,") -> point(l)?.let(points::add)
                l == "b" -> if (points.isNotEmpty() && breaks.lastOrNull() != points.size) breaks += points.size
                l.startsWith("s,") -> sea = sea ?: l.drop(2).toDoubleOrNull()?.takeIf { it.isFinite() }
                l.startsWith("g,") -> guidance = l.drop(2).takeIf { it.isNotEmpty() }
            }
            return Kept(startMs, head[3], head[2] == "1", points, breaks.filter { it < points.size }, sea, guidance)
        }

        private fun point(line: String): RoutePoint? {
            val f = line.split(',').takeIf { it.size == 6 } ?: return null
            fun number(i: Int) = f[i].toDoubleOrNull()?.takeIf { it.isFinite() }
            val t = f[1].toLongOrNull()?.takeIf { it > 0 } ?: return null
            val lat = number(2)?.takeIf { it in -90.0..90.0 } ?: return null
            val lon = number(3)?.takeIf { it in -180.0..180.0 } ?: return null
            return RoutePoint(lat, lon, t, number(4), number(5))
        }
    }
}
