package com.noop.ui.forge

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.noop.R
import com.noop.core.CoreRead
import com.noop.core.CoreTraining
import com.noop.core.StudioText
import com.noop.core.SwiftCore
import com.noop.testcentre.DisplayScreenshot
import com.noop.ui.AppViewModel
import com.noop.ui.LiveSessionRunner
import com.noop.ui.NoopPrefs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.sqrt

/**
 * Shaking the phone offers the problem report with a picture of the page that was open (iOS `ShakeReportWatch`). The
 * picture is taken before anything covers that page and dropped unless the wearer says yes; nothing leaves the phone
 * from here. What counts as a shake and when it may ask is the core's rule (`ShakeReport`); this feeds it the sensor.
 */

/** The wearer's switch, one value for the settings row and the listener. */
internal object ShakeReportSwitch {
    private var read = false
    private var state by mutableStateOf(true)

    fun isOn(context: Context): Boolean {
        if (!read) {
            read = true
            state = NoopPrefs.shakeReport(context)
        }
        return state
    }

    fun set(context: Context, on: Boolean) {
        read = true
        state = on
        NoopPrefs.setShakeReport(context, on)
    }
}

/** From which force a moment is worth asking about, and how long the memory is; both the core's. */
private class ShakeRule(val force: Double, val windowMillis: Long)

/** The last second of the accelerometer. It listens only while the app is in front, and hands a second over only when
 *  a stroke was strong enough, so a phone lying still costs no call to the core. */
private class ShakeSensor(context: Context, private val rule: ShakeRule,
                          private val onStroke: (LongArray, DoubleArray) -> Unit) : SensorEventListener {
    private val manager = context.applicationContext.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private val times = ArrayDeque<Long>()
    private val forces = ArrayDeque<Double>()
    private var lastHanded = 0L

    fun start() {
        val sensor = manager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        manager.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    fun stop() {
        manager?.unregisterListener(this)
        times.clear()
        forces.clear()
    }

    override fun onSensorChanged(event: SensorEvent) {
        val x = event.values[0].toDouble()
        val y = event.values[1].toDouble()
        val z = event.values[2].toDouble()
        val force = sqrt(x * x + y * y + z * z) / SensorManager.GRAVITY_EARTH
        val now = SystemClock.elapsedRealtime()
        times.addLast(now)
        forces.addLast(force)
        while (times.isNotEmpty() && now - times.first() > rule.windowMillis) {
            times.removeFirst()
            forces.removeFirst()
        }
        if (force < rule.force || now - lastHanded < 200) return
        lastHanded = now
        onStroke(times.toLongArray(), forces.toDoubleArray())
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) = Unit
}

/** Listens over the whole app, asks, and opens the form. Stands once, beside the shell. */
@Composable
internal fun ShakeReportHost(viewModel: AppViewModel) {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val scope = rememberCoroutineScope()
    val on = ShakeReportSwitch.isOn(context)
    var asking by remember { mutableStateOf(false) }
    var open by rememberSaveable { mutableStateOf(false) }
    var picture by remember { mutableStateOf<ByteArray?>(null) }
    var draft by rememberSaveable { mutableStateOf("") }
    // Plain fields, read in the sensor's callback and drawn nowhere.
    val memory = remember { ShakeMemory() }
    val rule by produceState<ShakeRule?>(null) {
        value = withContext(Dispatchers.IO) {
            runCatching {
                val root = JSONObject(SwiftCore.call("project.shakeRule", "{}") ?: "")
                ShakeRule(root.getDouble("force"), root.getLong("window"))
            }.getOrNull()
        }
    }

    DisposableEffect(owner, on, rule) {
        val known = rule
        if (!on || known == null) return@DisposableEffect onDispose { }
        val sensor = ShakeSensor(context, known) { millis, force ->
            if (memory.deciding || asking || open) return@ShakeSensor
            memory.deciding = true
            scope.launch {
                try {
                    val workout = viewModel.activeWorkout.value != null || LiveSessionRunner.active.value != null
                    if (offers(context, millis, force, workout, memory.lastOffer)) {
                        memory.lastOffer = SystemClock.elapsedRealtime()
                        picture = DisplayScreenshot.capturePage(context)
                        asking = true
                    }
                } finally {
                    memory.deciding = false
                }
            }
        }
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) sensor.start()
            if (event == Lifecycle.Event.ON_PAUSE) sensor.stop()
        }
        // An observer added while the app is in front is told so at once.
        owner.lifecycle.addObserver(observer)
        onDispose {
            owner.lifecycle.removeObserver(observer)
            sensor.stop()
        }
    }

    if (asking) {
        AlertDialog(
            onDismissRequest = { asking = false; picture = null },
            title = { Text(StudioText.t("Report a problem?")) },
            text = {
                Text(StudioText.t("A picture of this page, the version and your log can go with it. You see each part first and can leave it out."))
            },
            confirmButton = {
                TextButton(onClick = { asking = false; open = true }) {
                    Text(stringResource(R.string.project_report_open))
                }
            },
            dismissButton = {
                TextButton(onClick = { asking = false; picture = null }) {
                    Text(stringResource(R.string.forge_ecg_not_now))
                }
            },
        )
    }

    if (open) {
        // A window of its own: the shake can come from a page that already lies over the tabs.
        val close = { open = false; picture = null }
        Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
            Surface(Modifier.fillMaxSize(), color = Forge.colors.canvas) {
                ProblemReportPage(viewModel, draft, onDraft = { draft = it }, picture = picture, onBack = close)
            }
        }
    }
}

private class ShakeMemory {
    var deciding = false
    var lastOffer: Long? = null
}

private suspend fun offers(context: Context, millis: LongArray, force: DoubleArray, workout: Boolean,
                           lastOffer: Long?): Boolean = withContext(Dispatchers.IO) {
    val start = millis.firstOrNull() ?: return@withContext false
    val args = JSONObject()
        .put("millis", JSONArray(millis.map { it - start }))
        .put("force", JSONArray(force.toList()))
        .put("workout", workout)
    if (lastOffer != null) args.put("since", (SystemClock.elapsedRealtime() - lastOffer) / 1000.0)
    val offer = runCatching { JSONObject(SwiftCore.call("project.shake", args.toString()) ?: "").optBoolean("offer") }
        .getOrDefault(false)
    // A strength session is a draft in the core's store. Asked last, since it is a read of the database.
    offer && runCatching { CoreRead.open(context); CoreTraining.draft() == null }.getOrDefault(true)
}

/** The report form as a page, for the shake and for the row in Help (iOS `ReportProblemView`). */
@Composable
internal fun ProblemReportPage(viewModel: AppViewModel, draft: String, onDraft: (String) -> Unit, picture: ByteArray?,
                               onBack: () -> Unit) {
    BackHandler(onBack = onBack)
    SettingsColumn {
        PageTitle(stringResource(R.string.project_report_open), onBack)
        Text(StudioText.t("It goes to the developer, not to the other people using Forge"),
             style = Forge.type.body, color = Forge.colors.textSecondary)
        ReportForm(viewModel, draft, onDraft, onDone = onBack, startPicture = picture)
    }
}
