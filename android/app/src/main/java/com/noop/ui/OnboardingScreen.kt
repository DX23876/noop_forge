package com.noop.ui

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.widget.Toast
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.VolumeDown
import androidx.compose.material.icons.automirrored.filled.VolumeOff
import androidx.compose.material.icons.automirrored.filled.VolumeUp
import androidx.compose.material.icons.filled.AutoGraph
import androidx.compose.material.icons.filled.Bluetooth
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material.icons.filled.FileUpload
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.MonitorHeart
import androidx.compose.material.icons.filled.Notifications
import androidx.compose.material.icons.filled.Palette
import androidx.compose.material.icons.filled.Restore
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.rounded.Accessibility
import androidx.compose.material.icons.rounded.Air
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.BatteryChargingFull
import androidx.compose.material.icons.rounded.Bedtime
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Contrast
import androidx.compose.material.icons.rounded.DarkMode
import androidx.compose.material.icons.rounded.DirectionsRun
import androidx.compose.material.icons.rounded.DirectionsWalk
import androidx.compose.material.icons.rounded.EventAvailable
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Hotel
import androidx.compose.material.icons.rounded.HourglassBottom
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MonitorWeight
import androidx.compose.material.icons.rounded.PhoneAndroid
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Spa
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Sync
import androidx.compose.material.icons.rounded.Watch
import androidx.compose.material.icons.rounded.Waves
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material.icons.rounded.Whatshot
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.blur
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.PermissionController
import com.noop.R
import com.noop.ble.WhoopModel
import com.noop.core.CoreSetup
import com.noop.data.ImportSummary
import com.noop.ingest.AppleHealthImporter
import com.noop.ingest.HealthConnectImporter
import com.noop.ingest.WhoopCsvImporter
import com.noop.ui.forge.hostingActivity
import kotlin.math.roundToInt
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext

// MARK: - OnboardingScreen
//
// Android's first-run flow mirrors the macOS OnboardingWizard shape: a paged,
// full-screen sequence that sets expectations, scans/connects to the strap, captures
// the profile values that power zones/calories, imports history, and then hands off to
// the app shell. It uses the same AppViewModel/Repository/BLE client as the app itself.

/** The page an interrupted setup was on and the device it was for; gone once the setup is over. */
private const val SETUP_PAGE = "onboarding.resumeStep"
private const val SETUP_DEVICE = "onboarding.resumeDevice"

/**
 * The first setup. Which pages come, in which order and where an interrupted one goes on is the core's `SetupFlow`; the iPhone
 * walks the same one. [again] is the setup opened from Help: the device, imports and permissions stay as they are.
 */
@Composable
fun OnboardingScreen(viewModel: AppViewModel, again: Boolean = false, onFinished: () -> Unit) {
    val context = LocalContext.current
    // Page and device are kept beyond the process too: a setup that was closed half way goes on where it was.
    val setup = remember { NoopPrefs.of(context) }
    var deviceName by rememberSaveable {
        mutableStateOf(setup.getString(SETUP_DEVICE, null)?.takeIf { name -> OnboardingDevice.entries.any { it.name == name } } ?: OnboardingDevice.Strap.name)
    }
    val device = OnboardingDevice.valueOf(deviceName)
    // What was answered so far. Every tap is kept at once in the store the app itself reads.
    var answers by remember { mutableStateOf<CoreSetup.Answers?>(null) }
    LaunchedEffect(Unit) { answers = CoreSetup.answers(context) }
    val trains = answers?.trains != false
    val flow by produceState<CoreSetup.Flow?>(null, device, trains, again) {
        value = CoreSetup.flow(context, device.id, again, setup.getString(SETUP_PAGE, null))
    }
    // Saved, so a config change (rotation, dark-mode, font-scale, locale, multi-window) that recreates the Activity does not
    // throw the user back to page 1. By the page's name under a key of its own, never by its number: a setup left half way
    // under a version with other pages starts again at the welcome instead of landing on a page nobody meant.
    @Suppress("DEPRECATION")
    var pageName by rememberSaveable(key = "forge.setup.page") { mutableStateOf<String?>(null) }
    LaunchedEffect(flow) {
        val read = flow ?: return@LaunchedEffect
        if (pageName == null) pageName = com.noop.ui.forge.ForgeDemoStart.setupPage?.let { wanted ->
            (read.pages.firstOrNull { it.id == wanted } ?: wanted.toIntOrNull()?.let { read.pages.getOrNull(it - 1) })?.id
        } ?: read.resume
    }
    val pages = flow?.pages.orEmpty()
    val pageIndex = pages.indexOfFirst { it.id == pageName }.coerceAtLeast(0)
    val page = pages.getOrNull(pageIndex)
    val scope = rememberCoroutineScope()
    val live by viewModel.live.collectAsState()
    // Read again with the page: the profile page decides whose pictures stand on the ones after it.
    val words by produceState<CoreSetup.Words?>(null, pageName) { value = CoreSetup.words(context) ?: value }
    // Who helps through the pages, and whether the question was answered at all.
    val figure by produceState<org.json.JSONObject?>(null, com.noop.ui.forge.TodayFigure.choices) { value = com.noop.core.CoreFigure.choice(context).json ?: value }
    var figureTapped by rememberSaveable { mutableStateOf(false) }
    // An answer from before counts as well: the setup may have been left, or is done again.
    val figureAnswered = figureTapped || figure?.optBoolean("answered") == true
    val chosenFigure = figure?.optString("chosen")?.takeIf { it.isNotEmpty() && figure?.isNull("chosen") == false }
    val guide = words?.people?.firstOrNull { it.id == chosenFigure }
    // A look is in the store only once somebody chose one.
    var lookChosen by remember { mutableStateOf(setup.contains(com.noop.ui.forge.ForgeColorProfile.KEY)) }
    var takesGoal by rememberSaveable { mutableStateOf(true) }
    val end by produceState<CoreSetup.End?>(null, pageName == "done", live.bonded, device) {
        if (pageName == "done") value = CoreSetup.end(context, device.id, live.bonded, again)
    }

    val answering = remember { kotlinx.coroutines.sync.Mutex() }
    /** Keeps one answer, one after another, so a quick second tap starts from what the first one left. */
    fun answer(set: (CoreSetup.Answers?) -> org.json.JSONObject) {
        scope.launch {
            answering.withLock {
                val held = setup.getString(com.noop.ui.forge.AVAILABLE_EQUIPMENT_KEY, "").orEmpty().lineSequence().filter { it.isNotBlank() }.toList()
                val kept = CoreSetup.answer(context, set(answers), held) ?: return@withLock
                kept.equipment?.let { setup.edit().putString(com.noop.ui.forge.AVAILABLE_EQUIPMENT_KEY, it.sorted().joinToString("\n")).apply() }
                answers = kept
            }
        }
    }

    // The bonded celebration only makes sense once a strap is actually bonded. Auto-advance to it
    // the moment that happens on the search (mirrors iOS's scan → celebration), and skip
    // it in both directions when nothing is bonded so it never shows a false "You're connected".
    fun go(by: Int) {
        var i = pageIndex + by
        if (pages.getOrNull(i)?.id == "bonded" && !live.bonded) i += by
        pages.getOrNull(i)?.let { pageName = it.id }
    }
    LaunchedEffect(live.bonded) {
        if (live.bonded && page?.id == "scan") pageName = "bonded"
    }
    fun forget() { setup.edit().remove(SETUP_PAGE).remove(SETUP_DEVICE).apply() }
    fun close() {
        forget()
        OnboardingAmbience.finish()
        onFinished()
    }
    androidx.activity.compose.BackHandler(enabled = pageIndex > 0 || again) { if (pageIndex > 0) go(-1) else close() }

    LaunchedEffect(pageName, deviceName) {
        // A demo start on one page is not somebody's setup.
        if (com.noop.ui.forge.ForgeDemoStart.setupPage == null) pageName?.let { setup.edit().putString(SETUP_PAGE, it).putString(SETUP_DEVICE, deviceName).apply() }
    }

    // The sound walks through the day with the steps, if the wearer wants it.
    LaunchedEffect(Unit) { OnboardingAmbience.resumeIfWanted(context) }
    // The sound belongs to the onboarding on screen: quiet in the background, gone once the screen is.
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(lifecycleOwner) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            when (event) {
                androidx.lifecycle.Lifecycle.Event.ON_STOP -> OnboardingAmbience.pause()
                androidx.lifecycle.Lifecycle.Event.ON_START -> OnboardingAmbience.resumeIfWanted(context)
                else -> {}
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            OnboardingAmbience.finish()
        }
    }
    val progress = page?.progress ?: 0f
    LaunchedEffect(progress) { OnboardingAmbience.follow(progress) }

    var finishing by remember { mutableStateOf(false) }

    /** What the answers set up as the setup ends: Today's tiles by the goals, and the weekly goal if it was taken along. */
    suspend fun takeOver() {
        val picked = answers?.picked.orEmpty()
        if (!again || picked.isNotEmpty()) {
            val layout = withContext(Dispatchers.IO) { com.noop.ui.forge.TodayWidgets.tokens(context) }
            // An order somebody arranged is theirs and stays (setup can be run again years later).
            val laid = com.noop.core.CoreTodayStart.read(context, picked, emptyList(), layout).json?.takeIf { it.optBoolean("arrange") }
            // Nothing to place (the core unavailable) leaves Today as it is rather than empty.
            val widgets = laid?.let { com.noop.ui.forge.TodayWidgets.fromOnboarding(com.noop.core.CoreOnboarding.tiles(it)) }.orEmpty()
            if (widgets.isNotEmpty()) com.noop.ui.forge.TodayWidgets.save(context, widgets)
        }
        val metric = end?.goalMetric
        val target = end?.goalTarget
        if (takesGoal && metric != null && target != null) {
            withContext(Dispatchers.IO) { com.noop.core.CoreGoals.addPeriodGoal(metric, "week", target.toDouble(), null) }
        }
    }

    fun complete() {
        // The core is asked below, so a second tap can come before the screen closes.
        if (finishing) return
        finishing = true
        OnboardingAmbience.finish()
        if (again) {
            scope.launch {
                takeOver()
                forget()
                onFinished()
            }
            return
        }
        // The watch chosen in setup is the device from now on, not only after the first Health Connect import
        // (as on iOS). The view model outlives this screen, so the switch finishes after it closes.
        if (device == OnboardingDevice.Watch) viewModel.chooseWatchFromSetup()
        // Onboarding deferred the foreground promotion; do it now if a strap is live.
        viewModel.promoteBackgroundConnectionIfActive()
        scope.launch {
            takeOver()
            CoreSetup.answer(context, org.json.JSONObject().put("device", device.id), emptyList())
            // Off the main thread, but before the app opens: Today asks for the tour as it appears.
            val daylight = withContext(Dispatchers.IO) {
                // The tour on Today starts as the onboarding ends (round 7), as on iOS.
                com.noop.core.CoreHelpTour.start()
                // The first week starts now; an import of older nights later does not end it (`FirstWeekLine`).
                com.noop.core.CoreHelp.markFirstWeekStart()
                // What the setup leaves for later stays as a short list, and nobody who starts today needs to hear what moved.
                com.noop.core.CoreFinishSetup.start()
                com.noop.core.CoreFinishSetup.begin(usedBefore = false)
                // Someone who chose no look gets Daylight, as on iOS.
                if (setup.contains(com.noop.ui.forge.ForgeColorProfile.KEY)) {
                    com.noop.core.CoreFinishSetup.done("appearance")
                    null
                } else com.noop.core.CoreLooks.list().firstOrNull { it.id == "daylight" }
            }
            daylight?.let { com.noop.core.CoreLooks.apply(context, it) }
            forget()
            onFinished()
        }
    }

    // Each permission is requested as the user LEAVES the step that explains it — never on top of
    // the explaining screen, and never at launch: Bluetooth on the "before you connect" step,
    // notifications on the dedicated notifications step. We advance once the prompt is dismissed,
    // whatever the result. blePermissions() is the same shared source of truth Live/Settings use.
    val blePerms = remember { blePermissions() }
    val bleAdvanceLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestMultiplePermissions(),
    ) { go(1) }
    val notifAdvanceLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.RequestPermission(),
    ) { go(1) }

    fun advance() {
        when (page?.id) {
            "bluetooth" -> {
                val granted = blePerms.all {
                    ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
                }
                if (!granted) { bleAdvanceLauncher.launch(blePerms); return }
            }
            "notifications" -> {
                val needsNotif = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) !=
                    PackageManager.PERMISSION_GRANTED
                if (needsNotif) { notifAdvanceLauncher.launch(Manifest.permission.POST_NOTIFICATIONS); return }
            }
        }
        go(1)
    }

    // A question that was not answered yet is passed over, and its button says so.
    val unanswered = when (page?.id) {
        "figure" -> !figureAnswered && chosenFigure == null
        "goal" -> answers?.picked.isNullOrEmpty()
        "experience" -> answers?.trains == null
        "trainingDays" -> answers?.days == null
        "equipment" -> answers?.place == null
        "design" -> !lookChosen
        else -> false
    }

    Surface(
        modifier = Modifier.fillMaxSize(),
        color = Palette.surfaceBase,
    ) {
        // Design Reset: the flow sits on a flat opaque surfaceBase substrate — no scenic starfield
        // hero behind the steps (mirrors the iOS onboarding's clean surfaceBase background). Each
        // step's read-outs live on flat opaque NoopCards over this canvas, not floating on a scene.
        Box(modifier = Modifier.fillMaxSize()) {
        // The day the steps walk through (onboarding round 7, iOS `OnboardingDayPicture`): first light on the first
        // page, the summit at the end, under a veil that keeps the content legible.
        OnboardingDayPicture(progress = progress, hero = page == null || page.id == "welcome")
        // The core is asked once before the first page stands: a moment on the picture alone.
        if (page != null) Column(
            modifier = Modifier
                .fillMaxSize()
                // Edge-to-edge (setDecorFitsSystemWindows=false) draws under the system bars,
                // so inset for them here — the onboarding has no Scaffold to do it for us.
                .statusBarsPadding()
                .navigationBarsPadding()
                .padding(horizontal = Metrics.screenPadding)
                .padding(top = 16.dp, bottom = 16.dp),
        ) {
            OnboardingTopBar(
                showsSound = page.id != "welcome",
                progress = progress,
                skip = words?.labels?.get("skipSetup").takeIf { page.skipsAll },
                onSkip = { pageName = "done" },
                close = words?.labels?.get("close").takeIf { again },
                onClose = { close() },
            )

            Column(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .fadesTowardFooter()
                    // Each step opens at its top, wherever the one before it was scrolled to.
                    .verticalScroll(androidx.compose.runtime.key(page.id) { rememberScrollState() })
                    .padding(top = 24.dp, bottom = 18.dp + FOOTER_FADE),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                // The figure says each page's line from its own page on.
                androidx.compose.runtime.CompositionLocalProvider(
                    com.noop.ui.forge.LocalSetupGuide provides
                        remember(guide?.id, page) { guide?.takeIf { page.id != "figure" && page.id != "welcome" }?.let { com.noop.ui.forge.SetupGuide(it, page.gesture) } }) {
                    val w = words
                    when (page.id) {
                        "welcome" -> WelcomeStep()
                        "device" -> DeviceStep(device) { deviceName = it.name }
                        "watch" -> ImportStep(viewModel, watchMode = true)
                        "ring" -> RingSetupStep(viewModel)
                        "bluetooth" -> BluetoothStep()
                        "scan" -> ConnectStep(viewModel)
                        "bonded" -> BondedStep(viewModel)
                        "profile" -> ProfileStep()
                        "importData" -> ImportStep(viewModel)
                        "notifications" -> NotificationsStep(device)
                        "figure" -> if (w != null) com.noop.ui.forge.SetupFigurePage(page, w, figure, chosenFigure, figureAnswered) { figureTapped = true }
                        "goal" -> if (w != null) com.noop.ui.forge.SetupGoalPage(page, w, answers?.picked.orEmpty(), proposal = { TodayProposal(it) }) { id ->
                            answer { now ->
                                val picked = now?.picked.orEmpty()
                                val next = when {
                                    id in picked -> picked - id
                                    picked.size < com.noop.ui.forge.SETUP_GOALS -> picked + id
                                    else -> picked
                                }
                                org.json.JSONObject().put("picked", org.json.JSONArray(next))
                            }
                        }
                        "experience" -> if (w != null) com.noop.ui.forge.SetupExperiencePage(page, w, answers) { id ->
                            answer { org.json.JSONObject().put("experience", id) }
                        }
                        "trainingDays" -> if (w != null) com.noop.ui.forge.SetupDaysPage(page, w, answers) { days ->
                            answer { org.json.JSONObject().put("days", days) }
                        }
                        "equipment" -> if (w != null) com.noop.ui.forge.SetupPlacePage(page, w, answers,
                            onPlace = { id -> answer { org.json.JSONObject().put("place", id) } },
                            onKit = { id ->
                                answer { now ->
                                    val has = now?.homeItems.orEmpty()
                                    org.json.JSONObject().put("kit", org.json.JSONArray(if (id in has) has - id else has + id))
                                }
                            })
                        "design" -> com.noop.ui.forge.SetupDesignPage(page, lookChosen) { lookChosen = true }
                        "values" -> if (w != null) SetupValuesStep(page, w)
                        "done" -> com.noop.ui.forge.SetupDonePage(page, end, guide, takesGoal, { takesGoal = it }) { ForgeWelcomeMark(104.dp) }
                    }
                }
            }

            OnboardingFooter(
                canGoBack = pageIndex > 0,
                // With nothing chosen the page is skipped, and its button says so, as on iOS. Searching for a strap,
                // the button itself is the way past it.
                cta = when {
                    page.id == "welcome" -> uiString(R.string.onboarding_cta_get_started)
                    page.id == "profile" -> uiString(R.string.onboarding_cta_save_continue)
                    page.id == "scan" && !live.bonded -> com.noop.core.StudioText.t("Set up later")
                    page.id == "done" -> com.noop.core.StudioText.t(if (again) "Done" else "Open Forge")
                    unanswered -> uiString(R.string.onboarding_cta_skip)
                    else -> uiString(R.string.onboarding_cta_continue)
                },
                // Nothing here has to be connected today, and a page whose button does something can be passed without it.
                second = when {
                    page.skip == "later" && page.id != "scan" -> com.noop.core.StudioText.t("Set up later")
                    page.id == "profile" || page.id == "notifications" -> uiString(R.string.onboarding_cta_skip)
                    else -> null
                },
                onSecond = { if (page.skip == "later") pageName = flow?.later else go(1) },
                quiet = unanswered || (page.id == "scan" && !live.bonded),
                onBack = { go(-1) },
                onNext = { if (page.id == "done") complete() else advance() },
            )
        }
        }
    }
}

/** What the wearer sets up with. A watch replaces the strap: its readings come from Health Connect. [id] is the core's name. */
private enum class OnboardingDevice(val id: String) { Strap("strap"), Watch("appleWatch"), Oura("oura") }

// MARK: - Shell

@Composable
private fun OnboardingTopBar(showsSound: Boolean, progress: Float, skip: String?, onSkip: () -> Unit, close: String?, onClose: () -> Unit) {
    val animated by animateFloatAsState(
        targetValue = progress.coerceIn(0f, 1f),
        animationSpec = tween(Motion.durationStandard),
        label = uiString(R.string.l10n_onboarding_screen_onboardingprogress_6e1e5c29),
    )

    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // The brand in its own ember, as the mark the flow opens with (iOS shows no word here).
            if (close != null) TopBarWord(close, onClose)
            else Overline(com.noop.ui.forge.BRAND, color = com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard())
            Spacer(Modifier.weight(1f))
            // The calm sound, always one tap away (onboarding round 7, iOS's speaker button).
            val context = LocalContext.current
            val labels by produceState(emptyMap<String, String>()) {
                value = withContext(Dispatchers.IO) { com.noop.core.CoreOnboarding.packages().labels }
            }
            // A full 48 dp target that says whether the sound is on (a switch with its state, not a flipping label).
            // The first page says it in words, so the symbol starts on the second (iOS).
            if (showsSound) Box(
                Modifier.size(48.dp).clip(CircleShape)
                    .toggleable(value = OnboardingAmbience.enabled, role = androidx.compose.ui.semantics.Role.Switch,
                                onValueChange = { OnboardingAmbience.toggle(context) })
                    .semantics { contentDescription = labels["sound"].orEmpty() },
                contentAlignment = Alignment.Center,
            ) {
                Icon(if (OnboardingAmbience.enabled) Icons.AutoMirrored.Filled.VolumeUp else Icons.AutoMirrored.Filled.VolumeOff,
                     contentDescription = null,
                     tint = if (OnboardingAmbience.enabled) com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard()
                            else Palette.textTertiary,
                     modifier = Modifier.size(20.dp))
            }
            // Leads to the last page, which says what comes next.
            if (skip != null) TopBarWord(skip, onSkip)
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(3.dp)
                .clip(RoundedCornerShape(50))
                .background(Palette.hairline),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(animated)
                    .height(3.dp)
                    .clip(RoundedCornerShape(50))
                    // The Forge ember of the mark the flow opens with (owner 2026-11-28), as on iOS.
                    .background(com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard()),
            )
        }
    }
}

/** A word at the top as a full 48 dp target. */
@Composable
private fun TopBarWord(text: String, onClick: () -> Unit) {
    Box(Modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(Metrics.cardRadius)).clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick)
            .padding(horizontal = 4.dp), contentAlignment = Alignment.Center) {
        Text(text, style = NoopType.subhead, color = Palette.textSecondary)
    }
}

@Composable
private fun OnboardingFooter(
    canGoBack: Boolean,
    cta: String,
    second: String?,
    onSecond: () -> Unit,
    quiet: Boolean,
    onBack: () -> Unit,
    onNext: () -> Unit,
) {
    if (second != null) androidx.compose.material3.TextButton(onClick = onSecond, modifier = Modifier.fillMaxWidth()) {
        Text(second, style = NoopType.subhead, color = Palette.textSecondary)
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = Metrics.gap),
        horizontalArrangement = Arrangement.spacedBy(Metrics.gap),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        OutlinedButton(
            onClick = onBack,
            enabled = canGoBack,
            colors = ButtonDefaults.outlinedButtonColors(
                contentColor = Palette.textPrimary,
                disabledContentColor = Palette.textTertiary,
            ),
            modifier = Modifier.weight(0.9f),
        ) {
            Text(uiString(R.string.l10n_onboarding_screen_back_b52b36b7), style = NoopType.subhead)
        }
        Button(
            onClick = onNext,
            // The Forge ember with its own text colour, so the label holds 3:1 in both looks (iOS `PrimaryButtonStyle`).
            colors = ButtonDefaults.buttonColors(
                // Quiet while it only leads past a page (iOS `PrimaryButton(quiet:)`).
                containerColor = if (quiet) Palette.surfaceRaised else com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard(),
                contentColor = if (quiet) Palette.textPrimary else com.noop.ui.forge.ForgeTokens.StrandPalette.forgeOnEmber.onboard(),
            ),
            modifier = Modifier.weight(1.4f),
        ) {
            Text(cta, style = NoopType.headline)
        }
    }
}

@Composable
internal fun StepShell(
    title: String? = null,
    subtitle: String? = null,
    content: @Composable () -> Unit,
) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        if (title != null || subtitle != null) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                title?.let {
                    // Big SF-Rounded hero headline — the onboarding's first-impression voice.
                    Text(
                        it,
                        style = NoopType.display(30f),
                        color = Palette.textPrimary,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.semantics { heading() },
                    )
                }
                subtitle?.let {
                    val guide = com.noop.ui.forge.LocalSetupGuide.current
                    if (guide != null) com.noop.ui.forge.SetupGuideLine(guide, it)
                    else Text(
                        it,
                        style = NoopType.body,
                        color = Palette.textSecondary,
                        textAlign = TextAlign.Center,
                    )
                }
            }
        }
        content()
    }
}

// MARK: - Steps

@Composable
private fun WelcomeStep() {
    StepShell {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 430.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            // The NOOP Forge mark (owner 2026-11-28), as on iOS: the app icon itself, in its light or dark form.
            ForgeWelcomeMark(120.dp)
            Spacer(Modifier.height(18.dp))
            Text(
                // The Forge line, said once and big (iOS `WelcomeStep`, owner 2026-11-28).
                uiString(R.string.l10n_onboarding_screen_all_your_data_none_of_the_6fc6f26d),
                style = NoopType.title1,
                color = Palette.textPrimary,
                textAlign = TextAlign.Center,
                // Two even lines: across the full width only the last words went onto the second.
                modifier = Modifier.widthIn(max = 250.dp),
            )
            Spacer(Modifier.height(12.dp))
            Text(
                uiString(R.string.l10n_onboarding_screen_a_private_window_into_your_recovery_b8dd2ff2),
                style = NoopType.body,
                color = Palette.textTertiary,
                textAlign = TextAlign.Center,
            )
            // The calm sound plays from the start; this says so and turns it off with one tap.
            val context = LocalContext.current
            val labels by produceState(emptyMap<String, String>()) {
                value = withContext(Dispatchers.IO) { com.noop.core.CoreOnboarding.packages().labels }
            }
            Spacer(Modifier.height(20.dp))
            Row(
                Modifier.clip(CircleShape).background(Palette.surfaceRaised)
                    .clickable(role = androidx.compose.ui.semantics.Role.Switch) { OnboardingAmbience.toggle(context) }
                    .heightIn(min = 48.dp).padding(horizontal = 16.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                val on = OnboardingAmbience.enabled
                // The ember, as the speaker in the top bar and iOS's invite.
                val ember = com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard()
                Icon(if (on) Icons.AutoMirrored.Filled.VolumeUp else Icons.AutoMirrored.Filled.VolumeDown, contentDescription = null,
                     tint = if (on) ember else Palette.textSecondary, modifier = Modifier.size(18.dp))
                Text((if (on) labels["soundIsOn"] else labels["withSound"]).orEmpty(), style = NoopType.subhead,
                     color = if (on) ember.legibleText() else Palette.textSecondary)
            }
            // A new phone with a backup from the old one starts from that backup instead of from nothing (iOS
            // `WelcomeRestore`, package E).
            Spacer(Modifier.height(28.dp))
            WelcomeRestore()
        }
    }
}

/**
 * "Restore from a backup" on the first page (package E): the backup file from the old phone is restored, setup is
 * marked done because the backup brings the history and the settings, and NOOP starts again. A new install has
 * nothing to protect, so no safety copy is written first.
 */
@Composable
private fun WelcomeRestore() {
    val context = LocalContext.current
    val scope = androidx.compose.runtime.rememberCoroutineScope()
    var busy by remember { mutableStateOf(false) }
    var problem by remember { mutableStateOf<String?>(null) }
    var oversize by remember { mutableStateOf<android.net.Uri?>(null) }

    fun run(uri: android.net.Uri, allowOversize: Boolean) {
        busy = true
        scope.launch {
            val r = withContext(Dispatchers.IO) {
                com.noop.data.DataBackup.importFrom(context, uri, allowOversize = allowOversize, withSafetyCopy = false)
            }
            busy = false
            when (r) {
                is com.noop.data.DataBackup.ImportResult.NeedsRestart -> {
                    // Whoever brings a backup knew the app before, so they are told once what moved; no setup list for them.
                    withContext(Dispatchers.IO) { com.noop.core.CoreFinishSetup.begin(usedBefore = true) }
                    context.getSharedPreferences(NoopPrefs.NAME, android.content.Context.MODE_PRIVATE).edit()
                        .putBoolean(NoopPrefs.KEY_ONBOARDED, true)
                        .putString(NoopPrefs.KEY_LAST_SEEN_CHANGELOG, AppChangelog.CURRENT_VERSION)
                        .commit()
                    android.widget.Toast.makeText(context, uiString(R.string.fsw2_bk_restored),
                                                  android.widget.Toast.LENGTH_LONG).show()
                    com.noop.ui.forge.ForgeUi.restart(context)
                }
                is com.noop.data.DataBackup.ImportResult.TooLarge -> oversize = uri
                is com.noop.data.DataBackup.ImportResult.Failed -> problem = r.message
            }
        }
    }
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) run(uri, allowOversize = false)
    }

    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            Modifier.clip(CircleShape)
                .clickable(enabled = !busy, role = androidx.compose.ui.semantics.Role.Button) { pick.launch(arrayOf("*/*")) }
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (busy) {
                androidx.compose.material3.CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp)
            } else {
                Icon(Icons.Filled.Restore, contentDescription = null, tint = Palette.textSecondary, modifier = Modifier.size(18.dp))
            }
            Text(uiString(R.string.e_onboarding_restore), style = NoopType.subhead, color = Palette.textSecondary)
        }
        Text(uiString(R.string.e_onboarding_restore_note), style = NoopType.footnote, color = Palette.textTertiary,
             textAlign = TextAlign.Center)
    }

    problem?.let { message ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { problem = null },
            text = { Text(message) },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = { problem = null }) { Text(androidx.compose.ui.res.stringResource(com.noop.R.string.forge_library_ok)) }
            },
        )
    }
    oversize?.let { uri ->
        androidx.compose.material3.AlertDialog(
            onDismissRequest = { oversize = null },
            text = { Text(uiString(R.string.forge_backup_too_large)) },
            confirmButton = {
                androidx.compose.material3.TextButton(onClick = { oversize = null; run(uri, allowOversize = true) }) {
                    Text(uiString(R.string.forge_backup_import_anyway))
                }
            },
            dismissButton = {
                androidx.compose.material3.TextButton(onClick = { oversize = null }) { Text(uiString(R.string.forge_cancel)) }
            },
        )
    }
}

/** The four values, then what the setup says about them: the names of the scores, what to expect and how accurate it is. */
@Composable
private fun SetupValuesStep(page: CoreSetup.Page, words: CoreSetup.Words) {
    var accuracyOpen by rememberSaveable { mutableStateOf(false) }
    var expectationsOpen by rememberSaveable { mutableStateOf(false) }
    StepShell(title = page.title, subtitle = page.line) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            com.noop.ui.forge.SetupValueCards(words)
            // Asked once, here, where the three numbers are introduced, and only where the language has words of its own for
            // them. Settings, Language keeps the choice.
            if (ScoreNames.translatedHere()) ScoreNamesChoice()
            androidx.compose.material3.TextButton(onClick = { expectationsOpen = true }, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                Text(uiString(R.string.l10n_onboarding_screen_what_to_expect_ed98f851), color = setupEmber().legibleText(),
                     fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
            }
            // The scores are introduced here, so what they rest on is one tap away (iOS: the same line, a sheet).
            androidx.compose.material3.TextButton(
                onClick = { accuracyOpen = true },
                modifier = Modifier.align(Alignment.CenterHorizontally),
            ) {
                Text(uiString(R.string.w2_accuracy_onboarding_link), color = setupEmber().legibleText(),
                     fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold)
            }
        }
    }
    if (expectationsOpen) {
        androidx.compose.ui.window.Dialog(
            onDismissRequest = { expectationsOpen = false },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Column(Modifier.fillMaxSize().background(Palette.surfaceBase).statusBarsPadding().navigationBarsPadding()
                       .verticalScroll(rememberScrollState()).padding(Metrics.screenPadding),
                   verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
                androidx.compose.material3.TextButton(onClick = { expectationsOpen = false }, modifier = Modifier.align(Alignment.End)) {
                    Text(com.noop.core.StudioText.t("Done"), color = setupEmber().legibleText())
                }
                ExpectationsStep()
            }
        }
    }
    if (accuracyOpen) {
        androidx.compose.ui.window.Dialog(
            onDismissRequest = { accuracyOpen = false },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Box(Modifier.fillMaxSize().background(com.noop.ui.forge.Forge.colors.canvas)) {
                com.noop.ui.forge.ForgeAccuracyPage(onBack = { accuracyOpen = false })
            }
        }
    }
}

/** "What should the scores be called?", asked once in a new setup. The texts change at once by recreating the activity. */
@Composable
private fun ScoreNamesChoice() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var own by remember { mutableStateOf(ScoreNames.inAppLanguage(context)) }
    val names = remember { ScoreNames.namesInAppLanguage(context) }
    NoopCard(padding = 16.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(com.noop.core.StudioText.t("What should the three scores be called?"), style = NoopType.headline, color = Palette.textPrimary)
            listOf(false to listOf("Recovery", "Strain", "Sleep"), true to names).forEach { (native, words) ->
                Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                        .selectable(selected = own == native, role = androidx.compose.ui.semantics.Role.RadioButton) {
                            if (own != native) {
                                own = native
                                scope.launch {
                                    withContext(kotlinx.coroutines.NonCancellable) { ScoreNames.set(context, native) }
                                    context.hostingActivity()?.recreate()
                                }
                            }
                        },
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Icon(if (own == native) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                         tint = if (own == native) setupEmber() else Palette.textTertiary, modifier = Modifier.size(22.dp))
                    Text(words.joinToString(", "), style = NoopType.body, color = Palette.textPrimary)
                }
            }
        }
    }
}

@Composable
private fun ExpectationsStep() {
    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_what_to_expect_ed98f851),
        subtitle = uiString(R.string.onboarding_expectations_subtitle),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(Metrics.gap)) {
            AppChangelog.expectations.forEachIndexed { index, e ->
                ExpectationCard(e, EXPECTATION_ROLES[index % EXPECTATION_ROLES.size])
            }
        }
    }
}

@Composable
private fun BluetoothStep() {
    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_a_quick_word_before_you_connect_5a29015a),
        subtitle = uiString(R.string.onboarding_bluetooth_subtitle),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            IconBadge(icon = Icons.Filled.Bluetooth, tint = setupEmber(), size = 86)
            InfoCard(
                icon = Icons.Filled.Lock,
                role = "green",
                title = uiString(R.string.l10n_onboarding_screen_nothing_leaves_your_phone_502d5d0c),
                message = uiString(R.string.onboarding_bluetooth_local_body),
            )
            Checkline(uiString(R.string.onboarding_bluetooth_permission))
            // One app at a time, and why the official one stays closed: it can lock the strap for good.
            Checkline(com.noop.core.StudioText.t("WHOOP 5.0/MG pairs with one app at a time. If nothing is found, make sure no other phone or app is connected to it, then Scan. Keep the strap away from the official WHOOP app: it can install firmware that locks the strap for Forge."))
            // What the strap itself needs, on the page before it is searched for.
            NoopCard(padding = 18.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                    Text(uiString(R.string.l10n_onboarding_screen_put_your_strap_on_031d4807), style = NoopType.headline, color = Palette.textPrimary)
                    Checkline(uiString(R.string.onboarding_wear_snug))
                    Checkline(uiString(R.string.onboarding_wear_charge))
                    Checkline(uiString(R.string.onboarding_wear_nearby))
                }
            }
        }
    }
}

/** How far a page fades out above the fixed footer (iOS `StepShell`). */
private val FOOTER_FADE = 32.dp

/** The page dissolves toward the footer: a hard edge cut cards in half and nothing said that it goes on. */
private fun Modifier.fadesTowardFooter(): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }.drawWithContent {
        drawContent()
        val fade = FOOTER_FADE.toPx()
        drawRect(Brush.verticalGradient(listOf(Color.Black, Color.Transparent), startY = size.height - fade, endY = size.height),
                 topLeft = Offset(0f, size.height - fade), size = Size(size.width, fade), blendMode = BlendMode.DstIn)
    }

@Composable
private fun ConnectStep(viewModel: AppViewModel) {
    val context = LocalContext.current
    val live by viewModel.live.collectAsState()
    val selectedModel by viewModel.selectedModel.collectAsState()

    val blePerms = remember { blePermissions() }
    // The Scan button goes through the same shared gate as Live/Settings (requests the permission
    // if missing, then connects). Onboarding connects without promoting the foreground service —
    // OnboardingScreen promotes it on completion. See AppViewModel.connect(promoteService).
    val requestConnect = rememberRequestScan { viewModel.connect(promoteService = false) }
    val radio = rememberStrapRadio()
    var autoConnectStarted by rememberSaveable { mutableStateOf(false) }

    val bleGranted = blePerms.all {
        ContextCompat.checkSelfPermission(context, it) == PackageManager.PERMISSION_GRANTED
    }

    LaunchedEffect(Unit) {
        if (!autoConnectStarted && !live.bonded && !live.connected && !live.scanning) {
            autoConnectStarted = true
            // Only auto-scan if permission is already in hand (granted on the Bluetooth step). We
            // never raise the OS prompt here — that would land on top of this step's own content.
            if (bleGranted) viewModel.connect(promoteService = false)
        }
    }

    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_find_your_strap_fe460461),
        subtitle = when {
            live.bonded -> com.noop.core.StudioText.t("Connected. Let's go.")
            radio.isProblem && radio != com.noop.ble.StrapRadio.NOT_ALLOWED -> null
            bleGranted -> uiString(R.string.onboarding_connect_searching_subtitle)
            else -> uiString(R.string.onboarding_connect_permission_subtitle)
        },
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp),
        ) {
            IconBadge(
                icon = if (live.bonded) Icons.Filled.CheckCircle else Icons.Filled.Bluetooth,
                tint = if (live.bonded) Palette.statusPositive else setupEmber(),
                size = 92,
            )

            val link = com.noop.ui.forge.rememberLinkWords(live)
            val (label, tone, pulsing) = when {
                live.connected && link != null -> Triple(link.title, link.tone, true)
                radio.isProblem -> Triple(com.noop.core.StudioText.t("Not connected"), StrandTone.Neutral, false)
                live.scanning -> Triple(uiString(R.string.onboarding_state_searching), StrandTone.Accent, true)
                else -> Triple(uiString(R.string.onboarding_state_ready_scan), StrandTone.Neutral, false)
            }
            StatePill(label, tone = tone, pulsing = pulsing, showsDot = true)

            // Bluetooth itself in the way: the system named it, so nothing here speaks of a search.
            if (!live.connected && radio.isProblem) StrapRadioNotice(radio)
            else live.statusNote?.let {
                Text(
                    it,
                    style = NoopType.footnote,
                    color = Palette.textSecondary,
                    textAlign = TextAlign.Center,
                )
            }

            // A first run is exactly when this install names no strap, so it is the likeliest place for
            // the scan to find several WHOOPs and ask which one is the wearer's. Above the connect card,
            // because nothing connects until it is answered.
            if (!live.bonded) StrapChoicePrompt(viewModel)
            if (!live.bonded) {
                NoopCard(padding = 16.dp) {
                    Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                        ) {
                            Text(uiString(R.string.l10n_onboarding_screen_strap_02b88eeb), style = NoopType.footnote, color = Palette.textSecondary)
                            SegmentedPillControl(
                                chosen = setupEmber() to setupOnEmber(),
                                items = WhoopModel.entries.toList(),
                                selection = selectedModel,
                                label = { it.displayName },
                                onSelect = {
                                    viewModel.setSelectedModel(it)
                                    if (!live.bonded) {
                                        viewModel.disconnect()
                                        requestConnect()
                                    }
                                },
                                modifier = Modifier.weight(1f),
                            )
                        }

                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                            Button(
                                onClick = { requestConnect() },
                                // With Bluetooth off or missing there is nothing to search; the card above helps.
                                enabled = radio != com.noop.ble.StrapRadio.OFF && radio != com.noop.ble.StrapRadio.UNSUPPORTED,
                                colors = solidButtonColors(),
                                modifier = Modifier.weight(1f),
                            ) {
                                Icon(Icons.Filled.Bluetooth, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text(uiString(R.string.onboarding_rescan), style = NoopType.body)
                            }
                            OutlinedButton(
                                onClick = { viewModel.disconnect() },
                                enabled = live.connected || live.scanning,
                                colors = ButtonDefaults.outlinedButtonColors(contentColor = Palette.statusCritical),
                                modifier = Modifier.weight(1f),
                            ) {
                                Text(uiString(R.string.l10n_onboarding_screen_stop_9e253470), style = NoopType.body)
                            }
                        }
                    }
                }
            }

            InfoCard(
                icon = Icons.Filled.Lock,
                role = "green",
                title = uiString(R.string.l10n_onboarding_screen_this_can_run_while_you_finish_cd7ef783),
                message = uiString(R.string.onboarding_connect_background_body),
            )

            // WHOOP is NOOP's primary band, so onboarding leads with it — but it isn't required.
            // Make that obvious so a non-WHOOP user doesn't feel stuck on this step (#415-adjacent):
            // they can continue now and pair a heart-rate strap or import data afterwards.
            if (!live.bonded) {
                Text(
                    uiString(R.string.l10n_onboarding_screen_no_whoop_you_can_still_continue_ec58d88d),
                    style = NoopType.footnote,
                    color = Palette.textTertiary,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

// A short celebration once the strap bonds — the Connect step auto-advances here on bond, and
// the nav skips it entirely when nothing is bonded (mirrors the macOS scan → bonded moment).
@Composable
private fun BondedStep(viewModel: AppViewModel) {
    val live by viewModel.live.collectAsState()
    StepShell {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 430.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center,
        ) {
            Box(contentAlignment = Alignment.Center) {
                RecoveryRing(score = 100.0, diameter = 200.dp, lineWidth = 14.dp, showsLabel = false)
                Icon(
                    Icons.Filled.Check,
                    contentDescription = null,
                    tint = Palette.statusPositive,
                    modifier = Modifier.size(54.dp),
                )
            }
            Spacer(Modifier.height(24.dp))
            Text(
                uiString(R.string.l10n_onboarding_screen_you_re_connected_7e06aee0),
                style = NoopType.title1,
                color = Palette.textPrimary,
                textAlign = TextAlign.Center,
            )
            Spacer(Modifier.height(10.dp))
            Text(
                live.batteryPct?.let { com.noop.core.StudioText.t("Your strap is connected · %lld%% battery.", it.toInt()) }
                    ?: com.noop.core.StudioText.t("Your strap is connected and ready."),
                style = NoopType.body,
                color = Palette.textSecondary,
                textAlign = TextAlign.Center,
            )
            // The first real moment (onboarding round 7): the wearer's own heart, live, before anything else.
            live.heartRate?.let { bpm ->
                val line by produceState("", bpm) { value = withContext(Dispatchers.IO) { com.noop.core.CoreOnboarding.heartLine(bpm) } }
                if (line.isNotEmpty()) {
                    Spacer(Modifier.height(12.dp))
                    Text(line, style = NoopType.headline, color = Palette.statusPositive, textAlign = TextAlign.Center)
                }
            }
            // Said at pairing, from the strap's own hello (iOS `BondedStep`): a locked strap keeps its history.
            // A core call, so off the main thread (`strap.historyAccess`).
            val access by produceState("open", live.strapLockState, live.historySyncExperimental, live.strapFirmware,
                live.connected, live.historyArrivedAt, live.historyAsked) {
                value = withContext(Dispatchers.IO) { viewModel.ble.historyAccess() }
            }
            if (access != "open") {
                Spacer(Modifier.height(20.dp))
                com.noop.ui.forge.StrapHistoryAccessNote(
                    access,
                    Modifier.fillMaxWidth()
                        .clip(RoundedCornerShape(Metrics.cardRadius))
                        .background(Palette.surfaceRaised)
                        .padding(Metrics.space16),
                )
            }
        }
    }
}

@Composable
private fun ProfileStep() {
    val context = LocalContext.current
    val profile = remember { ProfileStore.from(context.applicationContext) }
    // The stored profile is always SI. Body measurements and exercise distance can follow regional
    // conventions independently; an unset distance choice follows the body choice for compatibility.
    var unitSystem by remember { mutableStateOf(UnitPrefs.system(context)) }
    var distanceSystemRaw by remember {
        mutableStateOf(NoopPrefs.of(context).getString(NoopPrefs.KEY_DISTANCE_UNIT_SYSTEM, "") ?: "")
    }
    val distanceUnitSystem = UnitPrefs.resolveDistance(unitSystem, distanceSystemRaw)
    var rev by remember { mutableIntStateOf(0) }
    fun mutate(block: () -> Unit) {
        block()
        rev++
    }
    @Suppress("UNUSED_VARIABLE") val tick = rev

    // Wheel-picker option lists — replace the +/- stepper tap-spamming with a tap-to-scroll selector. The
    // stored profile stays SI; Weight/Height option labels re-format per the live unit system, and the
    // picker maps the chosen index back to SI on select. Age is 13..100 (matches setAge's clamp).
    val ageSteps = remember { (13..100).toList() }
    val weightSteps = remember { generateSequence(30.0) { it + 0.5 }.takeWhile { it <= 250.0001 }.toList() }
    val heightSteps = remember { (120..230).toList() }
    val ageOptions = remember { ageSteps.map { "$it" } }
    val weightOptions = remember(unitSystem) { weightSteps.map { UnitFormatter.massFromKilograms(it, unitSystem) } }
    val heightOptions = remember(unitSystem) { heightSteps.map { UnitFormatter.heightFromCentimeters(it.toDouble(), unitSystem) } }

    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_about_you_5c4698b6),
        subtitle = com.noop.core.StudioText.t(
            "Your age sets your heart rate zones. Height, weight and sex set your calories and your energy need."),
    ) {
        NoopCard(padding = 18.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
                // The name the app and the coach call the wearer by (owner 2026-12-13), as iOS's setup.
                var name by remember { mutableStateOf(profile.name) }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(androidx.compose.ui.res.stringResource(R.string.ob_your_name), color = Palette.textTertiary)
                    androidx.compose.material3.OutlinedTextField(
                        value = name, onValueChange = { name = it; profile.name = it }, singleLine = true,
                        colors = noopFieldColors(setupEmber()), modifier = Modifier.fillMaxWidth(),
                        placeholder = { Text(androidx.compose.ui.res.stringResource(R.string.forge_profile_name_hint), color = Palette.textTertiary) },
                    )
                }
                ThinDivider()
                ProfileFieldRow(label = uiString(R.string.l10n_onboarding_screen_age_ff9f1ff3)) {
                    WheelPickerField(
                        value = "${profile.age}",
                        unit = uiString(R.string.onboarding_years),
                        accessibility = uiString(R.string.onboarding_age_accessibility, profile.age),
                        options = ageOptions,
                        selectedIndex = ageSteps.indexOf(profile.age).coerceAtLeast(0),
                        dialogTitle = uiString(R.string.l10n_onboarding_screen_age_ff9f1ff3),
                        // #146: age derives from a stored date of birth; setAge re-anchors it (clamped 13..100).
                        onSelected = { mutate { profile.setAge(ageSteps[it]) } },
                    )
                }
                ThinDivider()
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(uiString(R.string.onboarding_sex), color = Palette.textTertiary)
                    SegmentedPillControl(
                        chosen = setupEmber() to setupOnEmber(),
                        items = ONBOARDING_SEX_OPTIONS,
                        selection = ONBOARDING_SEX_OPTIONS.firstOrNull { it.tag == profile.sex }
                            ?: ONBOARDING_SEX_OPTIONS[0],
                        label = { uiString(it.labelRes) },
                        onSelect = { mutate { profile.sex = it.tag } },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                ThinDivider()
                // Keep the two choices explicit: "Metric/Imperial" alone cannot describe common mixed
                // conventions such as Canadian pounds with kilometres.
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(uiString(R.string.units_body_measurements), color = Palette.textTertiary)
                    SegmentedPillControl(
                        chosen = setupEmber() to setupOnEmber(),
                        items = listOf(UnitSystem.METRIC, UnitSystem.IMPERIAL),
                        selection = unitSystem,
                        label = { if (it == UnitSystem.METRIC) uiString(R.string.onboarding_metric) else uiString(R.string.onboarding_imperial) },
                        onSelect = {
                            unitSystem = it
                            NoopPrefs.setUnitSystem(context, it)
                        },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                ThinDivider()
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Overline(uiString(R.string.units_exercise_distance_pace), color = Palette.textTertiary)
                    SegmentedPillControl(
                        chosen = setupEmber() to setupOnEmber(),
                        items = listOf(UnitSystem.METRIC, UnitSystem.IMPERIAL),
                        selection = distanceUnitSystem,
                        label = {
                            if (it == UnitSystem.METRIC) uiString(R.string.units_kilometres)
                            else uiString(R.string.units_miles)
                        },
                        onSelect = {
                            distanceSystemRaw = it.raw
                            NoopPrefs.setDistanceUnitSystem(context, it)
                        },
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                ThinDivider()
                ProfileFieldRow(label = uiString(R.string.l10n_onboarding_screen_weight_69c0b815)) {
                    WheelPickerField(
                        // Full re-labelled string (e.g. "74.5 kg" / "164.2 lb"); unit folded into value.
                        value = UnitFormatter.massFromKilograms(profile.weightKg, unitSystem),
                        accessibility = uiString(R.string.l10n_onboarding_screen_weight_69c0b815),
                        options = weightOptions,
                        selectedIndex = weightSteps.indices.minByOrNull { kotlin.math.abs(weightSteps[it] - profile.weightKg) } ?: 0,
                        dialogTitle = uiString(R.string.l10n_onboarding_screen_weight_69c0b815),
                        onSelected = { mutate { profile.weightKg = weightSteps[it] } },
                    )
                }
                ThinDivider()
                ProfileFieldRow(label = uiString(R.string.l10n_onboarding_screen_height_3f608b49)) {
                    WheelPickerField(
                        value = UnitFormatter.heightFromCentimeters(profile.heightCm, unitSystem),
                        accessibility = uiString(R.string.l10n_onboarding_screen_height_3f608b49),
                        options = heightOptions,
                        selectedIndex = heightSteps.indices.minByOrNull { kotlin.math.abs(heightSteps[it] - profile.heightCm) } ?: 0,
                        dialogTitle = uiString(R.string.l10n_onboarding_screen_height_3f608b49),
                        onSelected = { mutate { profile.heightCm = heightSteps[it].toDouble() } },
                    )
                }
            }
        }

        Row(
            modifier = Modifier.semantics { contentDescription = uiString(R.string.l10n_onboarding_screen_estimated_max_heart_rate_profile_hrmax_622da889, profile.hrMax) },
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Icon(Icons.Filled.FavoriteBorder, contentDescription = null, tint = setupEmber(), modifier = Modifier.size(17.dp))
            Text(
                uiString(R.string.l10n_onboarding_screen_estimated_max_heart_rate_profile_hrmax_06356290, profile.hrMax),
                style = NoopType.footnote,
                color = Palette.textTertiary,
            )
        }
    }
}

@Composable
private fun ImportStep(viewModel: AppViewModel, watchMode: Boolean = false) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // busy stays transient: a config change / process death cancels the import coroutine,
    // so a persisted busy=true would strand the buttons disabled with nothing running.
    var busy by remember { mutableStateOf(false) }
    var status by rememberSaveable { mutableStateOf<String?>(null) }
    var hcReadTypes by remember {
        val stored = HealthConnectImporter.selectedTypes(context)
        // A watch wearer's steps, workouts and calories come from the watch, so they start on with recovery.
        val watchDefaults = HealthConnectImporter.DEFAULT_TYPES + listOf(
            HealthConnectImporter.ImportCategory.STEPS, HealthConnectImporter.ImportCategory.TRAINING,
            HealthConnectImporter.ImportCategory.CALORIES,
        ).flatMap { it.types }
        // Only shown here; stored when the wearer asks for the import (`startHealthConnect`), so looking at
        // the step and going back to the strap leaves the stored scope alone.
        mutableStateOf(if (watchMode && stored == HealthConnectImporter.DEFAULT_TYPES) watchDefaults else stored)
    }
    val importingText = uiString(R.string.onboarding_importing)
    val importLabel = uiString(R.string.onboarding_import_label)
    val importFailed = uiString(R.string.onboarding_failed)
    val healthConnectDenied = uiString(R.string.onboarding_health_connect_denied)

    /**
     * Run an importer through the shared [ImportRunner], which puts it on the VIEW MODEL's scope.
     *
     * It used to run on this screen's `rememberCoroutineScope`, and leaving onboarding is the next thing
     * anybody does: a tester's log of 2026-11-22 has his Health Connect import dying at 195 000 records
     * with "The coroutine scope left the composition", on his very first import. `DataSourcesScreen` was
     * moved off that scope on 2026-11-15 and this twin was missed.
     */
    fun runImport(block: suspend () -> ImportSummary) {
        val started = ImportRunner.run(context, viewModel, onDone = { summary ->
            busy = false
            status = summary.message
            Toast.makeText(context, summary.message, Toast.LENGTH_LONG).show()
        }, block = block)
        if (started) {
            busy = true
            status = importingText
        } else {
            // Another import is already running. Its own step label says so, and is already translated.
            com.noop.ingest.ImportProgress.state.value?.let {
                status = com.noop.ingest.ImportProgress.stepLabel(context, it)
                Toast.makeText(context, status, Toast.LENGTH_LONG).show()
            }
        }
    }

    val whoopImportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri -> if (uri != null) runImport { WhoopCsvImporter.importZip(context, uri, viewModel.repo) } }

    val appleImportLauncher = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument(),
    ) { uri -> if (uri != null) runImport { AppleHealthImporter.importExport(context, uri, viewModel.repo) } }

    // Import with whatever Android grants NOW, not with the dialog's answer: that covers only what it asked
    // about, so declining the new types used to cancel an import whose other types were long granted
    // (2026-11-14). The same rule as DataSourcesScreen. Counts and group keys only, never permission names.
    fun importWithCurrentGrants(afterDialog: Boolean) {
        scope.launch {
            val granted = HealthConnectImporter.grantedPermissions(context)
            val selectedPermissions = HealthConnectImporter.permissionsFor(hcReadTypes)
            val hit = granted.count { it in selectedPermissions }
            val without = HealthConnectImporter.categoriesWithoutGrant(hcReadTypes, granted)
            viewModel.ble.externalLog("Health Connect: ${if (afterDialog) "after the permission request " else ""}" +
                                          "$hit of ${selectedPermissions.size} selected permission(s) granted" +
                                          if (without.isEmpty()) "" else ", still without a grant: ${without.joinToString(",")}")
            if (HealthConnectImporter.anySelectedGranted(hcReadTypes, granted)) {
                runImport { HealthConnectImporter.importAll(context, viewModel.repo, ProfileStore.from(context).heightCm) }
            } else {
                status = healthConnectDenied
                Toast.makeText(context, healthConnectDenied, Toast.LENGTH_LONG).show()
            }
        }
    }

    val hcPermissionLauncher = rememberLauncherForActivityResult(
        PermissionController.createRequestPermissionResultContract(),
    ) { _ ->
        // Marked HERE, not before the launch: the contract answers even when the system shows nothing, so
        // a request that never reached the wearer used to count as asked while leaving no trace at all.
        HealthConnectImporter.markPermissionsAsked(context, hcReadTypes)
        importWithCurrentGrants(afterDialog = true)
    }

    val healthConnectAvailable = remember {
        HealthConnectImporter.sdkStatus(context) == HealthConnectClient.SDK_AVAILABLE
    }

    fun startHealthConnect() {
        scope.launch {
            val granted = HealthConnectImporter.grantedPermissions(context)
            // #645: a user who predates the selector has nothing stored. Recover their real scope from
            // what Android already grants BEFORE the switches are read back, or a first visit would
            // show Recovery-only and saving it would lock in the narrowing.
            HealthConnectImporter.migrateSelectionFromGrants(context, granted)
            // A watch wearer's shown defaults (steps, workouts, calories with recovery) are stored now, as they ask
            // for the import, and only over the untouched default scope.
            if (watchMode && hcReadTypes != HealthConnectImporter.DEFAULT_TYPES &&
                HealthConnectImporter.selectedTypes(context) == HealthConnectImporter.DEFAULT_TYPES) {
                HealthConnectImporter.setSelectedTypes(context, hcReadTypes)
            }
            hcReadTypes = HealthConnectImporter.selectedTypes(context)
            if (hcReadTypes.isEmpty()) return@launch
            // Only what was never asked, the same decision as DataSourcesScreen: a declined type is not asked
            // for again on every tap; a newly selected type and the history permission are asked once.
            val request = HealthConnectImporter.permissionsToRequest(context, hcReadTypes, granted)
            viewModel.ble.externalLog("Health Connect: sdk=${HealthConnectImporter.sdkStatus(context)} " +
                                          "types=${hcReadTypes.size} new to ask=${request.size}")
            if (request.isEmpty()) {
                importWithCurrentGrants(afterDialog = false)
            } else {
                hcPermissionLauncher.launch(request)
            }
        }
    }

    fun openHealthConnectSettings() {
        runCatching {
            context.startActivity(Intent(HealthConnectClient.ACTION_HEALTH_CONNECT_SETTINGS))
        }.onFailure {
            Toast.makeText(context, healthConnectDenied, Toast.LENGTH_LONG).show()
        }
    }

    // A watch wearer connects Health Connect here (the same permission flow the import page runs): the history is read at
    // once. The three habits below make the scores as good as the watch allows (iOS `WatchSetupStep`).
    if (watchMode) {
        StepShell(
            title = uiString(R.string.onboarding_watch_title),
            subtitle = uiString(R.string.onboarding_watch_subtitle),
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(12.dp),
            ) {
                NoopCard(padding = 16.dp) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        if (healthConnectAvailable) ImportDepthChooser(enabled = !busy)
                        OnboardingActionButton(
                            label = uiString(R.string.l10n_onboarding_screen_import_from_health_connect_35d55e21),
                            icon = Icons.Filled.MonitorHeart,
                            enabled = !busy && healthConnectAvailable && hcReadTypes.isNotEmpty(),
                        ) { startHealthConnect() }
                        if (healthConnectAvailable) {
                            val routesAwaitingConsent = remember(busy) { HealthConnectImporter.routesAwaitingConsent(context) }
                            HealthConnectCategorySelector(
                                selected = hcReadTypes,
                                onSelectionChange = { types ->
                                    hcReadTypes = types
                                    HealthConnectImporter.setSelectedTypes(context, types)
                                },
                                routesAwaitingConsent = routesAwaitingConsent,
                                onOpenHealthConnect = { openHealthConnectSettings() },
                            )
                        }
                    }
                }
                if (!healthConnectAvailable) {
                    Text(
                        uiString(R.string.l10n_onboarding_screen_health_connect_is_not_available_on_0336b16d),
                        style = NoopType.footnote,
                        color = Palette.textTertiary,
                        textAlign = TextAlign.Center,
                    )
                }
                status?.let {
                    Text(
                        it,
                        style = NoopType.footnote,
                        color = if (busy) setupEmber().legibleText() else Palette.textSecondary,
                        textAlign = TextAlign.Center,
                    )
                }
                FeatureRow(Icons.Rounded.Hotel, "indigo", uiString(R.string.onboarding_watch_night_title),
                           uiString(R.string.onboarding_watch_night_body))
                FeatureRow(Icons.Rounded.Bedtime, "purple", uiString(R.string.onboarding_watch_sleep_title),
                           uiString(R.string.onboarding_watch_sleep_body))
                FeatureRow(Icons.Rounded.BatteryChargingFull, "green", uiString(R.string.onboarding_watch_charge_title),
                           uiString(R.string.onboarding_watch_charge_body))
                FeatureRow(Icons.Rounded.Info, "blue", uiString(R.string.onboarding_watch_differs_title),
                           uiString(R.string.onboarding_watch_differs_body))
            }
        }
        return
    }

    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_bring_your_history_5b8775c9),
        subtitle = uiString(R.string.onboarding_import_subtitle),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            IconBadge(icon = Icons.Filled.Storage, tint = setupEmber(), size = 82)
            InfoCard(
                icon = Icons.Filled.AutoGraph,
                role = "blue",
                title = uiString(R.string.l10n_onboarding_screen_history_fills_the_dashboard_immediately_9728dde5),
                message = uiString(R.string.onboarding_import_history_body),
            )

            NoopCard(padding = 16.dp) {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OnboardingActionButton(
                        label = uiString(R.string.l10n_onboarding_screen_import_whoop_export_zip_16f4176b),
                        icon = Icons.Filled.FileUpload,
                        enabled = !busy,
                    ) { whoopImportLauncher.launch(arrayOf("*/*")) }
                    // Beside the Health Connect button and not above both: a file import reads whatever
                    // the file holds, and only the Health Connect read takes a window. This is the first
                    // import anybody runs, which is the one a decade-wide read kills on a strict phone.
                    if (healthConnectAvailable) ImportDepthChooser(enabled = !busy)
                    OnboardingActionButton(
                        label = uiString(R.string.l10n_onboarding_screen_import_from_health_connect_35d55e21),
                        icon = Icons.Filled.MonitorHeart,
                        enabled = !busy && healthConnectAvailable && hcReadTypes.isNotEmpty(),
                    ) { startHealthConnect() }
                    if (healthConnectAvailable) {
                        val routesAwaitingConsent = remember(busy) { HealthConnectImporter.routesAwaitingConsent(context) }
                        HealthConnectCategorySelector(
                            selected = hcReadTypes,
                            onSelectionChange = { types ->
                                hcReadTypes = types
                                HealthConnectImporter.setSelectedTypes(context, types)
                            },
                            routesAwaitingConsent = routesAwaitingConsent,
                            onOpenHealthConnect = { openHealthConnectSettings() },
                        )
                    }
                    OnboardingActionButton(
                        label = uiString(R.string.l10n_onboarding_screen_import_apple_health_export_077b5624),
                        icon = Icons.Filled.FavoriteBorder,
                        enabled = !busy,
                    ) { appleImportLauncher.launch(arrayOf("*/*")) }
                }
            }

            if (!healthConnectAvailable) {
                Text(
                    uiString(R.string.l10n_onboarding_screen_health_connect_is_not_available_on_0336b16d),
                    style = NoopType.footnote,
                    color = Palette.textTertiary,
                    textAlign = TextAlign.Center,
                )
            }
            status?.let {
                Text(
                    it,
                    style = NoopType.footnote,
                    color = if (busy) setupEmber().legibleText() else Palette.textSecondary,
                    textAlign = TextAlign.Center,
                )
            }
        }
    }
}

@Composable
private fun NotificationsStep(device: OnboardingDevice = OnboardingDevice.Strap) {
    StepShell(
        title = uiString(R.string.l10n_onboarding_screen_stay_in_the_loop_f54254af),
        // Nearly every alert starts switched off, so the page says where they are turned on (iOS `NotificationsStep`).
        subtitle = com.noop.core.StudioText.t(
            if (device == OnboardingDevice.Strap) "Your strap can tap your wrist. It stays quiet until you turn on what you want in Settings, under %@."
            else "Forge can remind you of what you choose. You turn it on later in Settings, under %@.",
            uiString(R.string.forge_settings_group_notifications_alerts)),
    ) {
        Column(
            modifier = Modifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(18.dp),
        ) {
            IconBadge(icon = Icons.Filled.Notifications, tint = setupEmber(), size = 86)
            // A watch or a ring has no strap to tap: NOOP's alerts reach a watch as any phone notification does, so the
            // step says that instead of promising a strap buzz (iOS `NotificationsStep(device:)`).
            if (device == OnboardingDevice.Watch) {
                InfoCard(
                    icon = Icons.Rounded.Watch,
                    role = "green",
                    title = uiString(R.string.onboarding_notifications_watch_title),
                    message = uiString(R.string.onboarding_notifications_watch_body),
                )
                Checkline(uiString(R.string.onboarding_notifications_watch_alerts))
                Checkline(uiString(R.string.onboarding_notifications_nostrap_local))
            } else if (device == OnboardingDevice.Oura) {
                InfoCard(
                    icon = Icons.Rounded.PhoneAndroid,
                    role = "green",
                    title = uiString(R.string.onboarding_notifications_ring_title),
                    message = uiString(R.string.onboarding_notifications_ring_body),
                )
                Checkline(uiString(R.string.onboarding_notifications_ring_alerts))
                Checkline(uiString(R.string.onboarding_notifications_nostrap_local))
            } else {
                InfoCard(
                    icon = Icons.Filled.Bluetooth,
                    role = "green",
                    title = uiString(R.string.l10n_onboarding_screen_a_quiet_ongoing_status_97bf2a44),
                    message = uiString(R.string.onboarding_notifications_status_body),
                )
                // What the permission is for on the wrist, as the iPhone's page says it.
                InfoCard(
                    icon = Icons.Filled.Notifications,
                    role = "green",
                    title = uiString(R.string.onboarding_notifications_buzz_title),
                    message = uiString(R.string.onboarding_notifications_buzz_body),
                )
                Checkline(uiString(R.string.onboarding_notifications_pick_apps))
                Checkline(uiString(R.string.onboarding_notifications_alerts))
            }
            Checkline(uiString(R.string.onboarding_notifications_permission))
        }
    }
}

// MARK: - Device choice (NOOP without a strap)

/**
 * Strap, watch or Oura ring, as iOS `DeviceStep`. The watch is read through Health Connect, so it is greyed out, with the
 * reason, where this phone has none.
 */
@Composable
private fun DeviceStep(device: OnboardingDevice, onChange: (OnboardingDevice) -> Unit) {
    val context = LocalContext.current
    val healthConnectAvailable = remember { HealthConnectImporter.sdkStatus(context) == HealthConnectClient.SDK_AVAILABLE }
    StepShell(
        title = uiString(R.string.onboarding_device_title),
        subtitle = uiString(R.string.onboarding_device_subtitle),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            DeviceChoice(OnboardingDevice.Strap, device, R.drawable.device_strap,
                         uiString(R.string.onboarding_device_strap_title), uiString(R.string.onboarding_device_strap_body),
                         unusable = null, onChange = onChange)
            DeviceChoice(OnboardingDevice.Watch, device, R.drawable.device_watch,
                         uiString(R.string.onboarding_device_watch_title), uiString(R.string.onboarding_device_watch_body),
                         unusable = if (healthConnectAvailable) null
                                    else uiString(R.string.l10n_onboarding_screen_health_connect_is_not_available_on_0336b16d),
                         onChange = onChange)
            DeviceChoice(OnboardingDevice.Oura, device, R.drawable.device_ring,
                         uiString(R.string.onboarding_device_oura_title), uiString(R.string.onboarding_device_oura_body),
                         unusable = null, onChange = onChange)
        }
    }
}

@Composable
private fun DeviceChoice(value: OnboardingDevice, chosen: OnboardingDevice, @androidx.annotation.DrawableRes photo: Int,
                         title: String, body: String, unusable: String?, onChange: (OnboardingDevice) -> Unit) {
    val selected = chosen == value
    Box(Modifier.alpha(if (unusable != null) 0.5f else 1f)
            .then(if (unusable == null) Modifier.clickable(role = androidx.compose.ui.semantics.Role.RadioButton) { onChange(value) } else Modifier)
            .semantics { this.selected = selected }) {
        NoopCard(padding = 14.dp) {
            Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.Top) {
                // The device itself as a rounded square photo; a greyed choice fades with the card. Decorative only.
                androidx.compose.foundation.Image(androidx.compose.ui.res.painterResource(photo), contentDescription = null,
                    contentScale = androidx.compose.ui.layout.ContentScale.Crop,
                    modifier = Modifier.size(64.dp).clip(RoundedCornerShape(14.dp)))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                    Text(title, style = NoopType.headline, color = Palette.textPrimary)
                    Text(unusable ?: body, style = NoopType.subhead, color = Palette.textSecondary)
                }
                Icon(if (selected) Icons.Rounded.CheckCircle else Icons.Rounded.RadioButtonUnchecked, contentDescription = null,
                     tint = if (selected) setupEmber() else Palette.textTertiary)
            }
        }
    }
}

/**
 * The Oura ring's setup, as iOS `RingSetupStep`: what taking the ring over means, then the takeover the Devices screen
 * already runs (`AddDeviceWizard`, the Oura gate with its consent tick). Nothing here talks to the ring itself.
 */
@Composable
private fun RingSetupStep(viewModel: AppViewModel) {
    var showTakeover by rememberSaveable { mutableStateOf(false) }
    val phase by viewModel.ouraAdoptPhase.collectAsState()
    val connected = phase == com.noop.ble.OuraLiveSource.AdoptPhase.Streaming
    StepShell(
        title = uiString(R.string.onboarding_ring_title),
        subtitle = uiString(R.string.onboarding_ring_subtitle),
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            FeatureRow(Icons.Rounded.Sync, "orange", uiString(R.string.onboarding_ring_takeover_title),
                       uiString(R.string.onboarding_ring_takeover_body))
            FeatureRow(Icons.Rounded.Lock, "green", uiString(R.string.onboarding_ring_private_title),
                       uiString(R.string.onboarding_ring_private_body))
            FeatureRow(Icons.Rounded.Hotel, "indigo", uiString(R.string.onboarding_ring_night_title),
                       uiString(R.string.onboarding_ring_night_body))
            FeatureRow(Icons.Rounded.Info, "blue", uiString(R.string.onboarding_ring_keep_title),
                       uiString(R.string.onboarding_ring_keep_body))
            NoopCard(padding = 16.dp) {
                OnboardingActionButton(
                    label = uiString(if (connected) R.string.onboarding_ring_connected else R.string.onboarding_ring_take_over),
                    icon = if (connected) Icons.Filled.CheckCircle else Icons.Rounded.Sync,
                    enabled = !connected,
                ) { showTakeover = true }
            }
        }
    }
    if (showTakeover) {
        androidx.compose.ui.window.Dialog(
            onDismissRequest = { showTakeover = false },
            properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false),
        ) {
            Surface(Modifier.fillMaxSize(), color = Palette.surfaceBase) {
                AddDeviceWizard(viewModel = viewModel, onClose = { showTakeover = false }, startAtOura = true)
            }
        }
    }
}

// MARK: - Pieces

@Composable
private fun FeatureRow(icon: ImageVector, role: String, title: String, body: String) {
    NoopCard(padding = 16.dp) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.Top,
        ) {
            OnboardingIcon(icon, role, 44.dp)
            Column(verticalArrangement = Arrangement.spacedBy(5.dp), modifier = Modifier.weight(1f)) {
                Text(title, style = NoopType.headline, color = Palette.textPrimary)
                Text(body, style = NoopType.subhead, color = Palette.textSecondary)
            }
        }
    }
}

@Composable
private fun ExpectationCard(e: AppChangelog.Expectation, role: String) {
    NoopCard(padding = 14.dp) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.Top,
        ) {
            OnboardingIcon(e.icon, role, 32.dp)
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(e.title, style = NoopType.headline, color = Palette.textPrimary)
                Text(e.body, style = NoopType.subhead, color = Palette.textSecondary)
            }
        }
    }
}

@Composable
private fun InfoCard(icon: ImageVector, role: String, title: String, message: String) {
    NoopCard(padding = 16.dp) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalAlignment = Alignment.Top,
        ) {
            OnboardingIcon(icon, role, 40.dp)
            Column(verticalArrangement = Arrangement.spacedBy(5.dp), modifier = Modifier.weight(1f)) {
                Text(title, style = NoopType.headline, color = Palette.textPrimary)
                Text(message, style = NoopType.subhead, color = Palette.textSecondary)
            }
        }
    }
}

@Composable
private fun OnboardingActionButton(
    label: String,
    icon: ImageVector,
    enabled: Boolean,
    onClick: () -> Unit,
) {
    Button(
        onClick = onClick,
        enabled = enabled,
        modifier = Modifier.fillMaxWidth(),
        colors = ButtonDefaults.buttonColors(
            containerColor = solidButton().fill,
            contentColor = solidButton().ink,
            disabledContainerColor = Palette.surfaceInset,
            disabledContentColor = Palette.textTertiary,
        ),
    ) {
        Icon(icon, contentDescription = null, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(8.dp))
        Text(label, style = NoopType.body)
    }
}

@Composable
private fun Checkline(text: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
        verticalAlignment = Alignment.Top,
    ) {
        Icon(Icons.Filled.Check, contentDescription = null, tint = Palette.statusPositive, modifier = Modifier.size(17.dp))
        Text(text, style = NoopType.subhead, color = Palette.textSecondary, modifier = Modifier.weight(1f))
    }
}

@Composable
private fun IconBadge(icon: ImageVector, tint: Color, size: Int) {
    Box(
        modifier = Modifier
            .size(size.dp)
            .clip(CircleShape)
            .background(tint.copy(alpha = 0.13f))
            .border(1.dp, tint.copy(alpha = 0.28f), CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint.legibleOnWash(0.13f), modifier = Modifier.size((size * 0.42f).dp))
    }
}

/** Label-left, control-right form row — mirrors Settings' FormRow so profile editors match. */
@Composable
private fun ProfileFieldRow(label: String, control: @Composable () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 44.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(label, style = NoopType.body, color = Palette.textPrimary, modifier = Modifier.weight(1f))
        control()
    }
}

@Composable
private fun ThinDivider() {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(1.dp)
            .background(Palette.hairline),
    )
}

private data class OnboardingSexOption(val tag: String, val labelRes: Int)

private val ONBOARDING_SEX_OPTIONS = listOf(
    OnboardingSexOption("male", R.string.onboarding_male),
    OnboardingSexOption("female", R.string.onboarding_female),
    OnboardingSexOption("nonbinary", R.string.fsp1_sex_nonbinary),
)

// MARK: - Your Today

/** What Today would start with as the picks stand; nothing once somebody arranged it themselves. */
@Composable
private fun TodayProposal(picked: List<String>) {
    val context = LocalContext.current
    val titles by produceState(emptyList<String>(), picked) {
        val layout = withContext(Dispatchers.IO) { com.noop.ui.forge.TodayWidgets.tokens(context) }
        value = com.noop.core.CoreTodayStart.read(context, picked, emptyList(), layout, save = false).json?.takeIf { it.optBoolean("arrange") }
            ?.let { com.noop.core.CoreOnboarding.tiles(it).map { t -> t.title } }.orEmpty()
    }
    if (picked.isNotEmpty() && titles.isNotEmpty()) TodayProposalCard(titles)
}

/** The order the picks give Today, before it is laid (iOS `TodayProposalCard`). */
@Composable
private fun TodayProposalCard(titles: List<String>) {
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(Palette.surfaceRaised).padding(16.dp)
            .semantics(mergeDescendants = true) {},
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(com.noop.core.StudioText.t("Your Today"), style = NoopType.headline, color = Palette.textPrimary)
        titles.forEachIndexed { i, title ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text((i + 1).toString(), style = NoopType.footnote, color = Palette.textTertiary, modifier = Modifier.widthIn(min = 16.dp))
                Text(title, style = NoopType.subhead, color = Palette.textPrimary)
            }
        }
        Text(com.noop.core.StudioText.t("Chosen for your goal, change what you like."), style = NoopType.footnote, color = Palette.textSecondary)
    }
}

/**
 * A coloured symbol tile for the onboarding's choices, as iOS's `OnboardingIcon`: the choice's system colour as a soft
 * gradient, a white symbol, a shadow in the same colour, so each choice reads by its colour before its words.
 */
@Composable
internal fun OnboardingIcon(symbol: String, role: String, size: androidx.compose.ui.unit.Dp) =
    OnboardingIcon(onboardingSymbol(symbol), role, size)

/** A Forge token in the look the onboarding shows (the app's Appearance choice, as the Forge screens read it). */
@Composable
private fun com.noop.ui.forge.ForgeColor.onboard(): androidx.compose.ui.graphics.Color =
    androidx.compose.ui.graphics.Color(if (com.noop.ui.forge.forgeDark()) dark else light)

/** The one accent of the setup, whatever theme is chosen on its design page: the ember of its buttons and its progress (iOS `SetupAccent`). */
@Composable
internal fun setupEmber(): androidx.compose.ui.graphics.Color = com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard()

/** Text and symbols on [setupEmber]. */
@Composable
internal fun setupOnEmber(): androidx.compose.ui.graphics.Color = com.noop.ui.forge.ForgeTokens.StrandPalette.forgeOnEmber.onboard()

/** The expectation rows' colours in turn, as iOS's `ExpectationsStep.roles`. */
private val EXPECTATION_ROLES = listOf("purple", "blue", "orange", "teal", "pink")

/** The NOOP Forge mark the onboarding opens and closes with, as iOS's `ForgeWelcomeMark`. */
@Composable
private fun ForgeWelcomeMark(size: androidx.compose.ui.unit.Dp) {
    val ember = com.noop.ui.forge.ForgeTokens.StrandPalette.forgeEmber.onboard()
    val shape = RoundedCornerShape(size * 0.225f)
    androidx.compose.foundation.Image(
        painter = androidx.compose.ui.res.painterResource(R.drawable.forge_welcome_icon),
        contentDescription = com.noop.ui.forge.BRAND,
        modifier = Modifier.size(size).shadow(16.dp, shape, ambientColor = ember, spotColor = ember).clip(shape),
    )
}

/** The symbol or number on a choice's colour: ink on the bright ones, where white stays under 3:1 (iOS `glyph`). */
@Composable
private fun onboardingGlyph(role: String): androidx.compose.ui.graphics.Color =
    if (role in setOf("mint", "yellow", "cyan")) com.noop.ui.forge.ForgeTokens.StrandPalette.inkOnBright.onboard()
    else androidx.compose.ui.graphics.Color.White

@Composable
private fun OnboardingIcon(vector: ImageVector, role: String, size: androidx.compose.ui.unit.Dp) {
    val color = onboardingColor(role)
    val shape = RoundedCornerShape(size * 0.28f)
    Box(
        Modifier.size(size)
            .shadow(6.dp, shape, ambientColor = color, spotColor = color)
            .clip(shape)
            .background(androidx.compose.ui.graphics.Brush.verticalGradient(
                listOf(androidx.compose.ui.graphics.lerp(color, androidx.compose.ui.graphics.Color.White, 0.18f), color))),
        contentAlignment = Alignment.Center,
    ) {
        Icon(vector, contentDescription = null, tint = onboardingGlyph(role),
             modifier = Modifier.size(size * 0.5f))
    }
}

/** The colour role the core names (`AppleInspiredColorRole` on iOS) from the system palette both apps share. */
@Composable
private fun onboardingColor(role: String): androidx.compose.ui.graphics.Color {
    val t = com.noop.ui.forge.ForgeTokens.Color
    val c = when (role) {
        "blue" -> t.systemBlue; "teal" -> t.systemTeal; "cyan" -> t.systemCyan; "indigo" -> t.systemIndigo
        "purple" -> t.systemPurple; "pink" -> t.systemPink; "red" -> t.systemRed; "orange" -> t.systemOrange
        "yellow" -> t.systemYellow; "green" -> t.systemGreen; "mint" -> t.systemMint; "brown" -> t.systemBrown
        else -> t.systemGray
    }
    return c.onboard()
}

/** The SF Symbol the core names, as the nearest Material icon. */
private fun onboardingSymbol(symbol: String): androidx.compose.ui.graphics.vector.ImageVector = when (symbol) {
    "moon.stars.fill", "moon.zzz.fill" -> Icons.Rounded.Bedtime
    "leaf.fill" -> Icons.Rounded.Spa
    "dumbbell.fill" -> Icons.Rounded.Dumbbell
    "figure.run" -> Icons.Rounded.DirectionsRun
    "scalemass.fill" -> Icons.Rounded.MonitorWeight
    "heart.fill", "bolt.heart.fill" -> Icons.Rounded.Favorite
    "waveform.path.ecg" -> Icons.Rounded.MonitorHeart
    "bolt.fill" -> Icons.Rounded.Bolt
    "bed.double.fill" -> Icons.Rounded.Hotel
    "chart.bar.fill" -> Icons.Rounded.BarChart
    "calendar.badge.clock" -> Icons.Rounded.EventAvailable
    "flame.fill" -> Icons.Rounded.LocalFireDepartment
    "flame.circle.fill" -> Icons.Rounded.Whatshot
    "fork.knife" -> Icons.Rounded.Restaurant
    "wind", "lungs.fill" -> Icons.Rounded.Air
    "moon.fill" -> Icons.Rounded.DarkMode
    "hourglass" -> Icons.Rounded.HourglassBottom
    "gauge.with.dots.needle.33percent" -> Icons.Rounded.Speed
    "figure.walk" -> Icons.Rounded.DirectionsWalk
    "figure.stand" -> Icons.Rounded.Accessibility
    "sun.max.fill" -> Icons.Rounded.WbSunny
    "water.waves" -> Icons.Rounded.Waves
    "circle.lefthalf.filled" -> Icons.Rounded.Contrast
    else -> Icons.Rounded.Star
}

private val DAY_PICTURES = listOf(R.drawable.onboarding_day1, R.drawable.onboarding_day2, R.drawable.onboarding_day3,
                                  R.drawable.onboarding_day4, R.drawable.onboarding_day5, R.drawable.onboarding_day6)

/** Six photos through a day of movement and recovery, crossfading with onboarding progress. */
@Composable
private fun OnboardingDayPicture(progress: Float, hero: Boolean) {
    val index = (progress * 5).roundToInt().coerceIn(0, 5)
    val base = Palette.surfaceBase
    // Behind the words the light veil is denser: dark grey text over the runner's jacket and trousers was 3:1.
    val stops = if (hero && Palette.isLight) arrayOf(0f to base.copy(alpha = 0f), 0.32f to base.copy(alpha = 0.38f),
                                  0.48f to base.copy(alpha = 0.78f), 0.82f to base.copy(alpha = 0.86f), 1f to base.copy(alpha = 0.9f))
                else if (hero) arrayOf(0f to base.copy(alpha = 0f), 0.32f to base.copy(alpha = 0.38f),
                                  0.55f to base.copy(alpha = 0.55f), 0.82f to base.copy(alpha = 0.8f), 1f to base.copy(alpha = 0.9f))
                else arrayOf(0f to base.copy(alpha = 0.78f), 0.2f to base.copy(alpha = 0.88f),
                             0.45f to base.copy(alpha = 0.93f), 1f to base.copy(alpha = 0.96f))
    Box(Modifier.fillMaxSize()) {
        androidx.compose.animation.Crossfade(targetState = index, animationSpec = tween(900), label = "") { i ->
            androidx.compose.foundation.Image(
                painter = androidx.compose.ui.res.painterResource(DAY_PICTURES[i]), contentDescription = null,
                contentScale = androidx.compose.ui.layout.ContentScale.Crop, alignment = Alignment.TopCenter,
                // The first photo stands closer, so the runner's face is above the app icon, not behind it (iOS).
                // Behind every page but the welcome it is a blurred mood. Before Android 12 there is no blur and the veil does it alone.
                modifier = Modifier.fillMaxSize().then(if (hero) Modifier else Modifier.blur(24.dp)).graphicsLayer {
                    val closer = if (i == 0 && hero) 1.14f else 1f
                    scaleX = closer; scaleY = closer
                    transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f)
                },
            )
        }
        Box(Modifier.fillMaxSize().background(Brush.verticalGradient(colorStops = stops)))
    }
}
