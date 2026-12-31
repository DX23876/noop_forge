package com.noop.ui.forge

import android.annotation.SuppressLint
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.webkit.JavascriptInterface
import android.webkit.RenderProcessGoneDetail
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.OpenInFull
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Replay
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.viewinterop.AndroidView
import com.noop.core.CoreTrainingLibrary
import com.noop.core.StudioText
import com.noop.ui.rememberPoseStill
import org.json.JSONObject
import java.io.ByteArrayInputStream

/**
 * The exercises with a turnable 3D figure (iOS `Exercise3DCatalog`), found by the media id the core gives.
 * The page, the figure and the movements are the iPhone's own files (`Exercise3D/`), copied into the assets by the build.
 */
internal object Exercise3DCatalog {
    const val FOLDER = "Exercise3D"
    @Volatile private var animations: Map<String, String>? = null
    @Volatile private var mediaIds: Map<String, String>? = null

    fun animation(context: Context, exercise: CoreTrainingLibrary.Row): String? = exercise.mediaId?.let { all(context)[it] }

    /** The same by the exercise's own id; reads the core's catalogue once, so never on the main thread. */
    fun animation(context: Context, exerciseId: String): String? {
        val ids = mediaIds ?: CoreTrainingLibrary.catalog()?.exercises
            ?.mapNotNull { row -> row.mediaId?.let { row.id to it } }?.toMap()?.also { mediaIds = it } ?: return null
        return ids[exerciseId]?.let { all(context)[it] }
    }

    /** The asset with the figure's small picture for lists. */
    fun still(animation: String): String = "$FOLDER/stills/$animation.webp"

    /** True where the figure shows the whole catalogue, so nothing has to be downloaded to see an exercise. */
    fun coversCatalog(context: Context): Boolean = all(context).size >= 1000

    /** True while only some exercises have a figure, so the library offers to list just those. */
    fun isPartial(context: Context): Boolean = all(context).size in 1..999

    private fun all(context: Context): Map<String, String> = animations ?: runCatching {
        val o = JSONObject(context.assets.open("$FOLDER/index.json").bufferedReader().use { it.readText() })
        o.keys().asSequence().associateWith { o.getString(it) }
    }.getOrDefault(emptyMap()).also { animations = it }
}

/** The figure in an exercise's instructions: it plays on its own, a sideways drag turns it, the button opens it large. */
@Composable
internal fun Exercise3DCard(animation: String, title: String, height: Dp = 340.dp, otherwise: @Composable () -> Unit) {
    val still = rememberPoseStill()
    var large by rememberSaveable(animation) { mutableStateOf(false) }
    var failed by remember(animation) { mutableStateOf(false) }
    if (failed) { otherwise(); return }
    val zoom = StudioText.t("Zoom in")
    Box(Modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(ForgeMetrics.cardRadius))) {
        // Two pages never draw at the same time.
        Exercise3DFigure(animation, title, free = false, playing = !still, asleep = large, resets = 0, onFailed = { failed = true })
        IconButton(onClick = { large = true }, modifier = Modifier.align(Alignment.BottomEnd).padding(ForgeMetrics.space2)
                .background(Forge.colors.surface, CircleShape).semantics { contentDescription = zoom }) {
            Icon(Icons.Rounded.OpenInFull, null, tint = Forge.colors.text)
        }
    }
    if (large) ForgeOverlayPage(onDismiss = { large = false }) { Exercise3DScreen(animation, title, !still) { large = false } }
}

@Composable
private fun Exercise3DScreen(animation: String, title: String, startsPlaying: Boolean, onClose: () -> Unit) {
    var playing by rememberSaveable { mutableStateOf(startsPlaying) }
    var resets by remember { mutableIntStateOf(0) }
    val colors = Forge.colors
    Column(Modifier.fillMaxSize().background(colors.canvas).statusBarsPadding().navigationBarsPadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
            IconButton(onClick = onClose) { Icon(Icons.Rounded.Close, StudioText.t("Close"), tint = colors.text) }
            Text(title, style = Forge.type.headline, color = colors.text, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        }
        Box(Modifier.fillMaxWidth().weight(1f)) {
            Exercise3DFigure(animation, title, free = true, playing = playing, asleep = false, resets = resets, onFailed = onClose)
        }
        Row(Modifier.fillMaxWidth().padding(horizontal = ForgeMetrics.space2), horizontalArrangement = Arrangement.SpaceBetween) {
            IconButton(onClick = { playing = !playing }) {
                Icon(if (playing) Icons.Rounded.Pause else Icons.Rounded.PlayArrow,
                     if (playing) StudioText.t("Pause") else StudioText.t("Resume"), tint = colors.text)
            }
            IconButton(onClick = { resets++ }) { Icon(Icons.Rounded.Replay, StudioText.t("Reset"), tint = colors.text) }
        }
    }
}

@Composable
internal fun Exercise3DFigure(animation: String, title: String, free: Boolean, playing: Boolean, asleep: Boolean, resets: Int, onFailed: () -> Unit) {
    var shown by remember(animation) { mutableStateOf(false) }
    val label = StudioText.t("Exercise demonstration for %@", title)
    Box(Modifier.fillMaxSize().background(Forge.colors.surface).semantics { contentDescription = label }, contentAlignment = Alignment.Center) {
        AndroidView(modifier = Modifier.fillMaxSize().alpha(if (shown) 1f else 0f),
            factory = { context -> android.widget.FrameLayout(context).also { frame ->
                // A phone without a usable WebView keeps the picture it had before.
                val stage = runCatching { Exercise3DStage(context) }.getOrNull()
                if (stage == null) frame.post(onFailed) else { frame.tag = stage; frame.addView(stage.view) }
            } },
            update = { frame -> (frame.tag as? Exercise3DStage)?.let { stage ->
                stage.onShown = { if (it == animation) shown = true }
                stage.onFailed = onFailed
                stage.wish(Exercise3DStage.Wish(animation, free, playing, asleep, resets))
            } },
            onRelease = { frame -> (frame.tag as? Exercise3DStage)?.close(); frame.removeAllViews() })
        if (!shown) CircularProgressIndicator(color = Forge.colors.textSecondary)
    }
}

/** One drawing of the figure: a web view that can reach nothing but the app's own `Exercise3D` folder. */
@SuppressLint("SetJavaScriptEnabled", "ViewConstructor")
private class Exercise3DStage(context: Context) {
    data class Wish(val animation: String, val free: Boolean, val playing: Boolean, val asleep: Boolean, val resets: Int)

    val view = WebView(context)
    var onShown: (String) -> Unit = {}
    var onFailed: () -> Unit = {}
    private val main = Handler(Looper.getMainLooper())
    private val assets = context.applicationContext.assets
    private var ready = false
    private var closed = false
    private var wanted: Wish? = null
    private var sent: Wish? = null

    init {
        view.settings.apply {
            javaScriptEnabled = true
            allowFileAccess = false
            allowContentAccess = false
        }
        view.setBackgroundColor(android.graphics.Color.TRANSPARENT)
        view.isVerticalScrollBarEnabled = false
        view.isHorizontalScrollBarEnabled = false
        view.addJavascriptInterface(this, "forge3dAndroid")
        view.webViewClient = object : WebViewClient() {
            // Every request is answered here, so none of them reaches the network.
            override fun shouldInterceptRequest(view: WebView, request: WebResourceRequest): WebResourceResponse = answer(request)
            override fun shouldOverrideUrlLoading(view: WebView, request: WebResourceRequest): Boolean = true
            // The system may end the web process: the page then shows what it had before the figure.
            override fun onRenderProcessGone(view: WebView, detail: RenderProcessGoneDetail): Boolean {
                if (!closed) { close(); onFailed() }
                return true
            }
        }
        view.loadUrl("$ORIGIN/index.html")
    }

    fun wish(wish: Wish) { wanted = wish; send() }

    fun close() {
        if (closed) return
        closed = true
        main.removeCallbacksAndMessages(null)
        view.stopLoading()
        (view.parent as? android.view.ViewGroup)?.removeView(view)
        view.destroy()
    }

    /** What the page says (`app.js` `tell`); it arrives on a thread of the web view. */
    @JavascriptInterface
    fun post(kind: String, detail: String) {
        main.post {
            if (closed) return@post
            when (kind) {
                "ready" -> { ready = true; send() }
                "shown" -> onShown(detail)
                "failed" -> onFailed()
            }
        }
    }

    /** Tells the page only what is new to it. */
    private fun send() {
        val wish = wanted ?: return
        val old = sent
        if (!ready || closed || wish == old) return
        sent = wish
        if (old?.asleep != wish.asleep) run("forge.sleep(${wish.asleep})")
        if (old?.playing != wish.playing) run("forge.play(${wish.playing})")
        if (old?.animation != wish.animation || old.free != wish.free) run("forge.show(${JSONObject.quote(wish.animation)}, ${wish.free})")
        else if (old.resets != wish.resets) run("forge.reset()")
    }

    private fun run(script: String) = view.evaluateJavascript(script, null)

    private fun answer(request: WebResourceRequest): WebResourceResponse {
        val name = exercise3DAsset(request.url.toString())
        val data = name?.let { runCatching { assets.open(it).use { file -> file.readBytes() } }.getOrNull() }
            ?: return WebResourceResponse("text/plain", "utf-8", 404, "Not Found", emptyMap(), ByteArrayInputStream(ByteArray(0)))
        val type = when (name.substringAfterLast('.')) {
            "html" -> "text/html"; "js" -> "text/javascript"; "json" -> "application/json"; else -> "application/octet-stream"
        }
        return WebResourceResponse(type, if (type == "application/octet-stream") null else "utf-8", ByteArrayInputStream(data))
    }

    companion object { const val ORIGIN = "https://forge3d.invalid" }
}

/** The asset behind an address of the figure's page, null for any other address. The build stores `.gz` as `.gzip`, since Android's packager unpacks `.gz`. */
internal fun exercise3DAsset(url: String): String? {
    val path = url.substringBefore('?').substringBefore('#').removePrefix("https://forge3d.invalid/").takeIf { it != url && it.isNotEmpty() } ?: return null
    if (path.split('/').any { it.isEmpty() || it == ".." || it == "." } || '%' in path || '\\' in path) return null
    return "${Exercise3DCatalog.FOLDER}/" + if (path.endsWith(".gz")) "${path}ip" else path
}
