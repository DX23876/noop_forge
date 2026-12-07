package com.noop.core

import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate

/**
 * Training plans through the shared core (`CorePlans` in NoopCore): the plans the wearer holds, what each
 * one amounts to in a week, the ready-made ones, the builder, the blocks a plan has run, and a session kept
 * as a routine.
 *
 * Nothing here decides anything. Which plan may be followed, how a plan is built, what a week adds up to and
 * what stands out about it are all the core's answers, so this and the Apple app say the same thing rather
 * than agreeing by accident. Blocking; call off the main thread.
 */
object CorePlans {

    data class Routine(val id: String, val title: String, val exerciseCount: Int, val minutes: Int,
                       /** ISO weekdays, Monday 1. */
                       val weekdays: List<Int>)

    data class Block(val weeks: Int, val progression: String, val deloadInFinalWeek: Boolean,
                     val deloadEveryWeeks: Int?, val deloadFactor: Double,
                     /** Null while the plan rests: a plan nobody follows has no week to report. */
                     val week: Int?, val isDeload: Boolean, val isFinished: Boolean)

    data class Plan(val id: String, val title: String, val kind: String, val notes: String?,
                    val isActive: Boolean, val sessionsPerWeek: Int?, val cardioMinutesPerWeek: Int?,
                    val originKind: String, val originName: String?, val originAttribution: String?,
                    val block: Block?, val routines: List<Routine>,
                    /** Weekday (ISO, Monday 1) to the routine ids planned on it. */
                    val days: Map<Int, List<String>>,
                    /** The goal with its urgency and the if-then plan (Q46), in the core's words. */
                    val goalLine: String? = null, val ifThenLine: String? = null,
                    /** Last week in two sentences (Q46), for a followed plan. */
                    val weekReview: List<String> = emptyList()) {
        val dayCount get() = days.count { it.value.isNotEmpty() }
    }

    /** One thing that stood out, with the figures it compared. The wording is the screen's. */
    data class Finding(val kind: String, val region: String? = null, val weeklySets: Double? = null,
                       val usualWeeklySets: Double? = null, val firstWeekday: Int? = null,
                       val secondWeekday: Int? = null, val routineId: String? = null,
                       val minutes: Int? = null, val askedMinutes: Int? = null)

    data class Review(val setsByRegion: Map<String, Double>, val minutesByRoutine: Map<String, Int>,
                      val sessionsPerWeek: Int, val findings: List<Finding>)

    data class Template(val id: String, val title: String, val summary: String, val daysPerWeek: Int,
                        val requiredEquipment: List<String>, val sourceName: String?,
                        val sourceAttribution: String?)

    data class BlockRun(val id: String, val startedOn: String, val endedOn: String?, val outcome: String,
                        val plannedSessions: Int?, val doneSessions: Int, val daysTrained: Int,
                        val workSets: Int, val loadKg: Double, val unpricedWorkSets: Int,
                        val deltaWorkSets: Int?, val deltaLoadKg: Double?, val strength: BlockStrength? = null)

    /** The strength half of a block's report (Q27), the iPhone's `BlockStrengthText.readout`. */
    data class BlockStrength(val title: String, val headline: String, val direction: String,
                             val lifts: List<BlockLift>, val suggestion: String, val protein: String?)
    data class BlockLift(val name: String, val text: String, val direction: String)


    data class SetPlan(val id: String, val phase: String, val weightKg: Double?, val repsMin: Int?,
                       val repsMax: Int?, val durationS: Int?) {
        val isWarmup get() = phase == "warmup"
    }

    data class Progression(val policy: String, val weightIncrementKg: Double, val repsMin: Int,
                           val repsMax: Int, val failuresBeforeDeload: Int)

    data class RoutineExerciseDetail(val id: String, val exerciseId: String, val title: String,
                                     val mode: String, val restSeconds: Int, val warmupRestSeconds: Int?,
                                     val supersetId: String?, val note: String?,
                                     /** Null when the exercise follows the routine's own default. */
                                     val progression: Progression?, val sets: List<SetPlan>) {
        val workSets get() = sets.count { !it.isWarmup }
    }

    data class RoutineDetail(val id: String, val title: String, val notes: String?, val planId: String?,
                             val planTitle: String?, val weekdays: List<Int>, val minutes: Int,
                             val defaultProgression: Progression, val excludeFromProgression: Boolean,
                             val exercises: List<RoutineExerciseDetail>)

    data class Snapshot(val plans: List<Plan>, val templates: List<Template>) {
        val activeStrength get() = plans.firstOrNull { it.isActive && it.kind == "strength" }
    }

    data class PreviewRoutine(val title: String, val minutes: Int, val lines: List<String>,
                              val entries: List<PreviewEntry> = emptyList(), val shownTitle: String = title)

    /** One exercise card on the board: why it is there and the slot a swap pins (`PlanReason`, `PlanPin`). */
    data class PreviewEntry(val exerciseId: String, val name: String, val sets: String, val reason: String?,
                            val pattern: String?, val occurrence: Int?,
                            val primary: List<String> = emptyList(), val secondary: List<String> = emptyList())

    /** An exercise the wearer chose on the board, kept through every rebuild (`PlanPin`). */
    data class Pin(val pattern: String, val occurrence: Int, val exerciseId: String)

    /** The guided way (`PlanIntake`): the cards still to ask, when the plan shows, the prefill and the levers. */
    data class Intake(val cards: List<String>, val planVisibleAfter: Int, val daysPerWeek: Int, val minutes: Int,
                      val experience: String, val levers: List<String>, val regions: Map<String, String>)

    /** A plan the builder produced that nobody has saved yet. */
    data class Preview(val title: String, val routines: List<PreviewRoutine>, val review: Review,
                       /** The weekly hard-set range for the plan's experience and its sentence (Q21, Q22). */
                       val volumeRange: IntRange? = null, val volumeNote: String? = null)

    private fun call(op: String, args: JSONObject = JSONObject()): String? =
        if (SwiftCore.available) SwiftCore.call(op, args.toString()) else null

    private fun today(): String = LocalDate.now().toString()

    // MARK: Reads

    fun snapshot(): Snapshot? =
        call("plans.snapshot", JSONObject().put("day", today()))?.let { json ->
            runCatching {
                val o = JSONObject(json)
                Snapshot(o.optJSONArray("plans").objects().map(::parsePlan),
                         o.optJSONArray("templates").objects().map(::parseTemplate))
            }.getOrNull()
        }

    /** What a plan amounts to in a week. [minutes] is what the wearer said a session may take, if anything. */
    fun review(planId: String, minutes: Int? = null): Review? =
        call("plans.review", JSONObject().put("id", planId)
            .apply { if (minutes != null) put("minutes", minutes) })
            ?.let { json -> runCatching { parseReview(JSONObject(json)) }.getOrNull() }

    fun blockRuns(planId: String, weightKg: Double? = null): List<BlockRun> =
        call("plans.blockRuns", JSONObject().put("id", planId).put("day", today())
            .apply { if (weightKg != null && weightKg > 0) put("weightKg", weightKg) })
            ?.let { json ->
                runCatching { JSONArray(json).objects().map(::parseRun) }.getOrNull()
            } ?: emptyList()

    // MARK: Writes

    /**
     * Creates or edits a plan. Only the fields given are changed, so a rename sends a title alone.
     * Returns the plan's id.
     */
    fun save(id: String? = null, title: String? = null, kind: String? = null, notes: String? = null,
             sessionsPerWeek: Int? = null, cardioMinutesPerWeek: Int? = null,
             blockWeeks: Int? = null, deloadInFinalWeek: Boolean? = null, deloadEveryWeeks: Int? = null,
             blockProgression: String? = null, clearBlock: Boolean = false,
             targets: Boolean = false): String? {
        val args = JSONObject()
        if (id != null) args.put("id", id)
        if (title != null) args.put("title", title)
        if (kind != null) args.put("kind", kind)
        if (notes != null) args.put("notes", notes)
        if (targets) {
            args.put("sessionsPerWeek", sessionsPerWeek ?: JSONObject.NULL)
            args.put("cardioMinutesPerWeek", cardioMinutesPerWeek ?: JSONObject.NULL)
        }
        // A block is only touched when the caller says so: `clearBlock` removes it, a week count sets it.
        if (clearBlock) args.put("blockWeeks", 0)
        else if (blockWeeks != null) {
            args.put("blockWeeks", blockWeeks)
            if (deloadInFinalWeek != null) args.put("deloadInFinalWeek", deloadInFinalWeek)
            args.put("deloadEveryWeeks", deloadEveryWeeks ?: JSONObject.NULL)
            if (blockProgression != null) args.put("blockProgression", blockProgression)
        }
        return call("plans.save", args)?.let {
            runCatching { JSONObject(it).optString("id").ifEmpty { null } }.getOrNull()
        }
    }

    /** Takes a plan up. The day is this device's own, which is what a block counts from. */
    fun activate(id: String): Boolean =
        call("plans.activate", JSONObject().put("id", id).put("day", today()))?.contains("true") == true

    /** Runs a followed plan's block again from today (the block report's "carry on", Q46). */
    fun restartBlock(id: String): Boolean =
        call("plans.restartBlock", JSONObject().put("id", id).put("day", today()))?.contains("true") == true

    fun deactivate(id: String): Boolean =
        call("plans.deactivate", JSONObject().put("id", id).put("day", today()))?.contains("true") == true

    fun delete(id: String): Boolean =
        call("plans.delete", JSONObject().put("id", id))?.contains("true") == true

    fun duplicate(id: String, title: String): String? =
        call("plans.duplicate", JSONObject().put("id", id).put("title", title))?.let {
            runCatching { JSONObject(it).optString("id").ifEmpty { null } }.getOrNull()
        }

    /**
     * Builds a plan from the wearer's answers. With [save] false it is only shown, which is what the
     * wizard's preview is: nothing is written until they say so.
     */
    fun build(daysPerWeek: Int, equipment: List<String>, experience: String, emphasis: String,
              minutes: Int, weightStepKg: Double, blockWeeks: Int? = null, title: String? = null,
              save: Boolean = false, activate: Boolean = false, goal: String? = null, dueDay: String? = null,
              important: Boolean = false, cue: String? = null, place: String? = null,
              focus: List<String> = emptyList(), spare: List<String> = emptyList(),
              pins: List<Pin> = emptyList(), equipmentProfiles: String? = null): Preview? {
        val args = JSONObject()
            .put("daysPerWeek", daysPerWeek).put("equipment", JSONArray(equipment))
            .put("experience", experience).put("emphasis", emphasis)
            .put("minutes", minutes).put("weightStepKg", weightStepKg)
            .put("save", save).put("activate", activate).put("day", today())
        if (blockWeeks != null) args.put("blockWeeks", blockWeeks)
        if (title != null) args.put("title", title)
        goal?.let { args.put("goal", it).put("important", important) }
        dueDay?.let { args.put("dueDay", it) }
        cue?.let { args.put("cue", it) }
        place?.let { args.put("place", it) }
        args.put("focus", JSONArray(focus)).put("spare", JSONArray(spare))
        // With the saved profiles the core turns a picked place into its equipment (`PlanIntake.equipment`).
        if (place != null && equipmentProfiles != null) args.put("usePlace", true).put("profiles", equipmentProfiles)
        args.put("pins", JSONArray(pins.map {
            JSONObject().put("pattern", it.pattern).put("occurrence", it.occurrence).put("exerciseId", it.exerciseId)
        }))
        return call("plans.build", args)?.let { json ->
            runCatching {
                val o = JSONObject(json)
                if (o.has("error")) return@runCatching null
                Preview(o.optString("title"),
                        o.optJSONArray("routines").objects().map {
                            PreviewRoutine(it.optString("title"), it.optInt("minutes"),
                                           it.optJSONArray("lines").strings(),
                                           it.optJSONArray("entries").objects().map { e ->
                                               PreviewEntry(e.optString("exerciseId"), e.optString("name"),
                                                            e.optString("sets"), e.optStringOrNull("reason"),
                                                            e.optStringOrNull("pattern"), e.optIntOrNull("occurrence"),
                                                            e.optJSONArray("primary").strings(),
                                                            e.optJSONArray("secondary").strings())
                                           },
                                           it.optString("shownTitle").ifEmpty { it.optString("title") })
                        },
                        parseReview(o.getJSONObject("review")),
                        o.optJSONArray("volumeRange")?.takeIf { it.length() == 2 }?.let { it.getInt(0)..it.getInt(1) },
                        o.optString("volumeNote").takeIf { o.has("volumeNote") && !o.isNull("volumeNote") })
            }.getOrNull()
        }
    }

    /** The guided way's and the board's words, from the catalogue the iPhone reads (`plans.boardTexts`). */
    fun boardTexts(): Map<String, String> =
        call("plans.boardTexts")?.let { json ->
            runCatching { JSONObject(json).let { o -> o.keys().asSequence().associateWith { o.optString(it) } } }.getOrNull()
        }.orEmpty()

    /** The guided way from what the store knows plus Android's own settings (`plans.intake`). */
    fun intake(equipmentKnown: Boolean, healthAnswered: Boolean, hasEatingPlan: Boolean, detailed: Boolean,
               muscleIds: List<String>): Intake? =
        call("plans.intake", JSONObject().put("day", today()).put("equipmentKnown", equipmentKnown)
            .put("healthAnswered", healthAnswered).put("hasEatingPlan", hasEatingPlan).put("detailed", detailed)
            .put("muscleIds", JSONArray(muscleIds)))?.let { json ->
            runCatching {
                val o = JSONObject(json)
                val regions = o.optJSONObject("regions")
                Intake(o.optJSONArray("cards").strings(), o.optInt("planVisibleAfter"), o.optInt("daysPerWeek", 3),
                       o.optInt("minutes", 60), o.optString("experience", "beginner"), o.optJSONArray("levers").strings(),
                       regions?.keys()?.asSequence()?.associateWith { regions.optString(it) }.orEmpty())
            }.getOrNull()
        }

    /** The eating plan after the planner's eating card, to store under `food.plan`; null without a weight. */
    fun eatingGoal(goal: String, currentPlan: String?, weightKg: Double?): String? =
        call("plans.eatingGoal", JSONObject().put("goal", goal).put("day", today())
            .apply { currentPlan?.let { put("plan", it) }; weightKg?.let { put("weightKg", it) } })?.let { json ->
            runCatching { JSONObject(json).optString("plan").ifEmpty { null } }.getOrNull()
        }

    /** Other exercises for the same movement, by the logger's swap rule: (id, name). */
    fun swapOptions(exerciseId: String, equipment: List<String>): List<Pair<String, String>> =
        call("plans.swapOptions", JSONObject().put("exerciseId", exerciseId).put("equipment", JSONArray(equipment)))
            ?.let { json ->
                runCatching {
                    val a = JSONArray(json)
                    (0 until a.length()).mapNotNull { i -> a.optJSONArray(i)?.let { it.optString(0) to it.optString(1) } }
                }.getOrNull()
            }.orEmpty()

    /** The week strip of the guided way: ISO weekday (Monday 1) and the session's shown name, per training day. */
    fun weekShape(days: Int, emphasis: String): List<Pair<Int, String>> =
        call("plans.weekShape", JSONObject().put("days", days).put("emphasis", emphasis))
            ?.let { json ->
                runCatching {
                    val a = JSONArray(json)
                    (0 until a.length()).mapNotNull { i ->
                        a.optJSONArray(i)?.let { (it.optString(0).toIntOrNull() ?: return@let null) to it.optString(1) }
                    }
                }.getOrNull()
            }.orEmpty()

    /** Writes one of the ready-made plans, resting, and returns its id. */
    fun useTemplate(id: String, weightStepKg: Double): String? =
        call("plans.useTemplate", JSONObject().put("id", id).put("weightStepKg", weightStepKg))?.let {
            runCatching { JSONObject(it).optString("id").ifEmpty { null } }.getOrNull()
        }

    /** Keeps a session that has been done as a routine, in the plan the wearer picked. */
    fun routineFromWorkout(workoutId: String, title: String, planId: String?): Boolean =
        call("plans.routineFromWorkout", JSONObject().put("workoutId", workoutId).put("title", title)
            .apply { if (planId != null) put("planId", planId) })?.contains("true") == true

    // MARK: Parsing

    private fun parsePlan(o: JSONObject): Plan {
        val days = mutableMapOf<Int, List<String>>()
        o.optJSONObject("days")?.let { raw ->
            raw.keys().forEach { key ->
                key.toIntOrNull()?.let { days[it] = raw.optJSONArray(key).strings() }
            }
        }
        return Plan(
            o.getString("id"), o.optString("title"), o.optString("kind", "strength"),
            o.optStringOrNull("notes"), o.optBoolean("isActive"),
            o.optIntOrNull("sessionsPerWeek"), o.optIntOrNull("cardioMinutesPerWeek"),
            o.optString("originKind", "own"), o.optStringOrNull("originName"),
            o.optStringOrNull("originAttribution"),
            o.optJSONObject("block")?.let { b ->
                Block(b.optInt("weeks"), b.optString("progression", "none"),
                      b.optBoolean("deloadInFinalWeek"), b.optIntOrNull("deloadEveryWeeks"),
                      b.optDouble("deloadFactor", 0.9), b.optIntOrNull("week"),
                      b.optBoolean("isDeload"), b.optBoolean("isFinished"))
            },
            o.optJSONArray("routines").objects().map {
                Routine(it.getString("id"), it.optString("title"), it.optInt("exerciseCount"),
                        it.optInt("minutes"), it.optJSONArray("weekdays").ints())
            },
            days, o.optStringOrNull("goalLine"), o.optStringOrNull("ifThenLine"),
            o.optJSONArray("weekReview")?.strings().orEmpty())
    }

    /** The builder's experience preset from the strength log (Q16): the level and the sentence that says why. */
    fun experienceSuggestion(): Pair<String, String>? =
        call("plans.experienceSuggestion", JSONObject().put("day", today()))?.takeIf { it != "null" }?.let { json ->
            runCatching { JSONObject(json).let { it.getString("experience") to it.getString("line") } }.getOrNull()
        }

    /** The builder's goal, cue and place choices, as (raw, words); a goal also carries the emphasis it suggests. */
    data class IntentChoices(val goalTitle: String, val whenTitle: String, val note: String,
                             val goals: List<List<String>>, val cues: List<List<String>>, val places: List<List<String>>)

    fun intentChoices(): IntentChoices? = call("plans.intentChoices", JSONObject())?.let { json ->
        runCatching {
            val o = JSONObject(json)
            fun lists(k: String) = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.getJSONArray(it).strings() } }.orEmpty()
            IntentChoices(o.optString("goalTitle"), o.optString("whenTitle"), o.optString("note"),
                          lists("goals"), lists("cues"), lists("places"))
        }.getOrNull()
    }

    private fun parseTemplate(o: JSONObject) = Template(
        o.getString("id"), o.optString("title"), o.optString("summary"), o.optInt("daysPerWeek"),
        o.optJSONArray("requiredEquipment").strings(), o.optStringOrNull("sourceName"),
        o.optStringOrNull("sourceAttribution"))

    private fun parseReview(o: JSONObject): Review {
        val sets = mutableMapOf<String, Double>()
        o.optJSONObject("setsByRegion")?.let { raw -> raw.keys().forEach { sets[it] = raw.optDouble(it) } }
        val minutes = mutableMapOf<String, Int>()
        o.optJSONObject("minutesByRoutine")?.let { raw -> raw.keys().forEach { minutes[it] = raw.optInt(it) } }
        return Review(sets, minutes, o.optInt("sessionsPerWeek"),
                      o.optJSONArray("findings").objects().map {
                          Finding(it.optString("kind"), it.optStringOrNull("region"),
                                  it.optDoubleOrNull("weeklySets"), it.optDoubleOrNull("usualWeeklySets"),
                                  it.optIntOrNull("firstWeekday"), it.optIntOrNull("secondWeekday"),
                                  it.optStringOrNull("routineId"), it.optIntOrNull("minutes"),
                                  it.optIntOrNull("askedMinutes"))
                      })
    }

    private fun parseRun(o: JSONObject) = BlockRun(
        o.getString("id"), o.optString("startedOn"), o.optStringOrNull("endedOn"),
        o.optString("outcome", "running"), o.optIntOrNull("plannedSessions"), o.optInt("doneSessions"),
        o.optInt("daysTrained"), o.optInt("workSets"), o.optDouble("loadKg", 0.0),
        o.optInt("unpricedWorkSets"), o.optIntOrNull("deltaWorkSets"), o.optDoubleOrNull("deltaLoadKg"),
        o.optJSONObject("strength")?.let { st ->
            BlockStrength(st.optString("title"), st.optString("headline"), st.optString("direction"),
                          st.optJSONArray("lifts")?.objects()?.map { BlockLift(it.optString("name"), it.optString("text"),
                                                                                 it.optString("direction")) }.orEmpty(),
                          st.optString("suggestion"), st.optStringOrNull("protein"))
        })

    // MARK: One routine, in full

    /** Everything a routine holds, for the editor. */
    fun routine(id: String): RoutineDetail? =
        call("plans.routine", JSONObject().put("id", id))?.let { json ->
            runCatching {
                val o = JSONObject(json)
                if (o.has("error")) return@runCatching null
                RoutineDetail(
                    o.getString("id"), o.optString("title"), o.optStringOrNull("notes"),
                    o.optStringOrNull("planId"), o.optStringOrNull("planTitle"),
                    o.optJSONArray("weekdays").ints(), o.optInt("minutes"),
                    parseProgression(o.getJSONObject("defaultProgression")),
                    o.optBoolean("excludeFromProgression"),
                    o.optJSONArray("exercises").objects().map { e ->
                        RoutineExerciseDetail(
                            e.getString("id"), e.optString("exerciseId"), e.optString("title"),
                            e.optString("mode", "weight_reps"), e.optInt("restSeconds"),
                            e.optIntOrNull("warmupRestSeconds"), e.optStringOrNull("supersetId"),
                            e.optStringOrNull("note"),
                            e.optJSONObject("progression")?.let(::parseProgression),
                            e.optJSONArray("sets").objects().map { set ->
                                SetPlan(set.getString("id"), set.optString("phase", "work"),
                                        set.optDoubleOrNull("weightKg"), set.optIntOrNull("repsMin"),
                                        set.optIntOrNull("repsMax"), set.optIntOrNull("durationS"))
                            })
                    })
            }.getOrNull()
        }

    /** Creates a routine and gives back its id, so a screen can go on editing what it just made. */
    fun createRoutine(title: String, planId: String?): String? =
        call("plans.createRoutine", JSONObject().put("title", title)
            .apply { if (planId != null) put("planId", planId) })?.let {
            runCatching { JSONObject(it).optString("id").ifEmpty { null } }.getOrNull()
        }

    /**
     * One edit to a routine, applied and saved by the core.
     *
     * The screen names the operation and sends the values it changed; what a new set or a new exercise
     * starts out as is the core's decision, once, for both platforms.
     */
    fun editRoutine(op: String, routineId: String? = null, args: JSONObject = JSONObject()): Boolean {
        val payload = JSONObject().put("op", op)
        if (routineId != null) payload.put("routineId", routineId)
        args.keys().forEach { payload.put(it, args.get(it)) }
        return call("plans.editRoutine", payload)?.contains("true") == true
    }

    private fun parseProgression(o: JSONObject) = Progression(
        o.optString("policy", "off"), o.optDouble("weightIncrementKg", 2.5),
        o.optInt("repsMin", 6), o.optInt("repsMax", 10), o.optInt("failuresBeforeDeload", 3))

    private fun JSONArray?.objects(): List<JSONObject> =
        if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }

    private fun JSONArray?.strings(): List<String> =
        if (this == null) emptyList() else (0 until length()).map { getString(it) }

    private fun JSONArray?.ints(): List<Int> =
        if (this == null) emptyList() else (0 until length()).map { getInt(it) }

    private fun JSONObject.optStringOrNull(key: String): String? =
        if (isNull(key)) null else optString(key).ifEmpty { null }

    private fun JSONObject.optIntOrNull(key: String): Int? = if (isNull(key)) null else optInt(key)

    private fun JSONObject.optDoubleOrNull(key: String): Double? =
        if (isNull(key)) null else optDouble(key).takeIf { !it.isNaN() }
}
