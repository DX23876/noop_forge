package com.noop.testcentre

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.PixelCopy
import android.view.View
import android.view.WindowManager
import android.view.inspector.WindowInspector
import androidx.annotation.RequiresApi
import com.noop.ui.forge.ReportPicture
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import kotlin.coroutines.resume

/**
 * Captures the current screen as PNG bytes for the Display & Performance test mode's export bundle
 * (Kotlin twin of the Swift DisplayScreenshot).
 *
 * The PNG is BINARY image bytes, not a text line, so it is NOT run through the strap-log PII scrub (that
 * is correct: redaction scrubs text identifiers, not pixels). The screenshot IS covered by the mandatory
 * review-before-share gate: the report never ships until the user taps Share, and the gate names the
 * attachment. A capture only ever happens for the DISPLAY profile, gated by the screen behind
 * testCentre.active(DISPLAY), so a non-display report never grabs a shot.
 */
object DisplayScreenshot {

    /** The in-zip name of the captured screenshot, matching the Swift bundle name. */
    const val BUNDLE_NAME = "screenshot.png"

    /**
     * Capture the current Activity's decor view as PNG bytes, or null if there is no Activity / the draw
     * failed. Called on the main thread (the Report button tap path), so it can draw the view directly.
     * Drawing the decor view into a software Bitmap shows exactly what is on screen (including the
     * possibly-broken frame the user is reporting), with no async PixelCopy round-trip.
     */
    fun capturePNG(context: Context): ByteArray? = runCatching {
        val activity = context.findActivity() ?: return null
        val view = activity.window?.decorView ?: return null
        val w = view.width
        val h = view.height
        if (w <= 0 || h <= 0) return null
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        out.toByteArray()
    }.getOrNull()

    /**
     * The page in front for a problem report, cut down to what a report can carry (JPEG), or null. PixelCopy instead of
     * a software draw, which fails on a page with hardware pictures; a sheet or dialog lies in a window of its own and
     * is drawn over it. A page the app keeps out of screenshots stays out of this one too. Main thread.
     */
    suspend fun capturePage(context: Context): ByteArray? = runCatching {
        val activity = context.findActivity() ?: return null
        val window = activity.window ?: return null
        if (window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE != 0) return null
        val decor = window.decorView
        if (decor.width <= 0 || decor.height <= 0) return null
        val bitmap = Bitmap.createBitmap(decor.width, decor.height, Bitmap.Config.ARGB_8888)
        val copied = suspendCancellableCoroutine<Boolean> { done ->
            PixelCopy.request(window, bitmap, { result -> done.resume(result == PixelCopy.SUCCESS) },
                              Handler(Looper.getMainLooper()))
        }
        if (!copied) return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) drawWindowsOver(decor, bitmap)
        withContext(Dispatchers.Default) { ReportPicture.encoded(bitmap) }
    }.getOrNull()

    @RequiresApi(Build.VERSION_CODES.Q)
    private fun drawWindowsOver(decor: View, bitmap: Bitmap) {
        val canvas = Canvas(bitmap)
        val origin = IntArray(2).also(decor::getLocationOnScreen)
        val at = IntArray(2)
        for (view in WindowInspector.getGlobalWindowViews()) {
            if (view === decor || !view.isShown || view.width <= 0) continue
            view.getLocationOnScreen(at)
            canvas.save()
            canvas.translate((at[0] - origin[0]).toFloat(), (at[1] - origin[1]).toFloat())
            // A window that cannot be drawn in software is left out; the page under it is still worth sending.
            runCatching { view.draw(canvas) }
            canvas.restore()
        }
    }

    /** Walk the ContextWrapper chain to the hosting Activity, or null (e.g. an application context). */
    private fun Context.findActivity(): Activity? {
        var ctx: Context? = this
        while (ctx is ContextWrapper) {
            if (ctx is Activity) return ctx
            ctx = ctx.baseContext
        }
        return null
    }
}
