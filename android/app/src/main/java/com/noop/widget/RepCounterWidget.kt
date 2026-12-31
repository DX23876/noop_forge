package com.noop.widget

import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.longPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.LinearProgressIndicator
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionSendBroadcast
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.state.GlanceStateDefinition
import androidx.glance.state.PreferencesGlanceStateDefinition
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.noop.R
import com.noop.core.CoreRepCounter
import com.noop.core.CoreStudio.objects
import com.noop.ui.AppLanguagePrefs
import java.util.UUID
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

/**
 * The quick counter's widget, as iOS's `NOOPRepCounterWidget`: the day's repetitions and one tap that adds the next ones, without
 * opening the app. It draws the rows the core worded (`counter.board`), kept in the widgets' preferences. A row's token names what
 * was on screen: the tap is stored under it and the row gets a new one, so one drawing tapped twice counts once.
 *
 * Analysis migration required: no.
 */
object RepCounterWidgets {
    private const val PREFS = "noop_widget"
    private const val KEY = "repCounterWidget"
    private fun firstKey(id: Int) = "repCounterWidgetFirst.$id"
    private val lock = Mutex()

    data class Row(val id: String, val name: String, val total: Int, val target: Int?, val amount: Int, val line: String,
                   val spoken: String, val used: Boolean, val met: Boolean, val token: String) {
        val share: Float? get() = target?.takeIf { it > 0 }?.let { (total.toFloat() / it).coerceIn(0f, 1f) }
    }

    data class Payload(val validUntil: Long, val rows: List<Row>) {
        /** The rows as they read now: after the day turned nothing is counted yet. */
        fun rows(nowSec: Long): List<Row> = if (nowSec < validUntil) rows
            else rows.map { it.copy(total = 0, met = false, line = it.target?.let { t -> "0 / $t" } ?: "0") }

        /** The chosen movement first, then those in use. */
        fun shown(first: String?, nowSec: Long): List<Row> {
            val all = rows(nowSec)
            val lead = all.firstOrNull { it.id == first } ?: all.firstOrNull() ?: return emptyList()
            return listOf(lead) + all.filter { it.id != lead.id && it.used }
        }
    }

    private fun prefs(context: Context) = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /** Null follows the app. */
    fun first(context: Context, widgetId: Int): String? = prefs(context).getString(firstKey(widgetId), null)
    fun choose(context: Context, widgetId: Int, move: String?) {
        prefs(context).edit().apply { if (move == null) remove(firstKey(widgetId)) else putString(firstKey(widgetId), move) }.commit()
    }
    fun forget(context: Context, widgetIds: IntArray) {
        prefs(context).edit().apply { widgetIds.forEach { remove(firstKey(it)) } }.apply()
    }

    private fun placed(context: Context): Boolean = AppWidgetManager.getInstance(context)
        .getAppWidgetIds(ComponentName(context, RepCounterWidgetReceiver::class.java)).isNotEmpty()

    fun stored(context: Context): Payload? = runCatching {
        val o = JSONObject(prefs(context).getString(KEY, null) ?: return null)
        Payload(o.getLong("validUntil"), o.getJSONArray("rows").objects().map { r ->
            Row(r.getString("id"), r.getString("name"), r.getInt("total"), if (r.isNull("target")) null else r.getInt("target"), r.getInt("amount"),
                r.getString("line"), r.getString("spoken"), r.optBoolean("used"), r.optBoolean("met"), r.getString("token"))
        })
    }.getOrNull()

    /** Keeps what the core counted. [spent] is the token just stored: its row gets a new one. True when something changed. */
    private fun keep(context: Context, page: JSONObject, spent: String?): Boolean {
        val tokens = stored(context)?.rows.orEmpty().associate { it.id to it.token }
        val rows = page.optJSONArray("rows").objects().map { r ->
            val token = tokens[r.getString("id")]?.takeIf { it != spent } ?: UUID.randomUUID().toString()
            JSONObject().put("id", r.getString("id")).put("name", r.getString("name")).put("total", r.getInt("total"))
                .put("target", if (r.isNull("target")) JSONObject.NULL else r.getInt("target")).put("amount", r.getInt("amount"))
                .put("line", r.getString("line")).put("spoken", r.getString("spoken")).put("used", r.optBoolean("used")).put("met", r.optBoolean("met"))
                .put("token", token)
        }
        val text = JSONObject().put("validUntil", page.getLong("validUntil")).put("rows", JSONArray(rows)).toString()
        if (prefs(context).getString(KEY, null) == text) return false
        prefs(context).edit().putString(KEY, text).commit()
        return true
    }

    /** Brings the counts up to date when the app comes to the front or leaves it, and after a change on its page. */
    suspend fun refresh(context: Context, redrawAfter: Boolean = true, always: Boolean = false) {
        val app = context.applicationContext
        if (!always && !placed(app)) return
        val changed = lock.withLock { CoreRepCounter.board(app).json?.optJSONObject("page")?.let { keep(app, it, null) } ?: false }
        if (changed && redrawAfter) redraw(app)
    }

    fun refreshSoon(context: Context) {
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch { runCatching { refresh(context) } }
    }

    /** One tap. Not stored: the row keeps its token, so the same tap can be made again. An older drawing only shows what is counted. */
    suspend fun tap(context: Context, move: String, token: String) {
        val app = context.applicationContext
        lock.withLock {
            val row = stored(app)?.rows?.firstOrNull { it.id == move } ?: return
            if (row.token == token) CoreRepCounter.tap(app, move, row.amount, token).json?.optJSONObject("page")?.let { keep(app, it, token) }
        }
        redraw(app)
    }

    internal val STAMP = longPreferencesKey("repCounterRedraw")

    /** A new stamp in each widget's Glance state makes a running session recompose (see `WeightWidgets.redraw`). */
    suspend fun redraw(context: Context) {
        val stamp = System.nanoTime()
        runCatching {
            GlanceAppWidgetManager(context).getGlanceIds(RepCounterWidget::class.java).forEach { id ->
                updateAppWidgetState(context, id) { it[STAMP] = stamp }
                RepCounterWidget().update(context, id)
            }
        }
    }
}

class RepCounterWidget : GlanceAppWidget() {
    override val stateDefinition: GlanceStateDefinition<*> = PreferencesGlanceStateDefinition
    override val sizeMode: SizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val dark = WidgetTheme.isDark(context)
        val widgetId = runCatching { GlanceAppWidgetManager(context).getAppWidgetId(id) }.getOrDefault(-1)
        // The first widget placed finds no rows yet: word them once here, off the main thread.
        if (RepCounterWidgets.stored(context) == null) withContext(Dispatchers.IO) {
            runCatching { RepCounterWidgets.refresh(context, redrawAfter = false, always = true) }
        }
        provideContent {
            currentState<Preferences>()[RepCounterWidgets.STAMP]  // read so a redraw's new stamp recomposes this
            val rows = RepCounterWidgets.stored(context)?.shown(RepCounterWidgets.first(context, widgetId), System.currentTimeMillis() / 1000L).orEmpty()
            Content(rows, WidgetTheme.palette(dark))
        }
    }

    @Composable
    private fun Content(rows: List<RepCounterWidgets.Row>, ink: WidgetPalette) {
        val context = LocalContext.current
        val size = LocalSize.current
        Column(GlanceModifier.fillMaxSize().background(ink.canvas).cornerRadius(ink.panelRadius)
                   .clickable(openPageAction(context, WidgetPage.Counter)).padding(widgetPadding(size))) {
            val first = rows.firstOrNull()
            if (first == null) Text(AppLanguagePrefs.wrap(context).getString(R.string.ql_widget_empty), style = TextStyle(color = ColorProvider(ink.secondary), fontSize = 12.sp))
            else if (size.width < 220.dp) Small(first, ink, size)
            else {
                val fits = ((size.height.value - 24) / 52).toInt().coerceIn(1, 3)
                rows.take(fits).forEachIndexed { i, row ->
                    if (i > 0) Spacer(GlanceModifier.height(8.dp))
                    Box(GlanceModifier.fillMaxWidth().defaultWeight(), contentAlignment = Alignment.CenterStart) { Line(row, ink, size) }
                }
            }
        }
    }

    /** One movement: the count large, its bar, the button at the whole width. */
    @Composable
    private fun ColumnScope.Small(row: RepCounterWidgets.Row, ink: WidgetPalette, size: DpSize) {
        Text(row.name, maxLines = 1, style = TextStyle(color = ColorProvider(ink.text), fontSize = 14.sp, fontWeight = FontWeight.Medium))
        Row(GlanceModifier.semantics { contentDescription = row.line }, verticalAlignment = Alignment.Bottom) {
            Text(row.total.toString(), maxLines = 1, style = TextStyle(color = ColorProvider(ink.text), fontSize = widgetFigureSp(size).sp, fontWeight = FontWeight.Bold))
            row.target?.let { Text(" / " + it, maxLines = 1, style = TextStyle(color = ColorProvider(ink.secondary), fontSize = 12.sp)) }
        }
        row.share?.let { Bar(it, row.met, ink, size.width - 32.dp) }
        Spacer(GlanceModifier.defaultWeight())
        Add(row, ink, GlanceModifier.fillMaxWidth().height(48.dp))
    }

    @Composable
    private fun Line(row: RepCounterWidgets.Row, ink: WidgetPalette, size: DpSize) {
        Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(GlanceModifier.defaultWeight().semantics { contentDescription = row.name + ": " + row.line }) {
                Row(GlanceModifier.fillMaxWidth()) {
                    Text(row.name, GlanceModifier.defaultWeight(), maxLines = 1, style = TextStyle(color = ColorProvider(ink.text), fontSize = 13.sp, fontWeight = FontWeight.Medium))
                    Text(row.target?.let { row.total.toString() + " / " + it } ?: row.total.toString(), maxLines = 1, style = TextStyle(color = ColorProvider(ink.secondary), fontSize = 13.sp))
                }
                row.share?.let { Spacer(GlanceModifier.height(4.dp)); Bar(it, row.met, ink, size.width - 116.dp) }
            }
            Spacer(GlanceModifier.width(12.dp))
            Add(row, ink, GlanceModifier.width(72.dp).height(48.dp))
        }
    }

    @Composable
    private fun Bar(share: Float, met: Boolean, ink: WidgetPalette, width: Dp) {
        LinearProgressIndicator(progress = share, modifier = GlanceModifier.width(width).height(6.dp).cornerRadius(3.dp),
                                color = ColorProvider(if (met) ink.good else ink.accent), backgroundColor = ColorProvider(ink.inset))
    }

    @Composable
    private fun Add(row: RepCounterWidgets.Row, ink: WidgetPalette, modifier: GlanceModifier) {
        Box(modifier.background(ink.surface).cornerRadius(ink.cardRadius).semantics { contentDescription = row.spoken }
                .clickable(actionSendBroadcast(RepCounterTapReceiver.intent(LocalContext.current, row))), contentAlignment = Alignment.Center) {
            Text("+" + row.amount, style = TextStyle(color = ColorProvider(ink.accent), fontSize = 16.sp, fontWeight = FontWeight.Bold))
        }
    }
}

class RepCounterWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = RepCounterWidget()

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        RepCounterWidgets.forget(context, appWidgetIds)
    }
}

/** A tap on the counter's widget; Android starts the app for it when it is not running (see `QuickLogTapReceiver`). */
class RepCounterTapReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val path = intent.data?.takeIf { it.scheme == SCHEME }?.pathSegments ?: return
        val move = path.getOrNull(0) ?: return
        val token = path.getOrNull(1) ?: return
        val pending = goAsync()
        CoroutineScope(SupervisorJob() + Dispatchers.IO).launch {
            try { RepCounterWidgets.tap(context, move, token) }
            catch (e: Exception) { android.util.Log.w("RepCounterWidget", "tap failed: ${e.javaClass.simpleName}") }
            finally { pending.finish() }
        }
    }

    companion object {
        private const val SCHEME = "noop-count"
        internal fun intent(context: Context, row: RepCounterWidgets.Row): Intent = Intent(context, RepCounterTapReceiver::class.java)
            .setData(Uri.Builder().scheme(SCHEME).authority("row").appendPath(row.id).appendPath(row.token).build())
    }
}
