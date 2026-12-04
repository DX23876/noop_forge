package com.noop

import android.content.Context
import android.os.Build
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter
import java.security.MessageDigest

/**
 * Captures the last uncaught exception to a file so a crash that only reproduces on a user's own
 * device — a deterministic crash on a specific data shape, like the Insights tab (#224/#267) — lands
 * in the shareable strap log instead of being lost to a logcat no one can reach without adb. The
 * handler records the trace, then chains to the previous handler so the process still dies normally
 * (we never swallow the crash). [LogExport] appends [lastCrash] to the strap log header.
 */
object CrashCapture {
    private const val FILE = "last_crash.txt"
    private const val PREFS = "noop_crash_capture"
    private const val ACKNOWLEDGED = "acknowledged_fingerprint"
    private const val EXIT_SEEN_AT = "exit_record_seen_at"

    fun install(context: Context) {
        val appContext = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, throwable ->
            // The handler itself must never throw, or we replace one crash with another.
            runCatching {
                val sw = StringWriter()
                throwable.printStackTrace(PrintWriter(sw))
                val text = buildString {
                    append(crashHeader(
                        whenText = java.util.Date().toString(),
                        threadName = thread.name,
                        appVersion = BuildConfig.VERSION_NAME,
                        versionCode = BuildConfig.VERSION_CODE,
                        packageName = appContext.packageName,
                        androidRelease = Build.VERSION.RELEASE,
                        sdk = Build.VERSION.SDK_INT,
                        manufacturer = Build.MANUFACTURER,
                        model = Build.MODEL,
                    ))
                    // What the heap looked like and what the core bridge last moved. A heap death names
                    // the next allocation, not the one that filled the heap, so without these two the
                    // report blames whichever small call happened to be in flight (2026-11-19).
                    //
                    // Wrapped on their own: this path runs while the heap is at its limit, so an
                    // allocation here can fail, and one that escaped would take the whole report down
                    // with it — the trace, which is the part that has always been written, included.
                    runCatching {
                        val runtime = Runtime.getRuntime()
                        appendLine(heapLine(max = runtime.maxMemory(), total = runtime.totalMemory(),
                                            free = runtime.freeMemory()))
                        com.noop.core.CoreCallTrail.report()?.let { append(it) }
                    }
                    appendLine(sw.toString())
                }
                File(appContext.filesDir, FILE).writeText(text)
            }
            previous?.uncaughtException(thread, throwable)
        }
    }

    /**
     * Records a death the uncaught-exception handler cannot see: a crash in the native core (Swift over JNI),
     * an ANR, or the system killing NOOP while it was on screen. Android keeps these as exit records
     * (API 30+), so the next launch writes one into the same crash file and the recovery screen shows it.
     * Without this, a start that dies in the core leaves nothing to copy (issue 81: "crashes as I boot,
     * can't make a log"). A Java crash the handler already wrote is newer than its exit record and wins.
     */
    fun captureExitInfo(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        runCatching {
            val app = context.applicationContext
            val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val seenAt = prefs.getLong(EXIT_SEEN_AT, 0L)
            val am = app.getSystemService(Context.ACTIVITY_SERVICE) as android.app.ActivityManager
            val info = am.getHistoricalProcessExitReasons(app.packageName, 0, 1).firstOrNull() ?: return
            if (info.timestamp <= seenAt) return
            prefs.edit().putLong(EXIT_SEEN_AT, info.timestamp).commit()
            val onScreen = info.importance <= android.app.ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
            if (!exitWorthReporting(info.reason, onScreen)) return
            // A death under a build since replaced is not news, as for [pendingCrash].
            val lastUpdate = runCatching {
                app.packageManager.getPackageInfo(app.packageName, 0).lastUpdateTime
            }.getOrDefault(0L)
            if (isPreUpgradeCrash(info.timestamp, lastUpdate)) return
            val file = File(app.filesDir, FILE)
            if (file.exists() && file.lastModified() >= info.timestamp - 5_000L) return
            val text = buildString {
                append(crashHeader(
                    whenText = java.util.Date(info.timestamp).toString(),
                    threadName = "(process exit record)",
                    appVersion = BuildConfig.VERSION_NAME,
                    versionCode = BuildConfig.VERSION_CODE,
                    packageName = app.packageName,
                    androidRelease = Build.VERSION.RELEASE,
                    sdk = Build.VERSION.SDK_INT,
                    manufacturer = Build.MANUFACTURER,
                    model = Build.MODEL,
                ))
                appendLine("exit:   ${exitReasonName(info.reason)} · ${info.description ?: "no description"}")
                appendLine("memory: pss ${info.pss / 1024} MB, rss ${info.rss / 1024} MB")
                if (info.reason == android.app.ApplicationExitInfo.REASON_ANR) {
                    runCatching {
                        info.traceInputStream?.bufferedReader()?.use { r ->
                            val chars = CharArray(16_000)
                            val n = r.read(chars)
                            if (n > 0) append(String(chars, 0, n))
                        }
                    }
                }
            }
            file.writeText(text)
        }
    }

    internal fun exitWorthReporting(reason: Int, onScreen: Boolean): Boolean = when (reason) {
        android.app.ApplicationExitInfo.REASON_CRASH_NATIVE,
        android.app.ApplicationExitInfo.REASON_ANR,
        android.app.ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> true
        android.app.ApplicationExitInfo.REASON_LOW_MEMORY,
        android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE,
        android.app.ApplicationExitInfo.REASON_SIGNALED -> onScreen
        else -> false
    }

    private fun exitReasonName(reason: Int): String = when (reason) {
        android.app.ApplicationExitInfo.REASON_CRASH_NATIVE -> "native crash (core)"
        android.app.ApplicationExitInfo.REASON_ANR -> "not responding (ANR)"
        android.app.ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "failed to start"
        android.app.ApplicationExitInfo.REASON_LOW_MEMORY -> "killed for low memory"
        android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "killed for excessive resource use"
        android.app.ApplicationExitInfo.REASON_SIGNALED -> "killed by a signal"
        else -> "reason $reason"
    }

    /** The captured crash text, or null if there hasn't been one. Surfaced by [LogExport]. */
    fun lastCrash(context: Context): String? {
        val f = File(context.applicationContext.filesDir, FILE)
        if (!f.exists()) return null
        return runCatching { f.readText() }.getOrNull()?.ifBlank { null }
    }

    /**
     * A crash not yet dismissed by the user, shown before launch touches the database or BLE stack.
     *
     * TOTAL, like [lastCrash] beside it: this is the FIRST thing `MainActivity.onCreate` runs, so a
     * throw here does not degrade the recovery screen — it stops the app starting at all, on every
     * launch, with no screen left to explain why. A crash-recovery feature that bricks startup is a
     * worse failure than the crash it exists to report, so any failure reading the acknowledgement
     * yields null and normal startup proceeds.
     */
    fun pendingCrash(context: Context): String? = runCatching {
        val app = context.applicationContext
        val crash = lastCrash(context) ?: return@runCatching null
        // A crash from a build the user has already replaced is not news. The capture handler has written
        // this file since June while the screen that surfaces it landed in August, so on the first launch
        // after upgrading, every install carrying an old crash would open on "NOOP stopped unexpectedly"
        // for something survived weeks earlier — which is how this was found: a 53-day-old crash greeted a
        // staging build that had not crashed at all.
        val lastUpdate = runCatching {
            app.packageManager.getPackageInfo(app.packageName, 0).lastUpdateTime
        }.getOrDefault(0L)
        if (isPreUpgradeCrash(File(app.filesDir, FILE).lastModified(), lastUpdate)) return@runCatching null
        val acknowledged = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(ACKNOWLEDGED, null)
        crash.takeIf { isPending(fingerprint(it), acknowledged) }
    }.getOrNull()

    /**
     * Keep the crash for diagnostics, but allow the next launch attempt to continue.
     *
     * `commit()` rather than `apply()`: the caller recreates the Activity immediately, and a process
     * death between the two would lose an asynchronous write and put the same crash back in front of
     * the user. The write is one small string on a path taken once per crash, so paying for durability
     * here costs nothing measurable and removes the only way this can repeat itself.
     */
    fun acknowledge(context: Context, crash: String) {
        runCatching {
            context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putString(ACKNOWLEDGED, fingerprint(crash)).commit()
        }
    }

    /**
     * Whether a stored crash belongs to a build the user is no longer running.
     *
     * `lastUpdateTime` is when this APK was installed or updated, so a crash file older than it was
     * written by a version that has since been replaced. The file is NOT deleted — the strap log and the
     * test bundle still carry it, which is exactly how the long-standing R8 minification crash trace was
     * recovered — it simply stops opening the app on a recovery screen.
     *
     * Fails toward SHOWING. If either timestamp is unknown (0), this returns false and the crash surfaces
     * as before: the screen exists to report crashes, so an occasional stale one is a smaller failure than
     * silently swallowing a real one. The acknowledgement fingerprint still caps that at a single screen.
     */
    internal fun isPreUpgradeCrash(crashModifiedMs: Long, lastUpdateMs: Long): Boolean =
        crashModifiedMs > 0L && lastUpdateMs > 0L && crashModifiedMs < lastUpdateMs

    internal fun isPending(fingerprint: String, acknowledged: String?) = fingerprint != acknowledged

    internal fun fingerprint(text: String): String = MessageDigest.getInstance("SHA-256")
        .digest(text.toByteArray(Charsets.UTF_8))
        .joinToString("") { "%02x".format(it) }

    /**
     * The Java heap at the moment of the crash. Written for every crash, not only an out-of-memory one:
     * a heap near its limit is context for a crash that reads as something else, and it costs one line.
     */
    internal fun heapLine(max: Long, total: Long, free: Long): String {
        fun mb(bytes: Long) = "${bytes / (1024 * 1024)} MB"
        return "heap:   ${mb(total - free)} used of ${mb(total)} taken, limit ${mb(max)}"
    }

    internal fun crashHeader(
        whenText: String,
        threadName: String,
        appVersion: String,
        versionCode: Int,
        packageName: String,
        androidRelease: String,
        sdk: Int,
        manufacturer: String,
        model: String,
    ) = buildString {
        appendLine("when:   $whenText")
        appendLine("app:    $appVersion ($versionCode) · $packageName")
        appendLine("os:     Android $androidRelease (API $sdk)")
        appendLine("device: $manufacturer $model")
        appendLine("thread: $threadName")
    }
}
