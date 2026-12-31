package com.noop.ui.forge

import androidx.compose.foundation.layout.fillMaxHeight
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.offset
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
import androidx.compose.ui.draw.shadow
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.AddCircle
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.ChevronLeft
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Numbers
import androidx.compose.material.icons.rounded.QrCodeScanner
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material.icons.rounded.StarBorder
import androidx.compose.material.icons.rounded.TextSnippet
import androidx.compose.material.icons.rounded.UnfoldMore
import androidx.compose.material3.AlertDialog
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextOverflow
import com.noop.core.CoreUndoDelete
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.produceState
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.unit.sp
import androidx.compose.ui.input.pointer.pointerInput
import com.noop.R
import com.noop.core.CoreDietPlan
import com.noop.core.CoreEnergyPlan
import com.noop.core.CoreFood
import com.noop.core.CoreMealPlan
import com.noop.core.CoreRead
import com.noop.core.StudioText
import com.noop.ingest.FoodCartFollowUp
import com.noop.ingest.FoodHealthConnect
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.NumberFormat
import com.noop.ui.logicalDayNow
import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Fork (DX23876), decision 2026-11-08: the Food page after iOS `ForgeFoodView`, in its two views since 2026-12-03:
 * Day shows how the day stands and takes entries, History holds the readings. One day of the shared food log:
 * calories against the energy plan's goal (`FoodTargets` in the core), the macronutrients, the nutrients worth a
 * look and the meals in eating order; adding through search, recent, favourites, own foods, the barcode scanner,
 * a quick calorie entry and, with the coach on, a described meal. Every figure comes from the core.
 */
@Composable
internal fun ForgeFoodPage(onBack: () -> Unit, onOpenBody: () -> Unit = {}, asTab: Boolean = false,
                           viewModel: com.noop.ui.AppViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    // The pages the "All in Nutrition" list opens (energy, water), over the tab.
    val more = rememberMoreNavigator()
    var day by remember { mutableStateOf(logicalDayNow()) }
    // As the Nutrition tab the page can stay open past midnight; a page on today moves on with the date (iOS
    // `followToday`), another day stays where it was put. Re-stamped on every resume, as the journal does.
    var knownToday by remember { mutableStateOf(logicalDayNow()) }
    val lifecycleOwner = androidx.lifecycle.compose.LocalLifecycleOwner.current
    androidx.compose.runtime.DisposableEffect(lifecycleOwner) {
        val observer = androidx.lifecycle.LifecycleEventObserver { _, event ->
            if (event == androidx.lifecycle.Lifecycle.Event.ON_RESUME) {
                val today = logicalDayNow()
                if (today != knownToday) {
                    if (day == knownToday) day = today
                    knownToday = today
                }
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }
    // The day's figures open on what the page last read for it in this process (`ForgeTabCache`), so the Nutrition tab
    // opened again draws its summary and goals at once and reads again behind them.
    var summary by remember { mutableStateOf(ForgeTabCache.get<CoreFood.Day>("food.summary.$day")) }
    // Entries whose delete waits on the undo bar (decision 7, 2026-12-17): the core leaves them out of the day.
    var hiddenEntries by remember { mutableStateOf(emptySet<String>()) }
    val undo = rememberForgeUndoState()
    // The diet plan (decision 2026-11-09) outranks the base goals; its figures come from the core.
    var dietPlan by remember { mutableStateOf(CoreDietPlan.load(context)) }
    // The plan as the weight goal names its goal weight, read off the main thread (one goal weight, 2026-11-26).
    LaunchedEffect(Unit) {
        kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) { CoreDietPlan.loadLinked(context) }?.let { dietPlan = it }
    }
    var planResolved by remember { mutableStateOf<CoreDietPlan.Resolved?>(null) }
    var keepFailed by androidx.compose.runtime.saveable.rememberSaveable { mutableStateOf(false) }
    var planWeek by remember { mutableStateOf<CoreDietPlan.Outcome?>(null) }
    var planWeekApplied by remember { mutableStateOf(false) }
    var planInputs by remember { mutableStateOf<Pair<Double?, Double?>>(null to null) }
    // The energy plan, held rather than asked for twice: it reads a month of day summaries and a balance
    // estimate over half a year, and the goal below needs the same one the burn figures came from.
    var energyPlan by remember { mutableStateOf<CoreEnergyPlan.Plan?>(null) }
    // Set once the plan was asked, whatever it answered: until then a day without a goal is one still being read.
    var planRead by remember { mutableStateOf(false) }
    var goalRead by remember { mutableStateOf(false) }
    var planning by remember { mutableStateOf(false) }
    var showPlan by remember { mutableStateOf(false) }
    // The day as the plan reads it (core `food.planDay`): its phase, training-day shift and active-day extra.
    var planDay by remember { mutableStateOf<CoreDietPlan.PlanDay?>(null) }
    var advice by remember { mutableStateOf<CoreDietPlan.AdviceReport?>(null) }
    // The coach's proposed plan change waiting on the plan page (iOS `DietChangeCard`).
    var planChange by remember { mutableStateOf<CoreDietPlan.Change?>(null) }
    var proteinFoods by remember { mutableStateOf(false) }
    // The day's goal, resolved by the CORE in the one order the app resolves it in (`FoodTargets.dayGoal`):
    // the plan's own day, then the plan without that day's context, then the fixed goal, then the energy
    // plan. The Today tile asks the same way, so the page and the tile cannot name different goals, and
    // this page no longer holds a second copy of that order (2026-11-19).
    var goals by remember { mutableStateOf(ForgeTabCache.get<CoreFood.Goals>("food.goals.$day")) }
    val goal = goals?.kcal
    var dayNutrients by remember { mutableStateOf<CoreFood.NutrientReport?>(null) }
    var pinned by remember { mutableStateOf(foodPinned(context)) }
    var burnedByDay by remember { mutableStateOf(ForgeTabCache.get<Map<String, Double>>("food.burnedByDay") ?: emptyMap()) }
    // Bumped when a setting or the plan changed, which the store does not count as food. What is logged, wherever it was
    // logged (this page, the plus over the tab, the coach, an import), moves the store's food counter; nothing here
    // reads again by itself after a write.
    var settingsRevision by remember { mutableIntStateOf(0) }
    val revision = listOf(settingsRevision, rememberDataKey("food"))
    // Supplements and food planned ahead (2026-12-27), as iOS `ForgeFoodModel+Plan`.
    var supplements by remember { mutableStateOf(com.noop.core.CoreFoodAhead.SupplementDay()) }
    var moreOpen by remember { mutableStateOf(com.noop.ui.NoopPrefs.of(context).getBoolean(FOOD_DAY_MORE, false)) }
    // A fast that runs or ended today or yesterday: the timer is in use and stands beside the meals.
    var fasted by remember { mutableStateOf(false) }
    val coreData by com.noop.core.CoreShadow.dataRevision.collectAsState()
    LaunchedEffect(coreData, revision) {
        fasted = withContext(Dispatchers.IO) { com.noop.core.CoreFasting.state(context) }?.let { it.running != null || it.ended.isNotEmpty() } == true
    }
    var planned by remember { mutableStateOf<com.noop.core.CoreFoodAhead.Plan?>(null) }
    // The supplement page: a product being changed, or none for a new one.
    var editingSupplement by remember { mutableStateOf<com.noop.core.CoreFoodAhead.Supplement?>(null) }
    var addingSupplement by remember { mutableStateOf(false) }
    var changingPlanned by remember { mutableStateOf<com.noop.core.CoreFoodAhead.Item?>(null) }
    var planningMeal by remember { mutableStateOf<CoreFood.Meal?>(null) }
    var eatingPlanned by remember { mutableStateOf(false) }
    val ahead = day.isAfter(logicalDayNow())
    // The first-visit setup (owner, 2026-11-09) comes first; a request to add (Today's Log sheet, the Health & body
    // card) is kept and opens the add page once the setup closes.
    var setup by remember { mutableStateOf(foodSetupNeeded(context)) }
    val arrivedToAdd = remember { FoodArrival.consume() }
    // Held only while the setup stands in front; an add page opened at once is not opened again later.
    var addAfterSetup by remember { mutableStateOf(arrivedToAdd && setup) }
    var adding by remember { mutableStateOf(arrivedToAdd && !setup) }
    // The meal whose plus opened the add page; everything added then joins it.
    var addSlot by remember { mutableStateOf<CoreFood.Slot?>(null) }
    // The page always opens on the day; the shown date holds for both views.
    var history by remember { mutableStateOf(false) }
    var settings by remember { mutableStateOf(false) }
    var editing by remember { mutableStateOf<CoreFood.Entry?>(null) }
    var nutrients by remember { mutableStateOf<CoreFood.NutrientReport?>(null) }
    var showNutrients by remember { mutableStateOf(false) }
    var week by remember { mutableStateOf(ForgeTabCache.get<CoreFood.Week>("food.week.$day")) }
    // Each day of the week strip measured against its own goal, from the same resolver as the shown day (iOS).
    var weekGoals by remember { mutableStateOf<Map<String, CoreFood.Goals>>(emptyMap()) }
    var habit by remember { mutableStateOf<CoreFood.Habit?>(null) }
    var sentence by remember { mutableStateOf(CoreFood.Sentence()) }
    var showScore by remember { mutableStateOf(false) }
    // Notes, goal state, badges, favourites and kept meals (owner, 2026-11-21), all from the core.
    var quality by remember { mutableStateOf<com.noop.core.CoreFoodNotes.Quality?>(null) }
    var showBadges by remember { mutableStateOf(false) }
    var celebrating by remember { mutableStateOf<String?>(null) }
    var keptMeals by remember { mutableStateOf<List<com.noop.core.CoreFoodNotes.Meal>>(emptyList()) }
    var ideas by remember { mutableStateOf<List<com.noop.core.CoreFoodNotes.Idea>>(emptyList()) }
    var loggingIdea by remember { mutableStateOf(false) }
    // What is planned for the rest of today and whether there is room to plan (core `mealPlan.card`).
    val planPage = pageReady("mealPlan")
    var mealCard by remember { mutableStateOf<org.json.JSONObject?>(null) }
    var favouriteFoods by remember { mutableStateOf<List<CoreFood.Item>>(emptyList()) }
    var favouriteMotifs by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var lastGrams by remember { mutableStateOf<Map<String, Double?>>(emptyMap()) }
    var favouritePick by remember { mutableStateOf<CoreFood.Item?>(null) }
    var buildingMeal by remember { mutableStateOf<com.noop.core.CoreFoodNotes.Meal?>(null) }
    var keepingIds by remember { mutableStateOf<List<String>?>(null) }
    var copyingMeal by remember { mutableStateOf<CoreFood.Meal?>(null) }
    // Pot names for the portion rows, and the meal whose foods become a pot (plan "Topf aus Zutaten").
    var potNames by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var makingPot by remember { mutableStateOf<CoreFood.Meal?>(null) }
    var makingRecipe by remember { mutableStateOf<CoreFood.Meal?>(null) }
    // The database of foods could not be prepared: own foods and quick entries still work, and the page says so.
    var catalogFailed by remember { mutableStateOf(false) }
    // Single plates from a food block, one dish under a hidden recipe until the wearer keeps one (core `FoodPot.keepDish`).
    var hiddenDishes by remember { mutableStateOf<Set<String>>(emptySet()) }
    var keepingDish by remember { mutableStateOf<List<CoreFood.Entry>?>(null) }
    // Read on every pass, so a change in the food settings shows when they close.
    val mealPictures = com.noop.ui.NoopPrefs.of(context).getBoolean(MEAL_PICTURES, true)
    var invited by remember { mutableStateOf(FoodReminders.invited(context) || FoodReminders.on(context, FoodReminders.MORNING)) }
    val view = androidx.compose.ui.platform.LocalView.current

    LaunchedEffect(Unit) {
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            catalogFailed = !CoreFood.prepare()
            FoodHealthConnect.importDays(context)
            val plan = CoreEnergyPlan.plan(context, dismissedTrainingWorkouts(context))
            energyPlan = plan
            burnedByDay = ForgeTabCache.put("food.burnedByDay", plan?.burnedByDay) ?: emptyMap()
            planInputs = planInputs(plan)
            planRead = true
            // The plan moves to the strap's current energy model once its history is recomputed (iOS
            // `adoptBurnModel`): Forge's old adjustments start from zero and the page says once what changed.
            CoreDietPlan.load(context)?.let { current ->
                CoreDietPlan.adoptBurnModel(context, current, plan?.everydayMeanKcal)?.let { adopted ->
                    CoreDietPlan.save(context, adopted); dietPlan = adopted
                }
            }
            // Once a day: the weekly look at the plan. Simple mode with Forge steering applies the change (with undo).
            CoreDietPlan.load(context)?.let { current ->
                val today = logicalDayNow().toString()
                if (current.lastAdjustedDay != today) {
                    val outcome = CoreDietPlan.weekly(current, dietPerson(context), planInputs.first, planInputs.second,
                                                      CoreEnergyPlan.scaleCorrection(context))
                    planWeek = outcome
                    if (outcome != null && outcome.hold == null && current.mode == "simple" && current.steering == "coached") {
                        val next = current.copy(adjustmentKcal = current.adjustmentKcal + outcome.changeKcal, lastAdjustedDay = today)
                        CoreDietPlan.save(context, next); dietPlan = next; planWeekApplied = true
                    }
                }
            }
        }
    }
    LaunchedEffect(day, dietPlan, planInputs) {
        planResolved = dietPlan?.let { p ->
            withContext(Dispatchers.IO) { CoreDietPlan.resolve(p, dietPerson(context), planInputs.first, planInputs.second, day.toString()) }
        }
    }
    LaunchedEffect(day, dietPlan, planInputs, burnedByDay, revision) {
        planDay = dietPlan?.let { p ->
            withContext(Dispatchers.IO) {
                CoreDietPlan.day(p, dietPerson(context), planInputs.first, planInputs.second, burnedByDay, day.toString(),
                                 dismissedTrainingWorkouts(context))
            }
        }
    }
    LaunchedEffect(day, dietPlan, planInputs, burnedByDay, energyPlan, planRead, revision) {
        val shown = day
        val asked = planRead
        goals = ForgeTabCache.put("food.goals.$shown", withContext(Dispatchers.IO) {
            CoreDietPlan.dayGoal(context, dietPlan, dietPerson(context), planInputs.first, planInputs.second,
                                 burnedByDay, shown.toString(), dismissedTrainingWorkouts(context), energyPlan)
        })
        if (asked) goalRead = true
    }
    // This week's suggestions (iOS `DietAdviceCard`), from the shared core over the same reads as the plan's day.
    LaunchedEffect(dietPlan, planInputs, burnedByDay, revision) {
        advice = dietPlan?.let { p ->
            withContext(Dispatchers.IO) {
                CoreDietPlan.advice(context, p, dietPerson(context), planInputs.first, planInputs.second, burnedByDay,
                                    dismissedTrainingWorkouts(context))
            }
        }
    }
    LaunchedEffect(dietPlan, planInputs, burnedByDay, revision, showPlan) {
        planChange = dietPlan?.let { p ->
            withContext(Dispatchers.IO) {
                CoreDietPlan.pendingChange(p, dietPerson(context), planInputs.first, planInputs.second, burnedByDay,
                                           dismissedTrainingWorkouts(context))
            }
        }
    }
    LaunchedEffect(week, dietPlan, planInputs, burnedByDay, energyPlan, revision) {
        val days = week?.days?.map { it.day } ?: return@LaunchedEffect
        weekGoals = withContext(Dispatchers.IO) {
            days.mapNotNull { d ->
                CoreDietPlan.dayGoal(context, dietPlan, dietPerson(context), planInputs.first, planInputs.second,
                                     burnedByDay, d, dismissedTrainingWorkouts(context), energyPlan)?.let { d to it }
            }.toMap()
        }
    }
    LaunchedEffect(day, revision, goal, hiddenEntries) {
        // The figures first, kept for the next visit; the meal names, the hidden dishes and the nutrients after them,
        // read side by side so none waits on another.
        summary = withContext(Dispatchers.IO) { CoreFood.day(day.toString(), hiddenEntries) }
            .also { ForgeTabCache.put("food.summary.$day", it) }
        val namesRead = async(Dispatchers.IO) { com.noop.core.CoreFoodBlock.dishNames() }
        val dishesRead = async(Dispatchers.IO) { com.noop.core.CoreFoodBlock.hiddenDishIds() }
        val nutrientsRead = async(Dispatchers.IO) {
            val profile = com.noop.ui.ProfileStore.from(context)
            CoreFood.nutrients(day.toString(), profile.sex, profile.age, profile.weightKg, profile.heightCm, goal,
                               targets = foodNutrientTargets(context))
        }
        val dayNutrientsRead = async(Dispatchers.IO) {
            val profile = com.noop.ui.ProfileStore.from(context)
            CoreFood.nutrients(day.toString(), profile.sex, profile.age, profile.weightKg, profile.heightCm, goal, span = "day",
                               targets = foodNutrientTargets(context))
        }
        potNames = namesRead.await()
        hiddenDishes = dishesRead.await()
        // Today's eating for the Nutrition widget, as the iPhone's food model publishes it (2026-11-28).
        summary?.let { s ->
            withContext(Dispatchers.IO) {
                com.noop.widget.DayWidgets.publishFood(context, day.toString(), s.totals, goals?.kcal, goals?.proteinG,
                                                      goals?.carbsG, goals?.fatG)
            }
        }
        nutrients = nutrientsRead.await()
        dayNutrients = dayNutrientsRead.await()
        withContext(Dispatchers.IO) {
            val profile = com.noop.ui.ProfileStore.from(context)
            val today = logicalDayNow()
            week = ForgeTabCache.put("food.week.$day", CoreFood.week(day.toString(), today.toString(), false, profile.sex))
            quality = com.noop.core.CoreFoodNotes.quality(day.toString(), today.toString(), profile.sex, profile.age, profile.weightKg,
                                                          profile.heightCm, dietPlan?.form, goals?.kcal, goals?.proteinG,
                                                          CoreEnergyPlan.formulaLog(context), CoreEnergyPlan.measuredBasal(context))
            keptMeals = com.noop.core.CoreFoodNotes.meals()
            favouriteFoods = CoreFood.favourites()
            favouriteMotifs = com.noop.core.CoreFoodNotes.motifs(favouriteFoods)
            lastGrams = CoreFood.recents().associate { it.first.id to it.second }
            FoodReminders.schedule(context)
            habit = if (day == today && !foodHabitDismissed(context, today.toString())) CoreFood.habit(today.toString(), System.currentTimeMillis() / 1000) else null
            // The evening sentence from 18:00 on today, any time for a past day (iOS `FoodDaySentence.fromHour`).
            sentence = if (day != today || java.time.LocalTime.now().hour >= 18)
                CoreFood.sentence(day.toString(), goals?.proteinG, profile.sex, profile.age, profile.weightKg, profile.heightCm, goal,
                                  targets = foodNutrientTargets(context), plan = dietPlan?.json())
            else CoreFood.Sentence()
        }
    }
    LaunchedEffect(day, revision) {
        val shown = day.toString()
        val takenRead = async(Dispatchers.IO) { com.noop.core.CoreFoodAhead.supplements(shown) }
        planned = withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.plan(shown) }
        supplements = takenRead.await()
    }
    // The wearer's own dishes that fit what today still leaves (iOS `ForgeFoodModel.ideas`).
    LaunchedEffect(day, summary, goals) {
        val s = summary
        val g = goals
        ideas = if (s == null || g == null || day != logicalDayNow()) emptyList() else withContext(Dispatchers.IO) {
            com.noop.core.CoreFoodNotes.ideas(day.toString(), g.kcal - (s.totals["energy_kcal"] ?: 0.0),
                                              g.proteinG?.let { it - (s.totals["protein_g"] ?: 0.0) })
        }
    }
    // Again when the page comes back from the plan, which moves nothing in the food log.
    LaunchedEffect(day, summary, goals, planPage, more.stack.isEmpty()) {
        mealCard = if (!planPage || summary == null || day != logicalDayNow()) null
                   else CoreMealPlan.card(context, day.toString(), goal, summary?.totals?.get("energy_kcal") ?: 0.0).json
    }
    // A light tick when the day changes, not when the page opens.
    var shownOnce by remember { mutableStateOf(false) }
    LaunchedEffect(day) {
        if (shownOnce) ForgeHaptic.SELECTION.play(view)
        shownOnce = true
    }
    // Foods kept before the coach classified products count once it has, a few per visit, as iOS's
    // `classifyKeptFoods` (owner, 2026-11-28: many foods counted as nothing in the score).
    LaunchedEffect(Unit) {
        if (!com.noop.ui.NoopPrefs.coachEnabled(context)) return@LaunchedEffect
        withContext(Dispatchers.IO) {
            CoreRead.open(context)
            CoreFood.coachClassifyKept()
        }
    }

    // A badge earned since the page last celebrated one; a log from before badges existed is taken as seen.
    LaunchedEffect(quality?.earned) {
        val earned = quality?.earned ?: return@LaunchedEffect
        val seen = FoodReminders.seenBadges(context)
        if (seen == null) { FoodReminders.markSeen(context, earned.map { it.key }); return@LaunchedEffect }
        celebrating = earned.lastOrNull { it.key !in seen }?.key
    }
    celebrating?.let { key ->
        FoodBadgeCelebration(key) { celebrating = null; FoodReminders.markSeen(context, quality?.earned?.map { it.key } ?: emptyList()) }
    }
    val q = quality
    if (showScore && q != null) {
        BackHandler { showScore = false }
        ForgeFoodNotePage(q, male = com.noop.ui.ProfileStore.from(context).sex.lowercase() == "male", onBack = { showScore = false })
        return
    }
    if (showBadges && q != null) {
        BackHandler { showBadges = false }
        ForgeFoodBadgesPage(q, onBack = { showBadges = false })
        return
    }
    buildingMeal?.let { meal ->
        val close: () -> Unit = { buildingMeal = null }
        BackHandler(onBack = close)
        ForgeMealBuilderPage(meal, meal.name, onBack = close, onSaved = close)
        return
    }
    favouritePick?.let { item ->
        FoodPortionDialog(item, lastGrams[item.id], onDismiss = { favouritePick = null }) { line ->
            favouritePick = null
            scope.launch {
                val at = if (day == logicalDayNow()) Instant.now().epochSecond
                         else day.atTime(LocalTime.NOON).atZone(ZoneId.systemDefault()).toEpochSecond()
                withContext(Dispatchers.IO) { FoodHealthConnect.wrote(context, CoreFood.logCart(listOf(line), at, null).entries) }
            }
        }
    }
    makingPot?.let { meal ->
        FoodMakePotDialog(meal.entries.filter { it.portionId == null }, onDismiss = { makingPot = null }, onDone = { makingPot = null })
    }
    makingRecipe?.let { meal ->
        FoodMakePotDialog(meal.entries.filter { it.grams != null }, asRecipe = true, onDismiss = { makingRecipe = null },
                          onDone = { makingRecipe = null })
    }
    keepingDish?.let { dish ->
        FoodMakePotDialog(dish, keepDish = true, initialName = dish.first().recipeId?.let { potNames[it] } ?: "",
                          onDismiss = { keepingDish = null }, onDone = { keepingDish = null })
    }
    if (addingSupplement || editingSupplement != null) {
        val close: () -> Unit = { addingSupplement = false; editingSupplement = null }
        ForgeFoodSupplementPage(editingSupplement, onBack = close, onSaved = { close() })
        return
    }
    changingPlanned?.let { item ->
        FoodPlannedAmountDialog(item, onDismiss = { changingPlanned = null }) { grams ->
            changingPlanned = null
            scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.change(item.id, day.toString(), grams) } }
        }
    }
    planningMeal?.let { meal ->
        FoodPlanDialog(meal.kind, onDismiss = { planningMeal = null }) { target, kind ->
            planningMeal = null
            scope.launch {
                withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.planEntries(meal.entries.map { it.id }, target.toString(), kind) }
            }
        }
    }
    copyingMeal?.let { meal ->
        FoodCopyDialog(day, onDismiss = { copyingMeal = null }, onCopy = { days ->
            copyingMeal = null
            scope.launch {
                withContext(Dispatchers.IO) { FoodHealthConnect.wrote(context, CoreFood.copy(meal.entries.map { it.id }, days)) }
            }
        })
    }
    keepingIds?.let { ids ->
        var name by remember(ids) { mutableStateOf(mealNameText(context, summary?.meals?.firstOrNull { m -> m.entries.any { it.id in ids } }?.kind ?: "snack")) }
        AlertDialog(onDismissRequest = { keepingIds = null }, title = { Text(stringResource(R.string.food_keep_as_favourite)) },
            text = {
                Column {
                    Text(stringResource(R.string.food_keep_message), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    OutlinedTextField(name, { name = it }, singleLine = true, label = { Text(stringResource(R.string.food_name)) })
                }
            },
            confirmButton = { TextButton(onClick = {
                scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.saveFromEntries(name, ids) }; keepingIds = null }
            }) { Text(stringResource(R.string.food_keep)) } },
            dismissButton = { TextButton(onClick = { keepingIds = null }) { Text(stringResource(R.string.food_cancel)) } })
    }
    if (planning) {
        BackHandler { planning = false }
        ForgeDietPlanner(dietPlan, planInputs.first, planInputs.second, onClose = { planning = false }) { saved ->
            dietPlan = saved; planWeek = null; planning = false
        }
        return
    }
    val currentPlan = dietPlan
    if (showPlan && currentPlan != null && proteinFoods) {
        advice?.let { a -> ForgeDietProteinPage(a, onBack = { proteinFoods = false }); return }
    }
    if (showPlan && currentPlan != null) {
        // Keeping the plan's goal failed; the plan still runs (as iOS's alert in `DietPlanView`).
        if (keepFailed) androidx.compose.material3.AlertDialog(onDismissRequest = { keepFailed = false },
            title = { Text(stringResource(R.string.diet_keep_failed)) },
            text = { Text(stringResource(R.string.diet_keep_failed_note)) },
            confirmButton = { TextButton(onClick = { keepFailed = false }) { Text(stringResource(android.R.string.ok)) } })
        val selectTab = LocalForgeTabSelect.current
        val opening = stringResource(R.string.diet_coach_opening)
        ForgeDietPlanPage(currentPlan, planResolved, planWeek, planWeekApplied, planDay = planDay, advice = advice,
            change = planChange,
            onChangeApply = { next ->
                CoreDietPlan.save(context, next); dietPlan = next; planChange = null
                scope.launch(Dispatchers.IO) { CoreDietPlan.dismissChange() }
                settingsRevision++
            },
            onChangeDismiss = { planChange = null; scope.launch(Dispatchers.IO) { CoreDietPlan.dismissChange() } },
            onAskCoach = if (com.noop.ui.BottomBarStyleStore.coachEnabled) { {
                scope.launch {
                    val prompt = withContext(Dispatchers.IO) {
                        CoreDietPlan.coachAsk(currentPlan, dietPerson(context), planInputs.first, planInputs.second, burnedByDay,
                                              dismissedTrainingWorkouts(context), opening, planWeek,
                                              advice?.suggestions?.map { it.kind } ?: emptyList())
                    } ?: opening
                    com.noop.ui.CoachHandoff.pendingPrompt = prompt; showPlan = false; selectTab(ForgeTab.Coach)
                }
            } } else null,
            onAdvice = { a ->
                when (a.action) {
                    "showProteinFoods" -> proteinFoods = true
                    "openWeight" -> onOpenBody()
                    "openLog" -> { showPlan = false; adding = true }
                    else -> scope.launch {
                        val next = withContext(Dispatchers.IO) { CoreDietPlan.applyAdvice(currentPlan, a) }
                        if (next != null) {
                            CoreDietPlan.save(context, next); dietPlan = next
                            advice?.let { r -> CoreDietPlan.dismissAdvice(context, r.week, a.kind) }
                            settingsRevision++
                        }
                    }
                }
            },
            onAdviceDismiss = { a -> advice?.let { r ->
                CoreDietPlan.dismissAdvice(context, r.week, a.kind)
                advice = r.copy(suggestions = r.suggestions.filter { it.kind != a.kind })
            } },
            onBack = { showPlan = false }, onEdit = { planning = true },
            onEnd = { keepGoal ->
                // Keeping the goal: the plan's average day becomes the fixed goal and split (`FoodGoalAuthority.takeover`).
                // Nothing is written and the plan keeps running when that fails. Otherwise the goals from before the
                // plan act again, as they were.
                val resolved = planResolved
                scope.launch {
                    val kept = !keepGoal || withContext(Dispatchers.IO) {
                        val take = resolved?.let(CoreDietPlan::takeover) ?: return@withContext false
                        if (!CoreFood.setCalorieGoal(take.kcal)) return@withContext false
                        com.noop.ui.NoopPrefs.of(context).edit().putFloat("food.goal.kcal", take.kcal.toFloat())
                            .putFloat("food.goal.proteinPercent", take.proteinPercent.toFloat())
                            .putFloat("food.goal.carbsPercent", take.carbsPercent.toFloat())
                            .putFloat("food.goal.fatPercent", take.fatPercent.toFloat()).apply()
                        true
                    }
                    if (!kept) { keepFailed = true; return@launch }
                    CoreDietPlan.save(context, null); dietPlan = null; planResolved = null; showPlan = false
                    settingsRevision++
                }
            },
            onPlanChange = { CoreDietPlan.save(context, it); dietPlan = it },
            onWeekAccept = { planWeek?.let { w ->
                val next = currentPlan.copy(adjustmentKcal = currentPlan.adjustmentKcal + w.changeKcal, lastAdjustedDay = logicalDayNow().toString())
                CoreDietPlan.save(context, next); dietPlan = next; planWeekApplied = true } },
            onWeekDecline = { planWeek?.let { w ->
                val back = if (planWeekApplied) currentPlan.adjustmentKcal - w.changeKcal else currentPlan.adjustmentKcal
                val next = currentPlan.copy(adjustmentKcal = back, lastAdjustedDay = logicalDayNow().toString())
                CoreDietPlan.save(context, next); dietPlan = next; planWeek = null; planWeekApplied = false } })
        return
    }
    if (showNutrients && nutrients != null && dayNutrients != null) {
        BackHandler { showNutrients = false }
        ForgeFoodNutrientsPage(nutrients!!, dayNutrients!!, goal, pinned, onPin = { key -> pinned = toggleFoodPin(context, key) },
                               onTargets = { settingsRevision++ }, onBack = { showNutrients = false })
        return
    }
    // A changed setting (the fixed goal, the split) changes the day's goal, which the core resolves: the
    // revision is what re-asks it.
    fun reloadGoals() { settingsRevision++ }
    // Every delete on the page goes through the undo bar: hidden at once, written when the bar goes (iOS
    // `ForgeFoodModel.deleteWithUndo`). A pot portion goes whole; the core hides it so.
    fun deleteWithUndo(entries: List<CoreFood.Entry>, label: String, wholeMeal: Boolean) {
        if (entries.isEmpty()) return
        val ids = entries.map { it.id }.toSet()
        hiddenEntries = hiddenEntries + ids
        undo.offer(context.getString(R.string.forge_b_deleted, label),
                   failure = context.getString(if (wholeMeal) R.string.forge_b_not_deleted_meal else R.string.forge_b_not_deleted_entry),
                   undo = { hiddenEntries = hiddenEntries - ids },
                   commit = {
                       val removed = withContext(Dispatchers.IO) {
                           CoreFood.delete(ids.toList()).also { FoodHealthConnect.removed(context, it) }
                       }
                       hiddenEntries = hiddenEntries - ids
                       removed.isNotEmpty()
                   })
    }
    if (setup) {
        val close = {
            markFoodSetupDone(context); setup = false; reloadGoals()
            if (addAfterSetup) { addAfterSetup = false; adding = true }
        }
        BackHandler(onBack = close)
        ForgeFoodSetupPage(onDone = close)
        return
    }
    if (adding) {
        BackHandler { adding = false; addSlot = null }
        androidx.compose.runtime.CompositionLocalProvider(LocalFoodSuits provides planDay?.often.orEmpty().toSet()) {
        ForgeFoodAddPage(day = day, slot = addSlot, onBack = { adding = false; addSlot = null }, goalKcal = goal,
                         onSetup = { adding = false; addAfterSetup = true; setup = true },
                         dayKcal = summary?.totals?.get("energy_kcal") ?: 0.0, losing = dietPlan?.goal == "lose")
        }
        return
    }
    editing?.let { entry ->
        FoodEntryDialog(entry, onDismiss = { editing = null }, onSave = { grams, at, meal, changeMeal ->
            scope.launch {
                withContext(Dispatchers.IO) {
                    CoreFood.edit(entry.id, grams, at, meal, changeMeal)?.let { (next, old) ->
                        FoodHealthConnect.replaced(context, old, next)
                    }
                }
                editing = null
            }
        }, onDelete = {
            editing = null
            deleteWithUndo(listOf(entry), foodUndoName(entry), wholeMeal = false)
        }, onCorrected = { editing = null })
    }

    // The page's settings slide in over it, so it is still there underneath and at its own place after.
    if (settings) FoodDataSheet(onDismiss = { settings = false; reloadGoals() }, onSetup = { settings = false; setup = true })

    // The Food page's picture (iOS `FoodHeroPicture`): a dark still life behind the title, fading out above the plate.
    // It scrolls with the page, as on iOS, instead of staying behind the cards that scroll over it.
    // Each view keeps its own place.
    val dayScroll = androidx.compose.foundation.lazy.rememberLazyListState()
    val historyScroll = androidx.compose.foundation.lazy.rememberLazyListState()
    val pageScroll = if (history) historyScroll else dayScroll
    val addTo: (CoreFood.Slot?) -> Unit = { slot -> addSlot = slot; adding = true }
    val statusBar = WindowInsets.statusBars.asPaddingValues().calculateTopPadding()
    val ground = Forge.colors.canvas
    Box(Modifier.fillMaxSize()) {
        // drawable-night holds the night photo, drawable the daylight one, so it never sits as a dark block on light.
        // Picked by the theme's appearance, not the system's (iOS resolves `foodHero` by the forced scheme): a dark
        // theme on a light phone drew the bright daylight photo behind the white title. Calmer than the photo itself,
        // as iOS's `FoodHeroPicture` (saturation 0.7).
        if (!ForgePlace.isActive) androidx.compose.foundation.Image(themedPainterResource(R.drawable.food_hero, Forge.colors.dark), contentDescription = null,
            contentScale = androidx.compose.ui.layout.ContentScale.Crop, alignment = Alignment.TopEnd,
            colorFilter = remember {
                androidx.compose.ui.graphics.ColorFilter.colorMatrix(
                    androidx.compose.ui.graphics.ColorMatrix().apply { setToSaturation(FOOD_HERO_SATURATION) })
            },
            // Short enough to fade out before the compact plate, which must stay readable on the light canvas.
            // The picture runs on under the status bar, as iOS's does: the shell pads the page below it, so the
            // picture reaches up by that much and is that much taller.
            modifier = Modifier.fillMaxWidth().offset(y = -statusBar).height(270.dp + statusBar)
                // Read in the layer phase, so scrolling moves the picture without recomposing the page.
                .graphicsLayer {
                    compositingStrategy = androidx.compose.ui.graphics.CompositingStrategy.Offscreen
                    // Past the top item the picture has long faded out; it stays out of sight.
                    translationY = if (pageScroll.firstVisibleItemIndex == 0) -pageScroll.firstVisibleItemScrollOffset.toFloat()
                                   else -size.height
                }
                .drawWithContent {
                    drawContent()
                    // The page's own ground laid over the top, so the title and the buttons stand on it, not on the food.
                    drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(0f to ground.copy(alpha = 0.62f), 0.55f to ground.copy(alpha = 0.3f),
                                                                                 1f to ground.copy(alpha = 0.3f)))
                    drawRect(androidx.compose.ui.graphics.Brush.verticalGradient(
                        0f to androidx.compose.ui.graphics.Color.Black, 0.4f to androidx.compose.ui.graphics.Color.Black,  // theme-ok: alpha mask, not a drawn colour
                        0.7f to androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.35f), 0.92f to androidx.compose.ui.graphics.Color.Transparent),  // theme-ok: alpha mask, not a drawn colour
                        blendMode = androidx.compose.ui.graphics.BlendMode.DstIn)
                })
        val fastingInUse = fasted && day == logicalDayNow()
        val shownDay = day.toString()
        fun changeSupplements(change: suspend () -> Unit) {
            scope.launch {
                withContext(Dispatchers.IO) { change() }
                ForgeHaptic.SELECTION.play(view)
            }
        }
        // The fasting timer (Forge wave 2, as iOS): a plain clock, started and ended here or from Log.
        // The rest of today, as iOS `restOfTodaySection`: the wearer's own dishes that still fit, and the way to the meal plan.
        // Once something is planned it stands on the page itself.
        val restCard = mealCard?.takeIf { planPage && day == logicalDayNow() && it.optBoolean("shown") }
        val mealsPlanned = (restCard?.optJSONArray("planned")?.length() ?: 0) > 0
        val restOfTodaySection: @Composable () -> Unit = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                FoodSectionHeader(StudioText.t("The rest of today"))
                FoodRestOfTodayCard(ideas, restCard, onOpenPlan = { more.push(MoreRoute.Dest(MoreDest.MealPlan)) }) { idea ->
                    // The page reads again after each one, so a quick second press would log it twice.
                    if (!loggingIdea) scope.launch {
                        loggingIdea = true
                        val at = Instant.now().epochSecond
                        withContext(Dispatchers.IO) {
                            FoodHealthConnect.wrote(context, if (idea.kind == "pot")
                                com.noop.core.CoreFoodBlock.logPortion(idea.sourceId, idea.servings, at, null)
                            else com.noop.core.CoreFoodNotes.log(idea.sourceId, at))
                        }
                        ForgeHaptic.SUCCESS.play(view)
                        loggingIdea = false
                    }
                }
            }
        }
        val fastingSection: @Composable () -> Unit = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                FoodSectionHeader(stringResource(R.string.w23_fasting))
                FoodFastingCard(undo, revision)
            }
        }
        val supplementsSection: @Composable () -> Unit = {
            Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                FoodSectionHeader(StudioText.t("Supplements"))
                FoodSupplementsCard(supplements.rows, supplements.offersAll, onTakeAll = {
                    changeSupplements { FoodHealthConnect.tookSupplements(context) { com.noop.core.CoreFoodAhead.takeAll(shownDay) } }
                }, onToggle = { row ->
                    changeSupplements {
                        if (row.doses > 0) FoodHealthConnect.tookSupplementsBack(context) { com.noop.core.CoreFoodAhead.untake(row.id, shownDay) }
                        else FoodHealthConnect.tookSupplements(context) { com.noop.core.CoreFoodAhead.take(row.id, shownDay, onlyFirst = true) }
                    }
                }, onAnother = { row ->
                    changeSupplements {
                        FoodHealthConnect.tookSupplements(context) { com.noop.core.CoreFoodAhead.take(row.id, shownDay, onlyFirst = false) }
                    }
                }, onEdit = { editingSupplement = it }, onDelete = { row ->
                    scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.deleteSupplement(row.id) } }
                }, onAdd = { addingSupplement = true })
            }
        }
        // Lazy (2026-12-19), as the iPhone's page: a scrolling Column composed every card at once, below the fold
        // included. The top item carries the header and the plate, taller than the picture, so the picture follows
        // the scroll exactly while it can be seen.
        LazyColumn(Modifier.fillMaxSize().statusBarsPadding()
                .padding(horizontal = ForgeMetrics.gutter).widthIn(max = ForgeMetrics.maxContentWidth)
                .navigationBarsPadding(),
            state = pageScroll, contentPadding = PaddingValues(bottom = ForgeMetrics.space4),
            verticalArrangement = Arrangement.spacedBy(ForgeMetrics.cardGapDetail(ForgeMetrics.gap))) {
            item(key = "top") {
                Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                    val foodButtons: @Composable () -> Unit = {
                        IconButton(onClick = { settings = true }) {
                            Icon(Icons.Rounded.Tune, stringResource(R.string.food_data_title), tint = Forge.sceneInk.text)
                        }
                    }
                    if (asTab) {
                        // The date as on every tab, while the day row below says "Today" or "Yesterday" (iOS `headerDate`).
                        val openSettings = LocalForgeOpenSettings.current ?: LocalForgeOpenMore.current
                        ForgeTabHeader(ForgeHeaderContent(stringResource(R.string.food_title), CoachPage("nutrition", day.toString()),
                                                          date = day.takeIf { it == logicalDayNow() || it == logicalDayNow().minusDays(1) },
                                                          onProfile = { openSettings?.invoke() }), viewModel)
                    } else {
                        // The day stands in the picker right below, not here too.
                        PageTitle(stringResource(R.string.food_title), onBack) { foodButtons() }
                    }
                    FoodDayJump(day) { day = it }
                    ForgeSegmented(listOf(stringResource(R.string.food_view_day), stringResource(R.string.food_view_history)),
                                   if (history) 1 else 0, Modifier.fillMaxWidth()) { history = it == 1 }
                    if (history) {
                        ForgePlaceDark()
                        week?.let { w ->
                            // The seven days up to the shown one, not Training's calendar week, as iOS (critique 2026-11-28).
                            FoodSectionHeader(stringResource(R.string.food_span_week))
                            FoodWeekStrip(w.days, day.toString(), goals, goalFor = { weekGoals[it] }) {
                                // A day tapped in the strip opens in the Day view.
                                day = LocalDate.parse(it); history = false
                            }
                        }
                    } else {
                        ForgePlaceRoom(130.dp)
                        FoodHero(day, summary?.totals ?: emptyMap(), goals, burnedByDay[day.toString()], goalPending = goals == null && !goalRead,
                                 onDay = { day = it })
                    }
                }
            }
            val s = summary
            if (history) {
                item(key = "history") {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        q?.let { FoodNoteCard(it, isToday = day == logicalDayNow()) { showScore = true } }
                        // A day with nothing logged has no nutrients to show (iOS, design review 2026-11-28): no column of zeros.
                        if (s != null && s.meals.isNotEmpty()) {
                            FoodSectionHeader(stringResource(R.string.food_nutrients)) { showNutrients = true }
                            FoodNutrientCard(dayNutrients, pinned) { showNutrients = true }
                        }
                        DietPlanLine(dietPlan, planResolved, planWeek) { if (dietPlan == null) planning = true else showPlan = true }
                        q?.let { FoodBadgesStrip(it) { showBadges = true } }
                        if (!invited && q?.day != null) {
                            FoodReminderInvite(onAccept = {
                                FoodReminders.markInvited(context); invited = true
                                FoodReminders.set(context, FoodReminders.MORNING, true); FoodReminders.set(context, FoodReminders.EVENING, true)
                            }, onDecline = { FoodReminders.markInvited(context); invited = true })
                        }
                    }
                }
            } else {
                item(key = "day.head") {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        planDay?.let { FoodPlanDayLines(it) }
                        if (!sentence.isEmpty) FoodSentence(sentence, dietPlan?.form)
                        q?.let { FoodNoteLine(it) { showScore = true } }
                        // Without a plan its invitation stands in History alone.
                        if (dietPlan != null) DietPlanLine(dietPlan, planResolved, planWeek) { if (dietPlan == null) planning = true else showPlan = true }
                        dietPlan?.let { p ->
                            DietBurnModelNote(p) {
                                val next = p.copy(burnModelNoteKcal = null)
                                CoreDietPlan.save(context, next); dietPlan = next
                            }
                        }
                        summary?.otherKcal?.let { kcal -> FoodOtherIntakeNote(kcal, summary?.otherSource ?: "") }
                    }
                }
                planned?.takeIf { it.meals.isNotEmpty() || (day == logicalDayNow() && it.ahead.isNotEmpty()) }?.let { plan ->
                    item(key = "day.planned") {
                        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                            FoodSectionHeader(StudioText.t("Planned"))
                            FoodPlannedCard(plan, s?.totals?.get("energy_kcal") ?: 0.0, showsAhead = day == logicalDayNow(), busy = eatingPlanned,
                                onEat = { items ->
                                    // The page reads again after each one, so a quick second press would find nothing left.
                                    if (!eatingPlanned) {
                                        eatingPlanned = true
                                        scope.launch {
                                            withContext(Dispatchers.IO) {
                                                FoodCartFollowUp.start(context, com.noop.core.CoreFoodAhead.eat(items.map { it.id }),
                                                                       fillGaps = FoodDataPrefs(context).estimateMissing)
                                            }
                                            ForgeHaptic.SUCCESS.play(view)
                                            eatingPlanned = false
                                        }
                                    }
                                }, onChange = { changingPlanned = it }, onRemove = { item ->
                                    scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.remove(listOf(item.id)) } }
                                }, onOpen = { day = it })
                        }
                    }
                }
                if (keptMeals.isNotEmpty() || favouriteFoods.isNotEmpty()) item(key = "day.favourites") {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        FoodSectionHeader(stringResource(R.string.food_favourites))
                        FoodFavouritesBar(keptMeals, favouriteFoods, favouriteMotifs, onLogMeal = { kept ->
                            scope.launch {
                                val at = if (day == logicalDayNow()) Instant.now().epochSecond
                                         else day.atTime(LocalTime.NOON).atZone(ZoneId.systemDefault()).toEpochSecond()
                                withContext(Dispatchers.IO) { FoodHealthConnect.wrote(context, com.noop.core.CoreFoodNotes.log(kept.id, at)) }
                                ForgeHaptic.SUCCESS.play(view)
                            }
                        }, onPickFood = { favouritePick = it }, onEditMeal = { buildingMeal = it }, onRemoveMeal = { kept ->
                            scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.delete(kept.id) } }
                        })
                    }
                }
                if (fastingInUse) item(key = "day.fasting") { fastingSection() }
                if (mealsPlanned) item(key = "day.rest") { restOfTodaySection() }
                item(key = "day.mealsHeader") {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        FoodSectionHeader(stringResource(R.string.food_meals))
                        habit?.let { h ->
                            FoodHabitCard(h, onAdd = {
                                scope.launch {
                                    withContext(Dispatchers.IO) { FoodHealthConnect.wrote(context, CoreFood.copy(h.entries.map { it.id }, listOf(day.toString()), withoutPhotos = true)) }
                                    ForgeHaptic.SUCCESS.play(view)
                                }
                            }, onDismiss = { dismissFoodHabit(context, day.toString()); habit = null })
                        }
                        if (s != null && s.meals.isEmpty()) {
                            Text((if (ahead) StudioText.t("Foods you add here are planned. On the day, one tap marks them as eaten.") else stringResource(R.string.food_empty_body)), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                        }
                    }
                }
                if (s != null) {
                    // Keyed on the meal, so a card's open menu or delete confirmation stays with its meal when a reload
                    // adds or removes one above it. An entry belongs to one meal, so its first entry names it.
                    items(s.meals, key = { "meal-${it.kind}-${it.start}-${it.entries.firstOrNull()?.id}" }) { meal ->
                        MealCard(meal, showPicture = mealPictures, onEdit = { editing = it },
                                 onKeep = { keepingIds = meal.entries.filter { it.grams != null }.map { it.id } },
                                 onPlan = { planningMeal = meal },
                                 onCopy = { copyingMeal = meal }, onAdd = { addTo(meal.slot) }, potNames = potNames,
                                 hiddenDishes = hiddenDishes, onKeepDish = { keepingDish = it },
                                 onMakePot = { makingPot = meal }, onMakeRecipe = { makingRecipe = meal }, onDelete = {
                            // A whole meal of several dishes was confirmed in the card first.
                            deleteWithUndo(meal.entries, mealNameText(context, meal.kind), wholeMeal = foodDishes(meal.entries).size > 1)
                        })
                    }
                    if (s.empty.isNotEmpty()) item(key = "day.empty") { FoodEmptyMealsCard(s.empty) { addTo(it) } }
                }
                if (!ahead && supplements.rows.isNotEmpty()) item(key = "day.supplements") { supplementsSection() }
                // The day's burn and drinking as two rows of one card, as iOS `FoodEnergyWaterCard` (unslop round 2026-12-19).
                if (day == logicalDayNow()) item(key = "day.energy") {
                    FoodEnergyWaterCard(viewModel, onEnergy = { more.push(MoreRoute.Dest(MoreDest.EnergyDay)) },
                                        onHydration = if (MoreDest.Hydration.shown(context)) {
                                            { more.push(MoreRoute.Dest(MoreDest.Hydration)) }
                                        } else null)
                }
                // What is not needed every day, behind one row (owner, 2026-12-27, as iOS `moreSection`). What is in use
                // stands on the page itself.
                val idleFasting = day == logicalDayNow() && !fastingInUse
                val firstSupplement = supplements.rows.isEmpty()
                val restInMore = !mealsPlanned && (ideas.isNotEmpty() || restCard != null)
                if (!ahead && (restInMore || idleFasting || firstSupplement)) {
                    item(key = "day.more") {
                        FoodMoreRow(moreOpen) {
                            moreOpen = !moreOpen
                            com.noop.ui.NoopPrefs.of(context).edit().putBoolean(FOOD_DAY_MORE, moreOpen).apply()
                        }
                    }
                    if (moreOpen && restInMore) item(key = "day.rest") { restOfTodaySection() }
                    if (moreOpen && idleFasting) item(key = "day.fastingIdle") { fastingSection() }
                    if (moreOpen && firstSupplement) item(key = "day.supplementsFirst") { supplementsSection() }
                }
                if (catalogFailed) item(key = "day.catalog") {
                    Text(StudioText.t("The food list could not be prepared. Your own foods and quick entries still work."),
                         style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
                item(key = "day.footer") {
                    Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.gap)) {
                        if (asTab || !FreeTab.shows(ForgeTab.Nutrition)) {
                            // "All in Nutrition" at the end of the page (navigation round 2026-12-17, as iOS): energy, water and the
                            // food data, each one tap. The food data left the header's sliders for this list.
                            ForgeAllInFooter(AllInTab.nutrition, mapOf("foodData" to { settings = true })) { more.push(MoreRoute.Dest(it)) }
                        }
                        // Room under the last row for the fixed button: its height, the gap under it and one above it, so
                        // the favourites on a short day scroll clear of it (unslop round 2026-12-18, as iOS's inset).
                        Spacer(Modifier.height(FOOD_ADD_BUTTON_HEIGHT + ForgeMetrics.space2 + ForgeMetrics.space3))
                    }
                }
            }
        }
        if (!history) FoodAddButton(Modifier.align(Alignment.BottomCenter)) { addTo(null) }
        // Above the add button, as iOS keeps the bar over its inset.
        ForgeUndoBarHost(undo, Modifier.align(Alignment.BottomCenter).padding(bottom = if (history) 0.dp else 64.dp))
    }
    MoreOverlay(more, viewModel, onOpenSettings = {})
}

/** An entry's amount as its row shows it: the portion's name, or the grams (iOS `FoodEntryRow.amount`). */
internal fun foodAmountText(entry: CoreFood.Entry): String? = entry.portionLabel ?: entry.grams?.let { "${gramsText(it)} g" }

/** The entry as the undo bar names it: the first part of its name and its amount, "Oats, 80 g" (iOS `undoName`). */
internal fun foodUndoName(entry: CoreFood.Entry): String {
    val name = entry.name.substringBefore(", ")
    return foodAmountText(entry)?.let { "$name, $it" } ?: name
}

/** The nutrients pinned to the Food page, the same key and default as iOS (`FoodTargets.Keys.pinned`). */
internal fun foodPinned(context: android.content.Context): List<String> =
    (com.noop.ui.NoopPrefs.of(context).getString("food.pinnedNutrients", "") ?: "").split(',').filter { it.isNotBlank() }
        .ifEmpty { listOf("fiber_g", "epa_g", "sat_fat_g", "salt_g") }.take(4)

internal fun toggleFoodPin(context: android.content.Context, key: String): List<String> {
    val list = foodPinned(context).toMutableList()
    if (!list.remove(key)) list.add(key)
    val next = list.takeLast(4)
    com.noop.ui.NoopPrefs.of(context).edit().putString("food.pinnedNutrients", next.joinToString(",")).apply()
    return next
}

internal fun kcalText(value: Double?): String =
    value?.let { NumberFormat.getIntegerInstance(Locale.getDefault()).format(it.roundToInt()) } ?: "–"

internal fun gramsText(value: Double?): String {
    val v = value ?: return "–"
    val f = NumberFormat.getNumberInstance(Locale.getDefault())
    f.maximumFractionDigits = if (v < 10) 1 else 0
    // No grouping: this text is also what the amount fields parse back ("1.200" would read as 1.2).
    f.isGroupingUsed = false
    return f.format(v)
}

@Composable
internal fun mealName(kind: String): String = stringResource(when (kind) {
    "breakfast" -> R.string.food_meal_breakfast
    "lunch" -> R.string.food_meal_lunch
    "dinner" -> R.string.food_meal_dinner
    else -> R.string.food_meal_snack
})

@Composable
private fun dayTitle(day: LocalDate): String = when (day) {
    logicalDayNow() -> stringResource(R.string.food_today)
    logicalDayNow().minusDays(1) -> stringResource(R.string.food_yesterday)
    else -> day.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.FULL).withLocale(Locale.getDefault()))
}

/** The shown day as iOS `FoodDayPicker`: the day before and after a tap away, the date itself opens a calendar, and a
 *  way back to today whenever another day is shown (owner, 2026-11-25). The plate no longer carries arrows of its own
 *  (design critique 2026-11-28). */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun FoodDayJump(day: LocalDate, onDay: (LocalDate) -> Unit) {
    var choosing by remember { mutableStateOf(false) }
    val colors = Forge.colors
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        IconButton(onClick = { onDay(day.minusDays(1)) }) {
            Icon(Icons.Rounded.ChevronLeft, stringResource(R.string.food_previous_day), tint = colors.nutritionInk)
        }
        Spacer(Modifier.weight(1f))
        Row(Modifier.heightIn(min = 44.dp).clickable(role = androidx.compose.ui.semantics.Role.Button,
                                                      onClickLabel = stringResource(R.string.food_choose_day)) { choosing = true },
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(dayTitle(day), style = Forge.type.headline, color = colors.text)
            Icon(Icons.Rounded.CalendarMonth, null, tint = colors.textSecondary, modifier = Modifier.size(16.dp))
        }
        if (day != logicalDayNow()) {
            Text(stringResource(R.string.food_today), style = Forge.type.subhead.copy(fontWeight = FontWeight.SemiBold),
                 color = colors.nutritionInk,
                 modifier = Modifier.clip(CircleShape).background(colors.nutritionAccent.copy(alpha = 0.35f))
                     .clickable(role = androidx.compose.ui.semantics.Role.Button) { onDay(logicalDayNow()) }
                     .padding(horizontal = 12.dp, vertical = 6.dp))
        }
        Spacer(Modifier.weight(1f))
        IconButton(onClick = { onDay(day.plusDays(1)) }) {
            Icon(Icons.Rounded.ChevronRight, stringResource(R.string.food_next_day), tint = colors.nutritionInk)
        }
    }
    if (choosing) {
        val state = androidx.compose.material3.rememberDatePickerState(
            initialSelectedDateMillis = day.toEpochDay() * 86_400_000,
            selectableDates = object : androidx.compose.material3.SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long) = utcTimeMillis / 86_400_000 <=
                    logicalDayNow().toEpochDay() + com.noop.core.CoreFoodAhead.DAYS_AHEAD
            })
        androidx.compose.material3.DatePickerDialog(onDismissRequest = { choosing = false }, confirmButton = {
            TextButton(onClick = {
                state.selectedDateMillis?.let { onDay(LocalDate.ofEpochDay(it / 86_400_000)) }
                choosing = false
            }) { Text(stringResource(com.noop.R.string.forge_library_ok)) }
        }, dismissButton = { TextButton(onClick = { choosing = false }) { Text(stringResource(R.string.food_cancel)) } }) {
            androidx.compose.material3.DatePicker(state)
        }
    }
}

/**
 * The day's food standing free in the scene, as iOS `FoodPlate`: one ring for the calories with what is left of the
 * goal in the middle, protein, carbohydrate and fat as three bars in the same tone, and the day's energy under them.
 */
@Composable
private fun FoodHero(day: LocalDate, totals: Map<String, Double>, goals: CoreFood.Goals?, burned: Double?,
                     goalPending: Boolean, onDay: (LocalDate) -> Unit) {
    val colors = Forge.colors
    val eaten = totals["energy_kcal"] ?: 0.0
    val goal = goals?.kcal
    val macros = listOf(
        PlateMacro(stringResource(R.string.food_protein), totals["protein_g"] ?: 0.0, goals?.proteinG),
        PlateMacro(stringResource(R.string.food_carbs), totals["carbs_g"] ?: 0.0, goals?.carbsG),
        PlateMacro(stringResource(R.string.food_fat), totals["fat_g"] ?: 0.0, goals?.fatG),
    )
    var showReason by remember { mutableStateOf(false) }
    Column(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space2), horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space5)) {
        // The day row above pages the days, as iOS: arrows here too made two pagers on one screen (critique
        // 2026-11-28). A swipe over the ring still turns the day.
        Box(Modifier.fillMaxWidth().pointerInput(day) {
                var dx = 0f
                detectHorizontalDragGestures(onDragEnd = {
                    if (abs(dx) > 60) onDay(if (dx < 0) day.plusDays(1) else day.minusDays(1))
                    dx = 0f
                }) { _, d -> dx += d }
            }, contentAlignment = Alignment.Center) {
            val fill = forgeAccentFill(colors.food)
            Canvas(Modifier.size(200.dp)) {
                val w = 10.dp.toPx()
                val topLeft = Offset(w / 2, w / 2)
                val box = androidx.compose.ui.geometry.Size(size.width - w, size.height - w)
                val share = goal?.let { eaten / max(1.0, it) } ?: 0.0
                drawArc(fill.copy(alpha = 0.2f), 0f, 360f, false, topLeft, box, style = Stroke(w))
                val sweep = (360 * min(1.0, max(0.0, share))).toFloat()
                if (sweep > 0) drawArc(fill, -90f, sweep, false, topLeft, box, style = Stroke(w, cap = StrokeCap.Round))
                // Past a full turn a second lap in a deeper shade, as iOS `GlowRing(overflow:)` draws it.
                val lap = (360 * min(1.0, max(0.0, share - 1))).toFloat()
                if (lap > 0) {
                    val deep = androidx.compose.ui.graphics.lerp(fill, androidx.compose.ui.graphics.Color.Black, 0.28f)  // theme-ok: data colour
                    drawArc(deep, -90f, lap, false, topLeft, box, style = Stroke(w, cap = StrokeCap.Round))
                }
            }
            // While the goal is still being read the figure waits: the page opened on "1,177 kcal eaten" and turned to
            // "1,044 kcal left" a moment later (photo round 2026-12-27).
            if (goalPending) FoodGoalLoading()
            else Column(Modifier.widthIn(max = 156.dp), horizontalAlignment = Alignment.CenterHorizontally) {
                val left = goal?.let { it - eaten }
                ForgeFigureText(kcalText(abs(left ?: eaten)),
                                forgeFigureStyle(48f),
                                if ((left ?: 0.0) < 0) colors.effort else colors.text)
                Text(stringResource(when {
                    left == null -> R.string.food_kcal_eaten_short
                    left >= 0 -> R.string.food_kcal_left_short
                    else -> R.string.food_kcal_over_short
                }), style = Forge.type.footnote, color = colors.textSecondary)
            }
        }
        // Three quiet bars in the calories' own tone. Large type gives each its own line instead of a cut word.
        if (androidx.compose.ui.platform.LocalDensity.current.fontScale > 1.3f) {
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
                macros.forEach { MacroBar(it, Modifier.fillMaxWidth()) }
            }
        } else {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space4)) {
                macros.forEach { MacroBar(it, Modifier.weight(1f)) }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(40.dp)) {
            EnergyFigure(stringResource(R.string.food_eaten_label), stringResource(R.string.food_kcal_value, kcalText(eaten)))
            if (goals != null) {
                EnergyFigure(stringResource(R.string.food_goal_label), stringResource(R.string.food_kcal_value, kcalText(goals.kcal)), info = true,
                             modifier = Modifier.clickable(role = Role.Button) { showReason = true }.heightIn(min = 48.dp))
            }
            // Today's burn stands in the Energy row below (`FoodEnergyWaterCard`), not twice.
            if (burned != null && day != logicalDayNow()) {
                EnergyFigure(stringResource(R.string.food_burned), stringResource(R.string.food_kcal_value, kcalText(burned)))
            }
        }
    }
    if (showReason && goals != null) {
        val usual = stringResource(if (goals.basis == "measured") R.string.food_goal_usual else R.string.food_goal_formula, kcalText(goals.burnKcal))
        val text = when {
            goals.basis == "plan" -> stringResource(R.string.diet_goal_from_plan)
            goals.basis == "fixed" -> stringResource(R.string.food_goal_fixed)
            goals.planDeltaKcal < 0 -> usual + " " + stringResource(R.string.food_goal_plan_off, kcalText(-goals.planDeltaKcal))
            goals.planDeltaKcal > 0 -> usual + " " + stringResource(R.string.food_goal_plan_adds, kcalText(goals.planDeltaKcal))
            else -> usual
        }
        AlertDialog(onDismissRequest = { showReason = false }, title = { Text(stringResource(R.string.food_goal_how)) },
                    text = { Text(text) },
                    confirmButton = { TextButton(onClick = { showReason = false }) { Text(stringResource(R.string.food_done)) } })
    }
}

/** The calories' figure and its line while the day's goal is read, spoken once as loading. */
@Composable
private fun FoodGoalLoading() {
    val loading = stringResource(R.string.forge_a_loading)
    Column(Modifier.clearAndSetSemantics { contentDescription = loading }, horizontalAlignment = Alignment.CenterHorizontally,
           verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space3)) {
        ForgeLoadingBar(120.dp, 36.dp)
        ForgeLoadingBar(64.dp, 12.dp)
    }
}

private data class PlateMacro(val name: String, val grams: Double, val goal: Double?)

/** One macronutrient: its name, "91 of 139 g" and how far that is, as a 6 dp bar (iOS `FoodMacroBar`). */
@Composable
private fun MacroBar(macro: PlateMacro, modifier: Modifier) {
    val colors = Forge.colors
    Column(modifier.semantics(mergeDescendants = true) {}, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(macro.name, style = Forge.type.caption, color = colors.textSecondary, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(gramsText(macro.grams), style = Forge.type.bodyNumber, color = colors.text, maxLines = 1, modifier = Modifier.alignByBaseline())
            Text(macro.goal?.let { stringResource(R.string.food_of_amount, gramsText(it) + " " + stringResource(R.string.food_grams_unit)) }
                     ?: stringResource(R.string.food_grams_unit),
                 style = Forge.type.caption, color = colors.textSecondary, maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline())
        }
        val fill = forgeAccentFill(colors.food)
        Box(Modifier.fillMaxWidth().height(6.dp).background(fill.copy(alpha = 0.2f), CircleShape)) {
            val share = macro.goal?.let { min(1.0, macro.grams / max(1.0, it)) } ?: 0.0
            if (share > 0) Box(Modifier.fillMaxWidth(share.toFloat()).fillMaxHeight().background(fill, CircleShape))
        }
    }
}

@Composable
private fun EnergyFigure(title: String, value: String, info: Boolean = false, modifier: Modifier = Modifier) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(title, style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (info) {
                Spacer(Modifier.width(4.dp))
                Icon(Icons.Rounded.Info, null, tint = Forge.colors.textSecondary, modifier = Modifier.size(14.dp))
            }
        }
        Text(value, style = Forge.type.bodyNumber, color = Forge.colors.text)
    }
}

/** A section's title standing in the scene above its card; with an action it opens the section's own page. */
@Composable
internal fun FoodSectionHeader(title: String, onOpen: (() -> Unit)? = null) {
    Row(Modifier.fillMaxWidth().padding(top = ForgeMetrics.space4)
            .then(if (onOpen != null) Modifier.clickable(role = Role.Button, onClick = onOpen) else Modifier),
        verticalAlignment = Alignment.CenterVertically) {
        ForgeSectionLabel(title, Forge.type.title2, Forge.sceneInk.text)
        if (onOpen != null) {
            Spacer(Modifier.width(6.dp))
            Icon(Icons.Rounded.ChevronRight, null, tint = Forge.sceneInk.secondary)
        }
    }
}

/** iOS's `FoodTargets.Keys.mealPictures`: whether each meal card carries its picture, on by default. */
internal const val MEAL_PICTURES = "food.mealPictures"

/** The day's meals with nothing logged yet, one slim row each with its own plus (iOS `FoodEmptyMealsCard`). */
@Composable
private fun FoodEmptyMealsCard(slots: List<CoreFood.Slot>, onAdd: (CoreFood.Slot) -> Unit) {
    ForgeCard(Modifier.fillMaxWidth(), contentPadding = 0.dp) {
        slots.forEachIndexed { index, slot ->
            if (index > 0) androidx.compose.material3.HorizontalDivider(color = Forge.colors.inset,
                modifier = Modifier.padding(horizontal = ForgeMetrics.cardPadding))
            Row(Modifier.fillMaxWidth().heightIn(min = 48.dp)
                    .clickable(role = Role.Button, onClickLabel = stringResource(R.string.food_add)) { onAdd(slot) }
                    .padding(horizontal = ForgeMetrics.cardPadding), verticalAlignment = Alignment.CenterVertically) {
                Text(mealName(slot.kind), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Icon(Icons.Rounded.Add, null, tint = Forge.colors.nutritionInk)
            }
        }
    }
}

@Composable
private fun MealCard(meal: CoreFood.Meal, showPicture: Boolean, onEdit: (CoreFood.Entry) -> Unit, onKeep: () -> Unit = {}, onCopy: () -> Unit,
                     onAdd: () -> Unit, onDelete: () -> Unit, potNames: Map<String, String> = emptyMap(), onMakePot: () -> Unit = {},
                     onMakeRecipe: () -> Unit = {},
                     hiddenDishes: Set<String> = emptySet(), onKeepDish: (List<CoreFood.Entry>) -> Unit = {}, onPlan: () -> Unit = {}) {
    var menu by remember { mutableStateOf(false) }
    // A whole meal of several dishes is confirmed before the undo bar (core `UndoDelete`, decision 7).
    var confirmingDelete by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()
    val dishCount = foodDishes(meal.entries).size
    if (confirmingDelete) {
        AlertDialog(onDismissRequest = { confirmingDelete = false },
            title = { Text(stringResource(R.string.forge_b_delete_meal_title, mealName(meal.kind))) },
            text = { Text(pluralStringResource(R.plurals.forge_b_delete_meal_body, dishCount, dishCount)) },
            confirmButton = {
                TextButton(onClick = { confirmingDelete = false; onDelete() }) {
                    Text(stringResource(R.string.food_delete_meal), color = ForgeTokens.Color.systemRed.resolve())
                }
            },
            dismissButton = { TextButton(onClick = { confirmingDelete = false }) { Text(stringResource(R.string.food_cancel)) } })
    }
    val time = Instant.ofEpochSecond(meal.start).atZone(ZoneId.systemDefault()).toLocalTime()
        .format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT).withLocale(Locale.getDefault()))
    ForgeCard(Modifier.fillMaxWidth()) {
        val photo = meal.photoId
        val motif = foodMotifDrawable(meal.motif)
        if (showPicture && (photo != null || motif != null)) {
            val frame = Modifier.fillMaxWidth().height(132.dp)
            if (photo != null) FoodPhotoPicture(photo, frame) else if (motif != null) FoodMotifPicture(motif, frame)
            Spacer(Modifier.height(ForgeMetrics.space3))
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(mealName(meal.kind), style = Forge.type.headline, color = Forge.colors.text)
            Spacer(Modifier.width(ForgeMetrics.space2))
            Text(time, style = Forge.type.footnote, color = Forge.colors.textSecondary, modifier = Modifier.weight(1f))
            Text(stringResource(R.string.forge_ed_kcal, kcalText(meal.totals["energy_kcal"])), style = Forge.type.body, color = Forge.colors.textSecondary)
            IconButton(onClick = onAdd) {
                Icon(Icons.Rounded.Add, stringResource(R.string.food_add) + ", " + mealName(meal.kind), tint = Forge.colors.nutritionInk)
            }
            Box {
                val actions = StudioText.t("Meal actions")
                TextButton(onClick = { menu = true }) {
                    Text("···", color = Forge.colors.textSecondary, modifier = Modifier.semantics { contentDescription = actions })
                }
                DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    if (meal.entries.any { it.grams != null }) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.food_keep_as_favourite)) }, onClick = { menu = false; onKeep() })
                    }
                    DropdownMenuItem(text = { Text(stringResource(R.string.food_copy_days)) }, onClick = { menu = false; onCopy() })
                    if (meal.entries.any { it.grams != null && it.per100g != null }) {
                        DropdownMenuItem(text = { Text(StudioText.t("Plan for another day")) }, onClick = { menu = false; onPlan() })
                    }
                    if (meal.entries.any { it.grams != null }) {
                        DropdownMenuItem(text = { Text(StudioText.t("Save as recipe")) }, onClick = { menu = false; onMakeRecipe() })
                    }
                    if (meal.entries.any { it.grams != null && it.portionId == null }) {
                        DropdownMenuItem(text = { Text(stringResource(R.string.food_pot_make)) }, onClick = { menu = false; onMakePot() })
                    }
                    DropdownMenuItem(text = { Text(stringResource(R.string.food_delete_meal)) }, onClick = {
                        menu = false
                        scope.launch {
                            if (CoreUndoDelete.needsConfirmation(CoreUndoDelete.MEAL, dishCount)) confirmingDelete = true else onDelete()
                        }
                    })
                }
            }
        }
        // A pot portion is one dish (N4): its pot's name, its ingredients folded under it.
        foodDishes(meal.entries).forEach { dish ->
            val entry = dish.first()
            if (entry.portionId != null) {
                FoodPortionRow(dish, entry.recipeId?.let { potNames[it] }, onEdit,
                               onKeep = if (entry.recipeId in hiddenDishes) ({ onKeepDish(dish) }) else null)
                return@forEach
            }
            Row(Modifier.fillMaxWidth().clickable(role = Role.Button, onClickLabel = StudioText.t("Edit amount, time or meal")) { onEdit(entry) }
                    .padding(vertical = ForgeMetrics.space2),
                verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    // A database name like "Vollmilch frisch, 3,5 % Fett" reads as its first part; the rest goes below.
                    val rest = entry.name.substringAfter(", ", "").ifEmpty { null }
                    Text(entry.name.substringBefore(", "), style = Forge.type.body, color = Forge.colors.text, maxLines = 2)
                    // An amount the coach read off a photo stays marked once it is saved (decision 7, 2026-12-17).
                    val amount = foodAmountText(entry)?.let {
                        if (entry.amountEstimated) stringResource(R.string.forge_b_amount_estimated, it) else it
                    }
                    val detail = listOfNotNull(rest, amount, entry.brand)
                    if (detail.isNotEmpty()) Text(detail.joinToString(" · "), style = Forge.type.footnote, color = Forge.colors.textSecondary,
                                                  maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
                }
                Text(stringResource(R.string.food_kcal_value, kcalText(entry.totals["energy_kcal"])), style = Forge.type.bodyNumber, color = Forge.colors.text)
            }
        }
    }
}

@Composable
private fun FoodEntryDialog(entry: CoreFood.Entry, onDismiss: () -> Unit, onSave: (Double?, Long?, String?, Boolean) -> Unit,
                            onDelete: () -> Unit, onCorrected: () -> Unit = onDismiss) {
    var grams by remember { mutableStateOf(entry.grams?.let { gramsText(it) } ?: "") }
    var meal by remember { mutableStateOf(entry.meal) }
    var at by remember { mutableStateOf(entry.loggedAt) }
    // The product this entry was logged from, the wearer's own copy first; null for a quick calorie figure (iOS
    // `FoodEntrySheet.loadProduct`).
    val product by androidx.compose.runtime.produceState<CoreFood.Item?>(null, entry.foodId) {
        value = entry.foodId?.let { id -> withContext(Dispatchers.IO) { CoreFood.itemById(id) } }
    }
    var correcting by remember { mutableStateOf(false) }
    product?.takeIf { correcting }?.let { item ->
        // A kept correction restated the log, so this dialog's figures are the old ones: it closes.
        FoodProductEditPage(item, onDismiss = { correcting = false }, onSaved = { correcting = false; onCorrected() })
    }
    ForgeEditorSheet(onDismissRequest = onDismiss, title = { Text(entry.name, maxLines = 2) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            if (entry.per100g != null) {
                // A drink is edited in millilitres; its label is where a logged entry keeps that (core `FoodLog.edited`).
                val drink = entry.portionLabel?.contains(Regex("""\d\s?ml\b""")) == true
                OutlinedTextField(grams, { grams = it }, Modifier.fillMaxWidth(),
                                  label = { Text(stringResource(if (drink) R.string.food_millilitres else R.string.food_grams)) },
                                  keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), singleLine = true)
                // Until the wearer types an amount of their own, the photo's estimate stays marked.
                if (entry.amountEstimated && grams == entry.grams?.let { gramsText(it) }) {
                    Text(StudioText.t("The amount is estimated from your photo. Change it if you know better."),
                         style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            }
            FoodTimeRow(at) { at = it }
            MealChooser(meal) { meal = it }
            // Every nutrient this entry knows, for the amount typed above.
            val g = grams.replace(',', '.').toDoubleOrNull()
            val totals = entry.per100g?.takeIf { g != null }?.mapValues { it.value * g!! / 100.0 } ?: entry.totals
            Text(stringResource(R.string.food_nutrients), style = Forge.type.headline, color = Forge.colors.text)
            (listOf("energy_kcal", "protein_g", "carbs_g", "fat_g") + foodNutrientGroups.flatMap { it.second }).distinct()
                .filter { totals[it] != null }.forEach { key ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        NutrientBadge(key)
                        Spacer(Modifier.width(ForgeMetrics.space2))
                        Text(if (key == "energy_kcal") stringResource(R.string.food_energy) else nutrientName(key),
                             style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        if (key in entry.estimated) {
                            Text(StudioText.t("estimated"), style = Forge.type.caption, color = Forge.colors.textSecondary)
                            Spacer(Modifier.width(ForgeMetrics.space2))
                        }
                        Text(nutrientAmount(totals.getValue(key), key), style = Forge.type.bodyNumber, color = Forge.colors.text)
                    }
                }
            Text(StudioText.t("For the amount above. Nutrients the source does not state are left out."),
                 style = Forge.type.caption, color = Forge.colors.textSecondary)
            product?.let { item ->
                FoodCorrectRow(stringResource(R.string.food_fix_open), null) { correcting = true }
                Text(foodSourceNote(item), style = Forge.type.caption, color = Forge.colors.textTertiary)
            }
            // At the end of the fields, away from the two words in the header.
            TextButton(onClick = onDelete, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.food_delete), color = Forge.colors.effort)
            }
        }
    }, confirmButton = {
        TextButton(onClick = { onSave(grams.replace(',', '.').toDoubleOrNull()?.takeIf { it > 0 }, at.takeIf { it != entry.loggedAt }, meal, meal != entry.meal) }) {
            Text(stringResource(R.string.food_save))
        }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

/** When an entry was eaten: the day and the time, each opening its own picker (iOS `DatePicker("Time")`). */
@Composable
private fun FoodTimeRow(at: Long, onChange: (Long) -> Unit) {
    val context = LocalContext.current
    val zone = ZoneId.systemDefault()
    val moment = Instant.ofEpochSecond(at).atZone(zone)
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(StudioText.t("Time"), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        TextButton(onClick = {
            android.app.DatePickerDialog(context, { _, y, m, d ->
                onChange(moment.with(LocalDate.of(y, m + 1, d)).toEpochSecond())
            }, moment.year, moment.monthValue - 1, moment.dayOfMonth).show()
        }) { Text(moment.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)), color = Forge.colors.accent) }
        TextButton(onClick = {
            android.app.TimePickerDialog(context, { _, h, min -> onChange(moment.withHour(h).withMinute(min).toEpochSecond()) },
                                         moment.hour, moment.minute, android.text.format.DateFormat.is24HourFormat(context)).show()
        }) { Text(moment.format(DateTimeFormatter.ofLocalizedTime(FormatStyle.SHORT)), color = Forge.colors.accent) }
    }
}

@Composable
internal fun MealChooser(meal: String?, onChange: (String?) -> Unit) {
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        (listOf<String?>(null) + listOf("breakfast", "lunch", "dinner", "snack")).forEach { kind ->
            val selected = kind == meal
            Text(if (kind == null) stringResource(R.string.food_by_time) else mealName(kind), style = Forge.type.footnote,
                 color = Forge.colors.text,
                 modifier = Modifier.background(if (selected) Forge.colors.food.copy(alpha = 0.24f) else Forge.colors.inset, RoundedCornerShape(50))
                     .clickable(role = Role.Button) { onChange(kind) }.padding(horizontal = 12.dp, vertical = 7.dp))
        }
    }
}

// MARK: - Adding

/** The add page: search, the three lists, scanner, quick entry, the coach, and a cart checked before saving. */
@Composable
private fun ForgeFoodAddPage(day: LocalDate, slot: CoreFood.Slot? = null, onBack: () -> Unit, goalKcal: Double? = null, dayKcal: Double = 0.0,
                             losing: Boolean = false, onSetup: () -> Unit = {}) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val prefs = remember { FoodDataPrefs(context) }
    var query by remember { mutableStateOf("") }
    // Kept meals and the pictures of the listed foods (owner, 2026-11-21).
    var meals by remember { mutableStateOf<List<com.noop.core.CoreFoodNotes.Meal>>(emptyList()) }
    var motifs by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var building by remember { mutableStateOf<com.noop.core.CoreFoodNotes.Meal?>(null) }
    var buildingNew by remember { mutableStateOf(false) }
    var naming by remember { mutableStateOf(false) }
    // The meal of the hour, from the core's one rule (`FoodLog.MealKind.around`), for a new meal's name.
    var hourKind by remember { mutableStateOf("snack") }
    var results by remember { mutableStateOf<List<CoreFood.Item>>(emptyList()) }
    // The query read as a meal ("2 Eier und 150 g Reis"), null while it is only a food name (iOS `FoodPhraseSection`).
    var phrase by remember { mutableStateOf<CoreFood.Phrase?>(null) }
    var online by remember { mutableStateOf<List<CoreFood.Item>>(emptyList()) }
    var onlineFailed by remember { mutableStateOf(false) }
    var recents by remember { mutableStateOf<List<Pair<CoreFood.Item, Double?>>>(emptyList()) }
    var favourites by remember { mutableStateOf<List<CoreFood.Item>>(emptyList()) }
    var mine by remember { mutableStateOf<List<CoreFood.Item>>(emptyList()) }
    val cart = remember { mutableStateListOf<CoreFood.CartLine>() }
    val portionContext = LocalContext.current
    val portionName: (String) -> String = { portionContext.getString(R.string.food_portion_one, it) }
    var portionFor by remember { mutableStateOf<CoreFood.Item?>(null) }
    var quick by remember { mutableStateOf(false) }
    var quickFailed by remember { mutableStateOf(false) }
    // Leaving with foods in the cart asks first (iOS `FoodAddSheet`, decision 7): a filled cart is not lost by one tap.
    var confirmingDiscard by remember { mutableStateOf(false) }
    val leave: () -> Unit = { if (cart.isEmpty()) onBack() else confirmingDiscard = true }
    var scanning by remember { mutableStateOf(false) }
    var describing by remember { mutableStateOf(false) }
    var meal by remember { mutableStateOf(slot?.mark) }
    var coachReads by remember { mutableStateOf(false) }
    var listRevision by remember { mutableIntStateOf(0) }
    // Food from a cooking chat and pots of meal prep (plan "Topf aus Zutaten"), as iOS's add sheet.
    var pots by remember { mutableStateOf<List<com.noop.core.CoreFoodBlock.Pot>>(emptyList()) }
    var blockText by remember { mutableStateOf<String?>(null) }
    var editingPot by remember { mutableStateOf<com.noop.core.CoreFoodBlock.Pot?>(null) }
    var weighingPot by remember { mutableStateOf<com.noop.core.CoreFoodBlock.Pot?>(null) }
    var recipeText by remember { mutableStateOf(false) }
    var productData by remember { mutableStateOf(false) }
    // What usually comes with the foods in the cart (core `FoodCompanions`).
    var companions by remember { mutableStateOf<List<com.noop.core.CoreFoodMore.Companion>>(emptyList()) }
    val cartIds = cart.map { it.item.id }
    LaunchedEffect(cartIds, meal) {
        companions = if (cartIds.isEmpty()) emptyList() else withContext(Dispatchers.IO) {
            com.noop.core.CoreFoodMore.companions(cartIds, day.toString(), meal ?: slot?.kind)
        }
    }

    // A day after today: food added to it is planned, not logged.
    val ahead = day.isAfter(logicalDayNow())
    var planningCart by remember { mutableStateOf(false) }
    // The cart is being logged or planned: a second press adds nothing.
    var saving by remember { mutableStateOf(false) }
    // What is usually eaten at this meal (core `FoodUsual`).
    var usual by remember { mutableStateOf<com.noop.core.CoreFoodAhead.UsualFoods?>(null) }
    LaunchedEffect(meal, slot, day) {
        usual = withContext(Dispatchers.IO) {
            com.noop.core.CoreFoodAhead.usual(day.toString(), meal ?: slot?.kind,
                if (day == logicalDayNow()) Instant.now().epochSecond else day.atTime(LocalTime.NOON).atZone(ZoneId.systemDefault()).toEpochSecond())
        }
    }
    val mealKind = meal ?: slot?.kind ?: usual?.kind ?: hourKind
    val usualLeft = usual?.items.orEmpty().filter { it.item.id !in cartIds }

    LaunchedEffect(listRevision) {
        withContext(Dispatchers.IO) {
            recents = CoreFood.recents(); favourites = CoreFood.favourites(); mine = CoreFood.own()
            meals = com.noop.core.CoreFoodNotes.meals()
            hourKind = com.noop.core.CoreFoodNotes.mealAround(System.currentTimeMillis() / 1000)
            motifs = com.noop.core.CoreFoodNotes.motifs(recents.map { it.first } + favourites + mine)
            coachReads = CoreFood.coachReadsPhotos()
            pots = com.noop.core.CoreFoodBlock.pots().sortedByDescending { it.left > 0 }
        }
    }
    LaunchedEffect(query) {
        delay(250)
        phrase = withContext(Dispatchers.IO) { if (query.isBlank()) null else CoreFood.phrase(query) }
        // The same words can also be one food's name ("Reis mit Huhn", "M&M's"), so the search goes on beside the meal.
        results = withContext(Dispatchers.IO) { if (query.isBlank()) emptyList() else CoreFood.search(query) }
        motifs = motifs + withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.motifs(results) }
        online = emptyList(); onlineFailed = false
        if (prefs.mode == FoodDataPrefs.ONLINE && query.trim().length >= 3) {
            delay(650)   // Open Food Facts allows about ten searches a minute: wait for a pause in typing.
            val found = withContext(Dispatchers.IO) { CoreFood.onlineSearch(query, prefs.countries, Locale.getDefault().language) }
            if (found == null) onlineFailed = true else online = found.filter { o -> results.none { it.id == o.id } }
        }
    }
    val atEpoch = remember(day, slot) {
        if (slot != null) slot.at
        else if (day == logicalDayNow()) Instant.now().epochSecond
        else day.atTime(LocalTime.NOON).atZone(ZoneId.systemDefault()).toEpochSecond()
    }

    if (building != null || buildingNew) {
        val close: () -> Unit = { building = null; buildingNew = false; listRevision++ }
        BackHandler(onBack = close)
        ForgeMealBuilderPage(building, mealName(hourKind), onBack = close, onSaved = close)
        return
    }
    if (naming) {
        var name by remember { mutableStateOf(mealNameText(context, meal ?: hourKind)) }
        AlertDialog(onDismissRequest = { naming = false }, title = { Text(stringResource(R.string.food_save_as_meal)) },
            text = {
                Column {
                    Text(stringResource(R.string.food_keep_cart_message), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    OutlinedTextField(name, { name = it }, singleLine = true, label = { Text(stringResource(R.string.food_name)) })
                }
            },
            confirmButton = { TextButton(onClick = {
                val lines = cart.toList()
                scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.saveFromCart(name, lines) }; naming = false; listRevision++ }
            }) { Text(stringResource(R.string.food_save)) } },
            dismissButton = { TextButton(onClick = { naming = false }) { Text(stringResource(R.string.food_cancel)) } })
    }
    blockText?.let { text ->
        val close: () -> Unit = { blockText = null; listRevision++ }
        BackHandler(onBack = close)
        ForgeFoodBlockPage(text, onBack = close)
        return
    }
    if (productData) {
        BackHandler { productData = false }
        ForgeFoodDataPage(onBack = { productData = false }, onSetup = { productData = false; onSetup() })
        return
    }
    if (recipeText) {
        val close: () -> Unit = { recipeText = false; listRevision++ }
        BackHandler(onBack = close)
        ForgeFoodRecipeTextPage(onBack = close)
        return
    }
    editingPot?.let { pot ->
        val close: () -> Unit = { editingPot = null; listRevision++ }
        BackHandler(onBack = close)
        ForgeFoodPotEditPage(pot, onBack = close)
        return
    }
    if (scanning) {
        BackHandler { scanning = false }
        ForgeFoodScanPage(onBack = { scanning = false }) { found -> scanning = false; portionFor = found; listRevision++ }
        return
    }
    portionFor?.let { item ->
        FoodPortionDialog(item, recents.firstOrNull { it.first.id == item.id }?.second, onDismiss = { portionFor = null }) { line ->
            cart.add(line); portionFor = null
        }
    }
    if (quick) {
        // The dialog stays open until the entry is stored; a failed save keeps its input there (decision 7).
        FoodQuickDialog(onDismiss = { quick = false; quickFailed = false }, failed = quickFailed) { name, kcal, p, c, f ->
            scope.launch {
                val saved = withContext(Dispatchers.IO) {
                    CoreFood.quick(name, kcal, p, c, f, atEpoch, meal).also { if (it.isNotEmpty()) FoodHealthConnect.wrote(context, it) }
                }
                if (saved.isEmpty()) { quickFailed = true; return@launch }
                quickFailed = false; quick = false
                if (cart.isEmpty()) onBack()
            }
        }
    }
    if (describing) {
        FoodDescribeDialog(coachReads, onDismiss = { describing = false }) { lines -> cart.addAll(lines); describing = false }
    }
    if (planningCart) {
        FoodPlanDialog(mealKind, onDismiss = { planningCart = false }) { target, kind ->
            planningCart = false
            scope.launch {
                val done = withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.planCart(cart.toList(), target.toString(), kind) }
                if (done) onBack()
            }
        }
    }
    // Registered after the page host's own handler, so it answers the back press first while the cart holds foods.
    BackHandler(enabled = cart.isNotEmpty()) { confirmingDiscard = true }
    if (confirmingDiscard) {
        AlertDialog(onDismissRequest = { confirmingDiscard = false },
            title = { Text(pluralStringResource(R.plurals.forge_b_discard_items, cart.size, cart.size)) },
            text = { Text(stringResource(R.string.forge_b_discard_body)) },
            confirmButton = {
                TextButton(onClick = { confirmingDiscard = false; cart.clear(); onBack() }) {
                    Text(stringResource(R.string.forge_b_discard), color = ForgeTokens.Color.systemRed.resolve())
                }
            },
            dismissButton = { TextButton(onClick = { confirmingDiscard = false }) { Text(stringResource(R.string.forge_b_keep_adding)) } })
    }

    weighingPot?.let { pot ->
        FoodPotWeightDialog(pot, onDismiss = { weighingPot = null }) { grams ->
            weighingPot = null
            scope.launch {
                withContext(Dispatchers.IO) {
                    FoodHealthConnect.wrote(context, com.noop.core.CoreFoodBlock.logWeighed(pot.id, grams, atEpoch, meal ?: slot?.mark))
                }
                if (cart.isEmpty()) onBack() else listRevision++
            }
        }
    }

    Box(Modifier.fillMaxSize()) {
    SettingsColumn {
        PageTitle(slot?.let { mealName(it.kind) } ?: stringResource(R.string.food_add), leave)
        OutlinedTextField(query, { query = it }, modifier = Modifier.fillMaxWidth(), singleLine = true,
                          placeholder = { Text(stringResource(R.string.food_search_hint)) })
        Row(horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            AddAction(stringResource(R.string.food_scan), Icons.Rounded.QrCodeScanner, Modifier.weight(1f)) { scanning = true }
            AddAction(stringResource(R.string.food_calories), Icons.Rounded.Numbers, Modifier.weight(1f)) { quick = true }
            if (com.noop.ui.NoopPrefs.coachEnabled(context)) {
                AddAction(stringResource(R.string.food_describe), Icons.Rounded.TextSnippet, Modifier.weight(1f)) { describing = true }
            }
        }
        if (query.isBlank()) {
            FoodCompanionsCard(companions) { offer -> cart.add(CoreFood.CartLine.quick(offer.item, offer.grams, portionName)) }
            // At breakfast the breakfast foods, above everything that is only recent.
            FoodUsualCard(usual?.kind ?: mealKind, usualLeft, onPick = { portionFor = it.item }, onAddAll = {
                cart.addAll(usualLeft.map { CoreFood.CartLine.quick(it.item, it.grams, portionName) })
            }) {
                cart.add(CoreFood.CartLine.quick(it.item, it.grams, portionName))
            }
            FoodChatCard(onPaste = { blockText = it })
            FoodRecipeTextCard { recipeText = true }
            FoodPotsCard(pots, onWeigh = { weighingPot = it }, onLog = { pot, servings ->
                scope.launch {
                    withContext(Dispatchers.IO) {
                        FoodHealthConnect.wrote(context, com.noop.core.CoreFoodBlock.logPortion(pot.id, servings, atEpoch, meal ?: slot?.mark))
                    }
                    if (cart.isEmpty()) onBack() else listRevision++
                }
            }, onRefill = { pot ->
                scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodBlock.refill(pot.id) }; listRevision++ }
            }, onEdit = { editingPot = it }, onDelete = { pot ->
                scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodBlock.deletePot(pot.id) }; listRevision++ }
            })
        }
        ForgeCard(Modifier.fillMaxWidth()) {
            if (query.isBlank()) {
                // Favourites first: kept meals, then starred foods, then building a new meal (owner, 2026-11-21).
                Text(stringResource(R.string.food_favourites), style = Forge.type.overline, color = Forge.colors.textSecondary)
                if (meals.isEmpty() && favourites.isEmpty()) {
                    Text(stringResource(R.string.food_favourites_hint), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
                meals.forEach { kept ->
                    SavedMealRow(kept, onLog = {
                        scope.launch {
                            withContext(Dispatchers.IO) {
                                if (ahead) com.noop.core.CoreFoodAhead.planSaved(kept.id, day.toString(), mealKind)
                                else FoodHealthConnect.wrote(context, com.noop.core.CoreFoodNotes.log(kept.id, atEpoch, slot))
                            }
                            if (cart.isEmpty()) onBack() else listRevision++
                        }
                    }, onEdit = { building = kept }, onRemove = {
                        scope.launch { withContext(Dispatchers.IO) { com.noop.core.CoreFoodNotes.delete(kept.id) }; listRevision++ }
                    })
                }
                val last = recents.associate { it.first.id to it.second }
                favourites.forEach { item ->
                    FoodPickRow(item, motifs[item.id], last[item.id], true, onPick = { portionFor = item }, onFavourite = { on ->
                        scope.launch { withContext(Dispatchers.IO) { CoreFood.setFavourite(item, on) }; listRevision++ }
                    }, onQuickAdd = { g -> cart.add(CoreFood.CartLine.quick(item, g, portionName)) })
                }
                TextButton(onClick = { buildingNew = true }) {
                    Icon(Icons.Rounded.Add, null, tint = Forge.colors.nutritionInk)
                    Text(stringResource(R.string.food_build_meal), color = Forge.colors.nutritionInk, style = Forge.type.headline)
                }
            }
        }
        if (query.isBlank()) {
            ForgeCard(Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.food_recent), style = Forge.type.overline, color = Forge.colors.textSecondary)
                val favouriteIds = favourites.map { it.id }.toSet()
                // Without what the usual foods above already show.
                val list = recents.filter { it.first.id !in favouriteIds && usualLeft.none { u -> u.item.id == it.first.id } }
                if (list.isEmpty()) Text(stringResource(R.string.food_recent_empty), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                list.forEach { (item, grams) ->
                    FoodPickRow(item, motifs[item.id], grams, false, onPick = { portionFor = item }, onFavourite = { on ->
                        scope.launch { withContext(Dispatchers.IO) { CoreFood.setFavourite(item, on) }; listRevision++ }
                    }, onQuickAdd = { g -> cart.add(CoreFood.CartLine.quick(item, g, portionName)) })
                }
            }
            if (mine.isNotEmpty()) {
                ForgeCard(Modifier.fillMaxWidth()) {
                    Text(stringResource(R.string.food_mine), style = Forge.type.overline, color = Forge.colors.textSecondary)
                    mine.forEach { item ->
                        FoodPickRow(item, motifs[item.id], null, favourites.any { it.id == item.id }, onPick = { portionFor = item },
                            onFavourite = { on -> scope.launch { withContext(Dispatchers.IO) { CoreFood.setFavourite(item, on) }; listRevision++ } },
                            onQuickAdd = null)
                    }
                    Text(StudioText.t("Foods you scan or type in, and your recipes."), style = Forge.type.caption, color = Forge.colors.textSecondary)
                }
            }
        }
        // The hint is for someone who has not chosen a source yet, as on iOS; with one there is nothing to say here.
        if (query.isNotBlank() || prefs.mode == FoodDataPrefs.NONE) ForgeCard(Modifier.fillMaxWidth()) {
            if (query.isBlank()) {
                Column(Modifier.fillMaxWidth().clickable(role = Role.Button) { productData = true },
                       verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space1)) {
                    Text(StudioText.t("Find branded products too"), style = Forge.type.headline, color = Forge.colors.text)
                    Text(stringResource(R.string.food_branded_hint), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            } else {
                phrase?.let { reading ->
                    FoodPhraseCard(reading, onSwap = { index, other ->
                        val line = reading.lines[index]
                        phrase = reading.copy(lines = reading.lines.toMutableList().also { it[index] = line.swapped(other) })
                        scope.launch(Dispatchers.IO) { CoreFood.choose(line.word, other.line.item.id, "meal") }
                    }) {
                        cart.addAll(reading.lines.map { it.line })
                        query = ""
                    }
                }
                if (phrase == null && results.isEmpty() && online.isEmpty()) Text(stringResource(R.string.food_nothing_found), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                val last = recents.associate { it.first.id to it.second }
                results.forEach { item ->
                    FoodPickRow(item, motifs[item.id], last[item.id], favourites.any { it.id == item.id }, onPick = { portionFor = item },
                        onFavourite = { on -> scope.launch { withContext(Dispatchers.IO) { CoreFood.setFavourite(item, on) }; listRevision++ } },
                        onQuickAdd = { g -> cart.add(CoreFood.CartLine.quick(item, g, portionName)) })
                }
                if (prefs.mode == FoodDataPrefs.ONLINE) {
                    Text(stringResource(R.string.food_off_name), style = Forge.type.overline, color = Forge.colors.textSecondary)
                    if (onlineFailed) Text(stringResource(R.string.food_online_failed), style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    // Online results get the same one-tap plus as every other list, with the product's stated portion.
                    online.forEach { item ->
                        FoodPickRow(item, motifs[item.id], last[item.id], favourites.any { it.id == item.id },
                            onPick = { portionFor = item }, onFavourite = {},
                            onQuickAdd = { g -> cart.add(CoreFood.CartLine.quick(item, g, portionName)) })
                    }
                }
            }
        }
        // Room under the last card for the pinned cart.
        if (cart.isNotEmpty()) Spacer(Modifier.height(260.dp))
    }
        // The cart pinned to the bottom, as iOS's `FoodCartBar`: at the end of the long list a one-tap add left
        // no trace on screen (owner, 2026-11-22). Its lines scroll inside it when there are many.
        if (cart.isNotEmpty()) {
            // Solid, as the tab bar: a card follows Card transparency and let the list show through.
            Column(Modifier.align(Alignment.BottomCenter).fillMaxWidth().navigationBarsPadding()
                       .padding(horizontal = ForgeMetrics.screenPadding, vertical = ForgeMetrics.space2)
                       .widthIn(max = ForgeMetrics.maxContentWidth)
                       .shadow(18.dp, RoundedCornerShape(ForgeMetrics.featureRadius))
                       .background(Forge.colors.surface, RoundedCornerShape(ForgeMetrics.featureRadius))
                       .padding(ForgeMetrics.cardPadding),
                   verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                Column(Modifier.heightIn(max = 132.dp).verticalScroll(rememberScrollState())) { cart.toList().forEach { line ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.food_item_grams, line.item.name, gramsText(line.grams)), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        IconButton(onClick = { cart.remove(line) }) { Icon(Icons.Rounded.Close, stringResource(R.string.food_remove)) }
                    }
                } }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.weight(1f)) { MealChooser(meal) { meal = it } }
                    if (!ahead) IconButton(onClick = { planningCart = true }) {
                        Icon(Icons.Rounded.CalendarMonth, StudioText.t("Plan ahead"), tint = Forge.colors.food)
                    }
                    TextButton(onClick = { naming = true }) {
                        Icon(Icons.Rounded.StarBorder, null, tint = Forge.colors.food)
                        Text(stringResource(R.string.food_keep), color = Forge.colors.food)
                    }
                }
                val kcal = cart.sumOf { it.item.scaled(it.grams)["energy_kcal"] ?: 0.0 }
                // The warning while logging (owner, 2026-11-21): only while losing weight, with the switch on.
                var warning by remember { mutableStateOf<Double?>(null) }
                LaunchedEffect(kcal, goalKcal, losing) {
                    warning = if (goalKcal != null && !ahead && foodWarnOn(context)) withContext(Dispatchers.IO) {
                        com.noop.core.CoreFoodNotes.overWarning(dayKcal, kcal, goalKcal, losing)
                    } else null
                }
                warning?.let { total ->
                    Text(stringResource(R.string.food_over_warning, kcalText(total), kcalText(goalKcal)), style = Forge.type.footnote,
                         color = Forge.colors.effort)
                }
                TextButton(enabled = !saving, onClick = {
                    saving = true
                    if (ahead) scope.launch {
                        val done = withContext(Dispatchers.IO) { com.noop.core.CoreFoodAhead.planCart(cart.toList(), day.toString(), mealKind) }
                        saving = false
                        if (done) onBack()
                    } else scope.launch {
                        withContext(Dispatchers.IO) {
                            // The whole sequence runs in the core (`FoodCartLog`, as iOS `ForgeFoodModel.log`); missing
                            // vitamins and minerals only when the wearer chose that, after the save.
                            FoodCartFollowUp.start(context, CoreFood.logCart(cart.toList(), atEpoch, meal), fillGaps = prefs.estimateMissing)
                        }
                        saving = false
                        onBack()
                    }
                }, modifier = Modifier.fillMaxWidth().background(Forge.colors.accentFill, RoundedCornerShape(50))) {
                    Text((if (ahead) StudioText.t("Plan %lld · %@ kcal", cart.size, kcalText(kcal)) else stringResource(R.string.food_add_cart, cart.size, kcalText(kcal))), style = Forge.type.headline, color = Forge.colors.onAccent)
                }
            }
        }
    }
}

/** A meal typed into the search field: each food with its amount, the others it could be on a tap, and one button into
 *  the cart (iOS `FoodPhraseSection`). */
@Composable
private fun FoodPhraseCard(reading: CoreFood.Phrase, onSwap: (Int, CoreFood.PhraseChoice) -> Unit, onAdd: () -> Unit) {
    ForgeCard(Modifier.fillMaxWidth()) {
        Text(StudioText.t("Your meal"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        reading.lines.forEachIndexed { index, part ->
            val line = part.line
            var menu by remember(line.item.id) { mutableStateOf(false) }
            Box {
                Row(Modifier.fillMaxWidth().clickable(enabled = part.alternatives.isNotEmpty(), role = Role.Button,
                                                      onClickLabel = StudioText.t("Choose another food")) { menu = true }
                    .padding(vertical = ForgeMetrics.space1), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(line.item.name, style = Forge.type.body, color = Forge.colors.text, maxLines = 2)
                        val unit = if (line.item.liquid) "ml" else "g"
                        val amount = line.portionLabel ?: "${gramsText(line.grams)} $unit"
                        Text(listOfNotNull(amount,
                                           stringResource(R.string.food_kcal_value, kcalText(line.item.scaled(line.grams)["energy_kcal"])),
                                           if (part.assumed) StudioText.t("amount assumed") else null).joinToString(" · "),
                             style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                    if (part.alternatives.isNotEmpty()) Icon(Icons.Rounded.UnfoldMore, null, tint = Forge.colors.textSecondary)
                }
                DropdownMenu(menu, onDismissRequest = { menu = false }) {
                    part.alternatives.forEach { other ->
                        DropdownMenuItem(text = { Text(listOfNotNull(other.line.item.name, other.line.item.brand).joinToString(" · ")) },
                                         onClick = { menu = false; onSwap(index, other) })
                    }
                }
            }
        }
        if (reading.unmatched.isNotEmpty()) Text(stringResource(R.string.food_not_found_list, reading.unmatched.joinToString(", ")),
                                                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
        TextButton(onClick = onAdd) { Text(StudioText.t("Add all to the cart")) }
    }
}

@Composable
private fun AddAction(title: String, icon: androidx.compose.ui.graphics.vector.ImageVector, modifier: Modifier, onClick: () -> Unit) {
    Column(modifier.background(Forge.colors.inset, RoundedCornerShape(ForgeMetrics.lRadius)).clickable(role = Role.Button, onClick = onClick)
        .heightIn(min = 64.dp).padding(ForgeMetrics.space2), horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center) {
        Icon(icon, null, tint = Forge.colors.food)
        Text(title, style = Forge.type.footnote, color = Forge.colors.text)
    }
}

@Composable
internal fun FoodPortionDialog(product: CoreFood.Item, lastGrams: Double?, onDismiss: () -> Unit, onAdd: (CoreFood.CartLine) -> Unit) {
    // The product as it stands: a correction made here replaces it, and the amount keeps its own figure (iOS
    // `FoodPortionSheet`).
    var item by remember(product.id) { mutableStateOf(product) }
    var correcting by remember { mutableStateOf(false) }
    if (correcting) FoodProductEditPage(item, onDismiss = { correcting = false }, onSaved = { item = it; correcting = false })
    var text by remember { mutableStateOf(gramsText(lastGrams ?: item.servingG ?: 100.0)) }
    val grams = text.replace(',', '.').toDoubleOrNull() ?: 0.0
    // The same choices iOS offers, from the core: serving, last time, a can of a six-pack, half or the whole pack.
    // Read off the main thread: until then the amount stands alone, with the space of a row of choices under it.
    val portions by produceState<List<CoreFood.Portion>?>(null, item.id, lastGrams) {
        value = withContext(Dispatchers.IO) { CoreFood.portions(item, lastGrams) }
    }
    val unit = if (item.liquid) "ml" else "g"
    val choices = portions.orEmpty().map { p ->
        val amount = "${gramsText(p.amount)} $unit"
        val label = when (p.kind) {
            "serving" -> p.label?.let { stringResource(R.string.food_portion_one, it) } ?: stringResource(R.string.food_portion_one, amount)
            "household" -> p.label ?: amount
            "lastTime" -> stringResource(R.string.food_portion_last_time, amount)
            "piece" -> stringResource(R.string.food_portion_piece, p.count ?: 1, amount)
            "halfPack" -> stringResource(R.string.food_portion_half_pack, amount)
            "wholePack" -> if ((p.count ?: 1) > 1 && item.packageAmount != null)
                stringResource(R.string.food_portion_whole_pack_of, p.count ?: 1, "${gramsText(item.packageAmount)} $unit")
                else stringResource(R.string.food_portion_whole_pack, amount)
            else -> amount
        }
        Triple(label, p.amount, p.kind in setOf("serving", "household", "piece", "halfPack", "wholePack"))
    }
    val chips = choices.map { (label, value, _) -> label to value }
    val namedChips = choices.filter { it.third }.associate { (label, value, _) -> value to label }
    ForgeEditorSheet(onDismissRequest = onDismiss, title = { Text(item.name, maxLines = 2) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(),
                              label = { Text(stringResource(if (item.liquid) R.string.food_millilitres else R.string.food_grams)) },
                              singleLine = true, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            if (portions == null) ForgeLinesLoading(1, Modifier.padding(vertical = 7.dp))
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
                chips.forEach { (label, value) ->
                    Text(label, style = Forge.type.footnote, color = Forge.colors.text,
                         modifier = Modifier.background(Forge.colors.inset, RoundedCornerShape(50)).clickable { text = gramsText(value) }
                             .padding(horizontal = 12.dp, vertical = 7.dp))
                }
            }
            val totals = item.scaled(grams)
            Text(stringResource(R.string.food_kcal_protein, kcalText(totals["energy_kcal"]), gramsText(totals["protein_g"]), stringResource(R.string.food_protein)),
                 style = Forge.type.body, color = Forge.colors.textSecondary)
            // What this amount holds, a figure the source leaves out named as such (iOS `FoodPortionSheet`).
            listOf("carbs_g", "fat_g", "fiber_g", "sugar_g", "salt_g").forEach { key ->
                Row(Modifier.semantics(mergeDescendants = true) {}) {
                    Text(nutrientName(key), style = Forge.type.footnote, color = Forge.colors.text, modifier = Modifier.weight(1f))
                    Text(totals[key]?.let { nutrientAmount(it, key) } ?: StudioText.t("not known"),
                         style = Forge.type.footnote, color = Forge.colors.textSecondary)
                }
            }
            item.estimatedFrom?.let { from -> Text(
                if (from == "ai") stringResource(R.string.food_estimated_ai_note, item.estimatedCount)
                else stringResource(R.string.food_estimated_note, item.estimatedCount, from),
                style = Forge.type.caption, color = Forge.colors.textSecondary) }
            if (item.typicalCaffeine) Text(StudioText.t("Caffeine is a typical value, based on USDA FoodData Central. How strong yours is can differ a lot."), style = Forge.type.caption, color = Forge.colors.textSecondary)
            FoodCorrectRow(stringResource(R.string.food_fix_title), foodEnergyWarning(item)) { correcting = true }
            Text(foodSourceNote(item), style = Forge.type.caption, color = Forge.colors.textTertiary)
        }
    }, confirmButton = {
        TextButton(enabled = grams > 0 && grams <= 10_000, onClick = {
            // A named choice keeps its name; a drink typed in by hand keeps its millilitres.
            val label = namedChips.entries.firstOrNull { abs(it.key - grams) < 0.01 }?.value
                ?: if (item.liquid) "${gramsText(grams)} ml" else null
            onAdd(CoreFood.CartLine(item, grams, label))
        }) { Text(stringResource(R.string.food_add)) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

@Composable
private fun FoodQuickDialog(onDismiss: () -> Unit, failed: Boolean = false,
                            onSave: (String, Double, Double?, Double?, Double?) -> Unit) {
    var name by remember { mutableStateOf("") }
    var kcal by remember { mutableStateOf("") }
    var protein by remember { mutableStateOf("") }
    var carbs by remember { mutableStateOf("") }
    var fat by remember { mutableStateOf("") }
    fun num(s: String) = s.replace(',', '.').toDoubleOrNull()
    val defaultName = stringResource(R.string.food_quick_entry)
    ForgeEditorSheet(onDismissRequest = onDismiss, title = { Text(stringResource(R.string.food_calories)) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            OutlinedTextField(name, { name = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.food_what_was_it)) }, singleLine = true)
            OutlinedTextField(kcal, { kcal = it }, Modifier.fillMaxWidth(), label = { Text("kcal") }, singleLine = true,
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
            Text(StudioText.t("If you know them"), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            OutlinedTextField(protein, { protein = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.food_protein_g)) }, singleLine = true,
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            OutlinedTextField(carbs, { carbs = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.food_carbs_g)) }, singleLine = true,
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            OutlinedTextField(fat, { fat = it }, Modifier.fillMaxWidth(), label = { Text(stringResource(R.string.food_fat_g)) }, singleLine = true,
                              keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal))
            if (failed) Text(stringResource(R.string.forge_b_quick_not_saved), style = Forge.type.footnote,
                             color = ForgeTokens.Color.systemRed.resolve())
        }
    }, confirmButton = {
        TextButton(enabled = (num(kcal) ?: -1.0) in 0.0..19_999.0, onClick = {
            onSave(name.ifBlank { defaultName }, num(kcal) ?: 0.0, num(protein), num(carbs), num(fat))
        }) { Text(stringResource(R.string.food_save)) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

@Composable
private fun FoodDescribeDialog(readsPhotos: Boolean, onDismiss: () -> Unit, onAdd: (List<CoreFood.CartLine>) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var text by remember { mutableStateOf("") }
    var photo by remember { mutableStateOf<String?>(null) }
    var preview by remember { mutableStateOf<String?>(null) }
    var working by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    var lines by remember { mutableStateOf<List<CoreFood.CartLine>>(emptyList()) }
    var unmatched by remember { mutableStateOf<List<String>>(emptyList()) }
    val picker = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) scope.launch {
            photo = withContext(Dispatchers.IO) { foodPhotoBase64(context, uri) }
            preview = withContext(Dispatchers.IO) { foodPhotoBase64(context, uri, longestSide = 480, quality = 75) }
        }
    }
    // The photo is kept with the meal (decision 2026-11-08), outside the database and outside backups, as on iOS.
    fun confirm() {
        scope.launch {
            val kept = photo?.let { withContext(Dispatchers.IO) { CoreFood.savePhoto(it, preview) } }
            onAdd(lines.filter { it.grams > 0 }.map { it.copy(photoId = kept) })
        }
    }
    ForgeEditorSheet(onDismissRequest = onDismiss, title = { Text(stringResource(R.string.food_describe_title)) }, text = {
        Column(verticalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
            OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), placeholder = { Text(stringResource(R.string.food_describe_hint)) })
            if (readsPhotos) {
                TextButton(onClick = { picker.launch(androidx.activity.result.PickVisualMediaRequest(
                    androidx.activity.result.contract.ActivityResultContracts.PickVisualMedia.ImageOnly)) }) {
                    Text(stringResource(if (photo == null) R.string.food_add_photo else R.string.food_photo_added))
                }
            }
            TextButton(enabled = !working && (text.isNotBlank() || photo != null), onClick = {
                working = true; failed = false
                scope.launch {
                    val result = withContext(Dispatchers.IO) { CoreFood.coachCart(text, photo) }
                    working = false
                    if (result == null) failed = true else { lines = result.first; unmatched = result.second }
                }
            }) { Text(stringResource(if (working) R.string.food_working else R.string.food_find_foods)) }
            Text(stringResource(R.string.food_describe_note), style = Forge.type.caption, color = Forge.colors.textSecondary)
            if (failed) Text(stringResource(R.string.food_coach_failed), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            if (lines.isNotEmpty()) Text(com.noop.core.StudioText.t("Check before adding"), style = Forge.type.headline, color = Forge.colors.text)
            lines.forEachIndexed { index, line ->
                FoodDescribedLine(line, onGrams = { grams -> lines = lines.toMutableList().also { it[index] = line.copy(grams = grams) } },
                                  onRemove = { lines = lines.filterIndexed { i, _ -> i != index } })
            }
            if (unmatched.isNotEmpty()) {
                Text(stringResource(R.string.food_not_found_list, unmatched.joinToString(", ")),
                     style = Forge.type.footnote, color = Forge.colors.textSecondary)
                Text(com.noop.core.StudioText.t("Add these yourself with the search."),
                     style = Forge.type.footnote, color = Forge.colors.textSecondary)
            }
        }
    }, confirmButton = {
        TextButton(enabled = lines.isNotEmpty(), onClick = ::confirm) { Text(stringResource(R.string.food_add)) }
    }, dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.food_cancel)) } })
}

/** One food the coach named, to be checked before it is added: its amount to correct and a way to leave it out. */
@Composable
private fun FoodDescribedLine(line: CoreFood.CartLine, onGrams: (Double) -> Unit, onRemove: () -> Unit) {
    var typed by remember(line.item.id) { mutableStateOf(gramsText(line.grams)) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(ForgeMetrics.space2)) {
        Column(Modifier.weight(1f)) {
            Text(line.item.name, style = Forge.type.body, color = Forge.colors.text)
            Text(stringResource(R.string.forge_ed_kcal, kcalText(line.item.scaled(line.grams)["energy_kcal"])),
                 style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        OutlinedTextField(typed, { typed = it; onGrams(it.replace(',', '.').toDoubleOrNull() ?: 0.0) }, singleLine = true, suffix = { Text("g") },
                          keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal), modifier = Modifier.width(104.dp))
        IconButton(onClick = onRemove) {
            Icon(Icons.Rounded.Close, com.noop.core.StudioText.t("Remove"), tint = Forge.colors.textSecondary)
        }
    }
}

/** A picked photo as base64 JPEG, upright, longest side 1,280 px, for the coach's provider and as the meal's own photo. */
internal fun foodPhotoBase64(context: android.content.Context, uri: android.net.Uri, longestSide: Int = 1_280, quality: Int = 70): String? = runCatching {
    val source = decodeUprightPhoto(context, uri, longestSide) ?: return null
    val scale = min(1.0, longestSide.toDouble() / max(source.width, source.height))
    val bitmap = android.graphics.Bitmap.createScaledBitmap(source, (source.width * scale).toInt(), (source.height * scale).toInt(), true)
    val out = java.io.ByteArrayOutputStream()
    bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, quality, out)
    android.util.Base64.encodeToString(out.toByteArray(), android.util.Base64.NO_WRAP)
}.getOrNull()

// MARK: - Product data

/** The wearer's product-data choice, under the same keys as iOS `FoodProductDataPrefs`. */
internal class FoodDataPrefs(context: android.content.Context) {
    private val prefs = com.noop.ui.NoopPrefs.of(context)
    var mode: String
        get() = prefs.getString("food.productData.mode", NONE) ?: NONE
        set(value) { prefs.edit().putString("food.productData.mode", value).apply() }
    var countries: List<String>
        get() = (prefs.getString("food.productData.countries", "") ?: "").split(',').filter { it.isNotBlank() }
            .ifEmpty { listOf(countryTag(Locale.getDefault().country) ?: "germany") }
        set(value) { prefs.edit().putString("food.productData.countries", value.sorted().joinToString(",")).apply() }
    var unknownBarcodesOnline: Boolean
        get() = prefs.getBoolean("food.productData.unknownBarcodesOnline", false)
        set(value) { prefs.edit().putBoolean("food.productData.unknownBarcodesOnline", value).apply() }
    var estimateMissing: Boolean
        get() = prefs.getBoolean("food.estimateMissing", false)
        set(value) { prefs.edit().putBoolean("food.estimateMissing", value).apply() }
    var writeHealth: Boolean
        get() = prefs.getBoolean(FoodHealthConnect.PREF_WRITE, true)
        set(value) { prefs.edit().putBoolean(FoodHealthConnect.PREF_WRITE, value).apply() }

    var writeSupplements: Boolean
        get() = prefs.getBoolean(FoodHealthConnect.PREF_WRITE_SUPPLEMENTS, false)
        set(value) { prefs.edit().putBoolean(FoodHealthConnect.PREF_WRITE_SUPPLEMENTS, value).apply() }

    companion object {
        const val NONE = "none"; const val ONLINE = "online"; const val PACKS = "packs"
        /** Region -> Open Food Facts tag for the common countries (the full table is `FoodCountries` in the core). */
        private val commonTags = mapOf(
            "DE" to "germany", "AT" to "austria", "CH" to "switzerland", "FR" to "france", "IT" to "italy", "ES" to "spain",
            "NL" to "netherlands", "BE" to "belgium", "GB" to "united-kingdom", "US" to "united-states", "PL" to "poland",
            "PT" to "portugal", "RU" to "russia", "CN" to "china")
        fun countryTag(region: String): String? = commonTags[region.uppercase()]

        /** The countries to choose from when no pack manifest was read: every common country and the wearer's own. A
         *  fixed list of six left a Spanish wearer, whose own default is Spain, unable to pick Spain back (2026-12-02). */
        fun offlineChoices(): List<String> =
            (commonTags.values + listOfNotNull(countryTag(Locale.getDefault().country))).distinct()
        fun countryName(tag: String): String {
            val region = mapOf("germany" to "DE", "austria" to "AT", "switzerland" to "CH", "france" to "FR", "italy" to "IT",
                "spain" to "ES", "netherlands" to "NL", "belgium" to "BE", "united-kingdom" to "GB", "united-states" to "US",
                "poland" to "PL", "portugal" to "PT", "russia" to "RU", "china" to "CN")[tag]
            return region?.let { Locale("", it).getDisplayCountry(Locale.getDefault()) }
                ?: tag.split('-').joinToString(" ") { it.replaceFirstChar(Char::uppercase) }
        }
    }
}

/** One pack the release offers (`manifest.json` from `Tools/build_food_packs.py`). */
private data class OfferedPack(val country: String, val rows: Int, val file: String, val bytes: Long, val sha256: String)

private const val PACKS_BASE = "https://github.com/DX23876/noop_forge/releases/download/food-packs/"

@Composable
internal fun ForgeFoodDataPage(onBack: () -> Unit, onSetup: () -> Unit, showNotifications: Boolean = false) {
    val scroll = rememberScrollState()
    SettingsColumn(scroll) {
        PageTitle(stringResource(R.string.food_data_title), onBack)
        FoodDataCards(scroll, onSetup, showNotifications)
    }
}

/** Food data over the Food page, from its button at the top right (iOS opens the same as a sheet). */
@Composable
private fun FoodDataSheet(onDismiss: () -> Unit, onSetup: () -> Unit) {
    val scroll = rememberScrollState()
    ForgeEditorSheet(onDismissRequest = onDismiss, title = { Text(stringResource(R.string.food_data_title)) }, tall = true, scroll = scroll,
                     confirmButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.forge_g_done)) } }) {
        FoodDataCards(scroll, onSetup)
    }
}

/** The cards of Food data, the same on its page and in its sheet. */
@Composable
private fun FoodDataCards(scroll: androidx.compose.foundation.ScrollState, onSetup: () -> Unit, showNotifications: Boolean = false) {
    FoodGoalsCard()
    FoodProductDataCards()
    FoodExtrasCards(scroll, showNotifications)
    ForgeTitledCard(null, null) { ForgeLinkRow(stringResource(R.string.food_setup_again), null, onClick = onSetup) }
    ForgeTitledCard(stringResource(R.string.food_sources), null) {
        Text(com.noop.core.StudioText.t("German Nutrient Database (Bundeslebensmittelschlüssel) 4.0, Max Rubner-Institut, CC BY 4.0."),
             style = Forge.type.footnote, color = Forge.colors.textSecondary)
        Text(com.noop.core.StudioText.t("Open Food Facts, openfoodfacts.org, ODbL 1.0. Product values are entered by volunteers."),
             style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
}

/** Where branded products come from, the countries and the packs: Food data and the first-visit setup share it. */
@Composable
internal fun FoodProductDataCards() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val prefs = remember { FoodDataPrefs(context) }
    var mode by remember { mutableStateOf(prefs.mode) }
    var installed by remember { mutableStateOf<List<CoreFood.Pack>>(emptyList()) }
    var offered by remember { mutableStateOf<List<OfferedPack>?>(null) }
    var manifestFailed by remember { mutableStateOf(false) }
    var downloading by remember { mutableStateOf<String?>(null) }
    var failure by remember { mutableStateOf<String?>(null) }
    var countries by remember { mutableStateOf(prefs.countries) }
    var unknownOnline by remember { mutableStateOf(prefs.unknownBarcodesOnline) }
    val failedText = stringResource(R.string.food_download_failed)
    val spaceText = stringResource(R.string.food_no_space)

    LaunchedEffect(mode) {
        installed = withContext(Dispatchers.IO) { CoreFood.packs() }
        if (mode != FoodDataPrefs.NONE && offered == null) {
            offered = withContext(Dispatchers.IO) { fetchManifest() }
            manifestFailed = offered == null
        }
    }
    fun download(pack: OfferedPack) {
        downloading = pack.country; failure = null
        scope.launch {
            val error = withContext(Dispatchers.IO) { downloadPack(context, pack) }
            downloading = null
            failure = when (error) { null -> null; "notEnoughSpace" -> spaceText; else -> failedText }
            installed = withContext(Dispatchers.IO) { CoreFood.packs() }
        }
    }

    ForgeTitledCard(stringResource(R.string.food_branded), stringResource(when (mode) {
        FoodDataPrefs.ONLINE -> R.string.food_mode_online_note; FoodDataPrefs.PACKS -> R.string.food_mode_packs_note
        else -> R.string.food_mode_none_note })) {
        listOf(FoodDataPrefs.NONE to R.string.food_mode_none, FoodDataPrefs.ONLINE to R.string.food_mode_online,
               FoodDataPrefs.PACKS to R.string.food_mode_packs).forEach { (value, label) ->
            Row(Modifier.fillMaxWidth().clickable(role = Role.RadioButton) { mode = value; prefs.mode = value }
                .padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                androidx.compose.material3.RadioButton(selected = mode == value, onClick = { mode = value; prefs.mode = value })
                Text(stringResource(label), style = Forge.type.body, color = Forge.colors.text)
            }
        }
    }
    if (mode == FoodDataPrefs.ONLINE) {
        ForgeTitledCard(stringResource(R.string.food_countries), StudioText.t("Up to three.")) {
            (offered?.map { it.country } ?: FoodDataPrefs.offlineChoices())
                .sortedBy { FoodDataPrefs.countryName(it) }.forEach { tag ->
                    Row(Modifier.fillMaxWidth().clickable {
                        countries = if (tag in countries) countries - tag else if (countries.size < 3) countries + tag else countries
                        prefs.countries = countries
                    }.padding(vertical = ForgeMetrics.space2)) {
                        Text(FoodDataPrefs.countryName(tag), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                        if (tag in countries) Text("✓", color = Forge.colors.accent)
                    }
                }
        }
    }
    if (mode == FoodDataPrefs.PACKS) {
        ForgeTitledCard(stringResource(R.string.food_on_phone), if (installed.isEmpty()) stringResource(R.string.food_no_pack) else null) {
            installed.forEach { pack ->
                Row(Modifier.fillMaxWidth().padding(vertical = ForgeMetrics.space2), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(FoodDataPrefs.countryName(pack.country), style = Forge.type.body, color = Forge.colors.text)
                        Text(stringResource(R.string.food_products, NumberFormat.getIntegerInstance().format(pack.rows)),
                             style = Forge.type.footnote, color = Forge.colors.textSecondary)
                    }
                    offered?.firstOrNull { it.country == pack.country && it.sha256 != pack.sha256 }?.let { update ->
                        TextButton(enabled = downloading == null, onClick = { download(update) }) { Text(stringResource(R.string.food_update)) }
                    }
                    TextButton(onClick = { scope.launch { withContext(Dispatchers.IO) { CoreFood.removePack(pack.country) }; installed = withContext(Dispatchers.IO) { CoreFood.packs() } } }) {
                        Text(stringResource(R.string.food_delete), color = Forge.colors.effort)
                    }
                }
            }
        }
        ForgeTitledCard(stringResource(R.string.food_download), stringResource(R.string.food_download_note)) {
            if (manifestFailed) Text(stringResource(R.string.food_manifest_failed), style = Forge.type.footnote, color = Forge.colors.textSecondary)
            offered.orEmpty().filter { o -> installed.none { it.country == o.country } }.forEach { pack ->
                ForgeLinkRow(FoodDataPrefs.countryName(pack.country),
                        stringResource(R.string.food_products, NumberFormat.getIntegerInstance().format(pack.rows)) +
                            " · " + android.text.format.Formatter.formatShortFileSize(context, pack.bytes),
                        busy = downloading == pack.country) { if (downloading == null) download(pack) }
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.food_unknown_online), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Switch(unknownOnline, { unknownOnline = it; prefs.unknownBarcodesOnline = it })
            }
        }
    }
    failure?.let { Text(it, style = Forge.type.body, color = Forge.colors.effort) }
}

/** Apple Health's twin (Health Connect), filling missing nutrients and the Lab score, as Food data and the setup show them. */
@Composable
internal fun FoodExtrasCards(scroll: androidx.compose.foundation.ScrollState? = null, showNotifications: Boolean = false) {
    val context = LocalContext.current
    val prefs = remember { FoodDataPrefs(context) }
    var writeHealth by remember { mutableStateOf(prefs.writeHealth) }
    var writeSupplements by remember { mutableStateOf(prefs.writeSupplements) }
    var estimateMissing by remember { mutableStateOf(prefs.estimateMissing) }
    val permissions = androidx.activity.compose.rememberLauncherForActivityResult(
        androidx.health.connect.client.PermissionController.createRequestPermissionResultContract()) { }
    if (com.noop.ui.NoopPrefs.coachEnabled(context)) {
        ForgeTitledCard(stringResource(R.string.food_estimate_title), stringResource(R.string.food_estimate_note)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.food_estimate_toggle), style = Forge.type.body, color = Forge.colors.text)
                    Text(stringResource(R.string.food_recommended), style = Forge.type.caption, color = Forge.colors.accent)
                }
                Switch(estimateMissing, { estimateMissing = it; prefs.estimateMissing = it })
            }
        }
    }
    var mealPictures by remember { mutableStateOf(com.noop.ui.NoopPrefs.of(context).getBoolean(MEAL_PICTURES, true)) }
    ForgeTitledCard(null, null) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.food_meal_pictures), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Switch(mealPictures, { mealPictures = it; com.noop.ui.NoopPrefs.of(context).edit().putBoolean(MEAL_PICTURES, it).apply() })
        }
        Text(com.noop.core.StudioText.t("A picture above each meal: your own photo, or a drawing of its main food."),
             style = Forge.type.footnote, color = Forge.colors.textSecondary)
    }
    ForgeTitledCard(stringResource(R.string.food_health_connect), stringResource(R.string.food_health_connect_note)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.food_write_health), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Switch(writeHealth, { writeHealth = it; prefs.writeHealth = it })
        }
        // In Food data only: the first-visit setup asks for nothing about supplements, as on iOS.
        if (scroll != null) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(StudioText.t("Write supplements to Health Connect"), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Switch(writeSupplements, { writeSupplements = it; prefs.writeSupplements = it })
            }
            Text(StudioText.t("What you mark as taken goes to Health Connect with the amounts on its label. Leave this off if another app already writes them there."), style = Forge.type.footnote, color = Forge.colors.textSecondary)
        }
        ForgeLinkRow(stringResource(R.string.food_allow_health), null) { permissions.launch(FoodHealthConnect.READ + FoodHealthConnect.WRITE) }
    }
    var warnOn by remember { mutableStateOf(foodWarnOn(context)) }
    val reminders: @Composable () -> Unit = {
        ForgeTitledCard(stringResource(if (scroll == null) R.string.food_reminders else R.string.nav_notifications),
                        stringResource(R.string.food_reminders_note)) {
            FoodReminderRows()
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.food_warn_logging), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
                Switch(warnOn, { warnOn = it; com.noop.ui.NoopPrefs.of(context).edit().putBoolean("food.warn.enabled", it).apply() })
            }
        }
    }
    if (scroll == null) reminders() else SettingsShortcutTarget(scroll, showNotifications, reminders)
}

private fun fetchManifest(): List<OfferedPack>? = runCatching {
    val request = okhttp3.Request.Builder().url(PACKS_BASE + "manifest.json")
        .header("User-Agent", "NOOP-Forge/1 (offline-first health app; food search)").build()
    okhttp3.OkHttpClient().newCall(request).execute().use { response ->
        if (!response.isSuccessful) return null
        val json = org.json.JSONObject(response.body?.string() ?: return null)
        if (json.optInt("tableFormat") != 1) return emptyList()
        val packs = json.optJSONArray("packs") ?: return emptyList()
        (0 until packs.length()).mapNotNull { packs.optJSONObject(it) }.map {
            OfferedPack(it.optString("country"), it.optInt("rows"), it.optString("file"), it.optLong("bytes"), it.optString("sha256"))
        }.sortedByDescending { it.rows }
    }
}.getOrNull()

/** Downloads a pack to the cache and hands it to the core, which checks the hash before using it. */
private fun downloadPack(context: android.content.Context, pack: OfferedPack): String? {
    val target = java.io.File(context.cacheDir, "food-pack-${pack.country}.zip")
    return try {
        val request = okhttp3.Request.Builder().url(PACKS_BASE + pack.file)
            .header("User-Agent", "NOOP-Forge/1 (offline-first health app; food search)").build()
        okhttp3.OkHttpClient.Builder().readTimeout(120, java.util.concurrent.TimeUnit.SECONDS).build()
            .newCall(request).execute().use { response ->
                if (!response.isSuccessful) return "download"
                response.body?.byteStream()?.use { input -> target.outputStream().use { input.copyTo(it) } } ?: return "download"
            }
        CoreFood.installPack(target.absolutePath, pack.sha256)
    } catch (e: Exception) {
        "download"
    } finally {
        target.delete()
    }
}

/** The calorie goal (the energy plan's, or a fixed number) and its split, as iOS `FoodGoalsSection`, same keys.
 *  The fixed goal lives in the core (`CalorieGoal`, D2); the preference keeps only its backup echo. */
@Composable
private fun FoodGoalsCard() {
    val context = LocalContext.current
    // While a diet plan sets the calories and macros, these settings change nothing (`FoodGoalAuthority`), so the
    // card says where the goal comes from instead, as iOS's `FoodDataSettingsView` does.
    val planRaw = remember { com.noop.ui.NoopPrefs.of(context).getString(CoreDietPlan.KEY, null) }
    if (CoreDietPlan.Plan.parse(planRaw) != null) {
        ForgeTitledCard(stringResource(R.string.food_goals), stringResource(R.string.food_goals_from_plan)) {}
        return
    }
    val prefs = remember { com.noop.ui.NoopPrefs.of(context) }
    val scope = rememberCoroutineScope()
    var fixed by remember { mutableStateOf(0.0) }
    var protein by remember { mutableStateOf(prefs.getFloat("food.goal.proteinPercent", 25f).toDouble()) }
    var carbs by remember { mutableStateOf(prefs.getFloat("food.goal.carbsPercent", 45f).toDouble()) }
    var fat by remember { mutableStateOf(prefs.getFloat("food.goal.fatPercent", 30f).toDouble()) }
    LaunchedEffect(Unit) {
        val legacy = prefs.getFloat("food.goal.kcal", 0f).toDouble().takeIf { it > 0 }
        fixed = withContext(Dispatchers.IO) { CoreFood.calorieGoal(legacy) } ?: 0.0
    }
    fun save() {
        val kcal = fixed
        // The preference is only the backup's echo (settings.json still carries the goal for older apps).
        prefs.edit().putFloat("food.goal.kcal", kcal.toFloat()).putFloat("food.goal.proteinPercent", protein.toFloat())
            .putFloat("food.goal.carbsPercent", carbs.toFloat()).putFloat("food.goal.fatPercent", fat.toFloat()).apply()
        scope.launch(Dispatchers.IO) { CoreFood.setCalorieGoal(kcal) }
    }
    val total = (protein + carbs + fat).roundToInt()
    ForgeTitledCard(stringResource(R.string.food_goals), stringResource(if (fixed > 0) R.string.food_goal_fixed_note else R.string.food_goal_plan_note) +
        if (total != 100) " " + stringResource(R.string.food_goal_scaled, total) else "") {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.food_goal_fixed), style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
            Switch(fixed > 0, { on -> fixed = if (on) maxOf(fixed, 2_000.0) else 0.0; save() })
        }
        if (fixed > 0) GoalStepper(stringResource(R.string.food_goal_kcal), "${kcalText(fixed)} kcal",
                                   { fixed = maxOf(1_200.0, fixed - 50); save() }, { fixed = minOf(6_000.0, fixed + 50); save() })
        GoalStepper(stringResource(R.string.food_protein), "${protein.roundToInt()} %", { protein = maxOf(10.0, protein - 5); save() }, { protein = minOf(40.0, protein + 5); save() })
        GoalStepper(stringResource(R.string.food_carbs), "${carbs.roundToInt()} %", { carbs = maxOf(20.0, carbs - 5); save() }, { carbs = minOf(65.0, carbs + 5); save() })
        GoalStepper(stringResource(R.string.food_fat), "${fat.roundToInt()} %", { fat = maxOf(15.0, fat - 5); save() }, { fat = minOf(45.0, fat + 5); save() })
    }
}

@Composable
private fun GoalStepper(title: String, value: String, minus: () -> Unit, plus: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(title, style = Forge.type.body, color = Forge.colors.text, modifier = Modifier.weight(1f))
        TextButton(onClick = minus) { Text("−", style = Forge.type.headline, color = Forge.colors.accent) }
        Text(value, style = Forge.type.bodyNumber, color = Forge.colors.text)
        TextButton(onClick = plus) { Text("+", style = Forge.type.headline, color = Forge.colors.accent) }
    }
}

/** The fixed add button's height; the page keeps this much room, and its gaps, under its last row. */
private val FOOD_ADD_BUTTON_HEIGHT = 48.dp

/** Adding, right under the plate it fills, as iOS's `addButton`: in reach without scrolling to the meals. */
@Composable
private fun FoodAddButton(modifier: Modifier = Modifier, onClick: () -> Unit) {
    // Nutrition's sand, as iOS (owner, 2026-11-28: the app's blue read as foreign on the page).
    val fill = Forge.colors.nutritionAccent
    val ink = Forge.colors.onNutritionAccent
    Box(modifier.fillMaxWidth().navigationBarsPadding().padding(bottom = ForgeMetrics.space2), contentAlignment = Alignment.Center) {
        Row(Modifier.shadow(12.dp, CircleShape).heightIn(min = FOOD_ADD_BUTTON_HEIGHT).clip(CircleShape).background(fill)
                .clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = onClick)
                .padding(horizontal = 24.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Rounded.Add, null, tint = ink, modifier = Modifier.size(20.dp))
            Text(stringResource(R.string.food_add), style = Forge.type.headline, color = ink)
        }
    }
}

/** How much of the food photo's colour stays (iOS `FoodHeroPicture`'s `.saturation(0.7)`). */
private const val FOOD_HERO_SATURATION = 0.7f
