package com.noop.core

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject

/**
 * Fork (DX23876): what stands around the goals on their page (`CoreGoalBoard` in NoopCore), the editor of an own daily
 * goal, the workout still to be placed and the journey page's plan. Every word and rule is the shared core's; the
 * iPhone's `GoalActionEditorView`, `GoalWorkoutAttributionSheet` and `JourneyView` read the same ones. Blocking.
 */
object CoreGoalActions {
    data class Daily(val id: String, val title: String, val subtitle: String, val value: String, val kind: String,
                     val isDone: Boolean, val fraction: Double?, val note: String?, val tickDay: String?)
    data class Start(val slot: String, val text: String, val usual: String)
    data class Next(val goalId: String, val value: Double, val text: String)
    data class Review(val period: String, val delta: String?, val sentence: String?, val next: List<Next>)
    data class Ended(val id: String, val period: String, val title: String, val line: String)
    data class Question(val key: String, val text: String)
    data class Board(val own: List<Daily>, val slots: List<Daily>, val water: Daily?, val start: List<Start>,
                     val offersSteps: Boolean, val reviews: List<Review>, val ended: List<Ended>, val question: Question?)

    /** The editor's state, sent back unchanged but for what the wearer changed (`GoalActionForm`). */
    data class Form(
        val kind: String, val title: String, val steps: Int, val sleepHours: Double, val activeKcal: Int,
        val workout: String, val hasMinimum: Boolean, val minimumMinutes: Int, val daily: Boolean, val weekdays: List<Int>,
        val goalIds: List<String>, val runs: String, val endsOn: String?, val showsAsRing: Boolean,
        val fromJournal: Boolean, val journalQuestion: String, val journalWantsYes: Boolean,
    ) {
        /** As `GoalActionForm.canSave`; the core checks it again before it stores anything. */
        val canSave: Boolean get() = title.isNotBlank() && (daily || weekdays.isNotEmpty()) &&
            !(kind == "manual" && fromJournal && journalQuestion.isEmpty())

        fun json(): String = JSONObject().put("kind", kind).put("title", title).put("steps", steps)
            .put("sleepHours", sleepHours).put("activeKcal", activeKcal).put("workout", workout)
            .put("hasMinimum", hasMinimum).put("minimumMinutes", minimumMinutes).put("daily", daily)
            .put("weekdays", JSONArray(weekdays)).put("goalIds", JSONArray(goalIds)).put("runs", runs)
            .apply { if (endsOn != null) put("endsOn", endsOn) }
            .put("showsAsRing", showsAsRing).put("fromJournal", fromJournal)
            .put("journalQuestion", journalQuestion).put("journalWantsYes", journalWantsYes).toString()
    }
    data class GoalChoice(val id: String, val title: String, val selected: Boolean)
    data class Sport(val id: String, val name: String)
    data class Editor(val form: Form, val goals: List<GoalChoice>, val sports: List<Sport>, val isNew: Boolean)
    data class Placement(val key: String, val sport: String, val startTs: Long, val goals: List<GoalChoice>)

    internal fun board(o: JSONObject): Board {
        fun daily(x: JSONObject) = Daily(x.getString("id"), x.getString("title"), x.optString("subtitle"), x.optString("value"),
            x.optString("kind"), x.optBoolean("isDone"), x.number("fraction"), x.text("note"), x.text("tickDay"))
        return Board(
            own = o.optJSONArray("own").items().map(::daily), slots = o.optJSONArray("slots").items().map(::daily),
            water = o.optJSONObject("water")?.let(::daily),
            start = o.optJSONArray("start").items().map { Start(it.getString("slot"), it.getString("text"), it.optString("usual")) },
            offersSteps = o.optBoolean("offersSteps"),
            reviews = o.optJSONArray("reviews").items().map { r ->
                Review(r.getString("period"), r.text("delta"), r.text("sentence"),
                       r.optJSONArray("next").items().map { Next(it.getString("goalId"), it.getDouble("value"), it.getString("text")) })
            },
            ended = o.optJSONArray("ended").items().map {
                Ended(it.getString("id"), it.getString("period"), it.getString("title"), it.optString("line"))
            },
            question = o.optJSONObject("question")?.let { Question(it.getString("key"), it.getString("text")) },
        )
    }

    fun editor(context: Context, dismissedWorkouts: List<String>, id: String?): Editor? {
        val o = read("goals.action.edit", args(context, dismissedWorkouts).apply { if (id != null) put("id", id) }) ?: return null
        return Editor(form(o.getJSONObject("form")), choices(o),
                      o.optJSONArray("sports").items().map { Sport(it.getString("id"), it.getString("name")) }, o.optBoolean("isNew"))
    }

    /** A form out of what [Form.json] wrote, or the core. */
    fun form(f: JSONObject): Form {
        val days = f.optJSONArray("weekdays")
        return Form(
            kind = f.getString("kind"), title = f.optString("title"), steps = f.optInt("steps", 10_000),
            sleepHours = f.optDouble("sleepHours", 7.5), activeKcal = f.optInt("activeKcal", 500),
            workout = f.optString("workout"), hasMinimum = f.optBoolean("hasMinimum", true),
            minimumMinutes = f.optInt("minimumMinutes", 20), daily = f.optBoolean("daily", true),
            weekdays = if (days == null) (1..7).toList() else (0 until days.length()).map { days.getInt(it) },
            goalIds = f.optJSONArray("goalIds").texts(), runs = f.optString("runs", "ongoing"), endsOn = f.text("endsOn"),
            showsAsRing = f.optBoolean("showsAsRing", true), fromJournal = f.optBoolean("fromJournal"),
            journalQuestion = f.optString("journalQuestion"), journalWantsYes = f.optBoolean("journalWantsYes", true),
        )
    }

    /** The goals this one serves by its kind and name ("Use local suggestions"). */
    fun suggestedGoals(form: Form): List<String> {
        if (!SwiftCore.available) return emptyList()
        val json = SwiftCore.call("goals.action.suggest", JSONObject().put("form", form.json()).toString()) ?: return emptyList()
        return runCatching { JSONArray(json).texts() }.getOrDefault(emptyList())
    }

    fun save(id: String?, form: Form): CoreGoals.Change =
        change("goals.action.save", JSONObject().put("form", form.json()).apply { if (id != null) put("id", id) })

    fun delete(id: String): CoreGoals.Change = change("goals.action.delete", JSONObject().put("id", id))

    /** The answer to the proposed first daily goals: [slots] are set, and it is not asked again. */
    fun start(context: Context, dismissedWorkouts: List<String>, slots: List<String>): CoreGoals.Change =
        change("goals.action.start", args(context, dismissedWorkouts).put("slots", JSONArray(slots)))

    fun placement(context: Context, dismissedWorkouts: List<String>, key: String): Placement? {
        val o = read("goals.placement", args(context, dismissedWorkouts).put("key", key)) ?: return null
        return Placement(o.getString("key"), o.getString("sport"), o.getLong("startTs"), choices(o))
    }

    /** Which goals the workout served; none is the explicit "supports none of these". */
    fun place(context: Context, dismissedWorkouts: List<String>, key: String, goals: List<String>): CoreGoals.Change =
        change("goals.place", args(context, dismissedWorkouts).put("key", key).put("goals", JSONArray(goals)))

    // MARK: The journey page (`CoreGoalJourney`)

    data class Progress(val fraction: Double?, val line: String?, val count: String, val explanation: String,
                        val canLog: Boolean, val placeholder: String)
    data class Waypoint(val id: String, val value: Double, val unit: String, val text: String, val day: String, val date: String,
                        val isReached: Boolean, val isNext: Boolean, val isEdited: Boolean, val reachedOn: String?)
    data class Week(val label: String, val state: String, val spoken: String, val isCurrent: Boolean)
    data class Weeks(val streak: Int, val best: Int, val planDone: Int, val planTotal: Int, val actionsDone: Int,
                     val actionsTotal: Int, val weeks: List<Week>, val explanation: String)
    data class Line(val title: String, val text: String)
    data class Planned(val title: String, val status: String, val state: String, val day: String, val isAhead: Boolean)
    data class Journey(
        val progress: Progress?, val course: String?, val route: List<Waypoint>, val trend: Line?, val trendExplanation: String,
        val weeks: Weeks?, val reached: List<Line>, val next: String?, val reachedExplanation: String,
        val readiness: Line?, val readinessExplanation: String, val planned: List<Planned>,
    )

    fun journey(context: Context, dismissedWorkouts: List<String>, id: String, effortScale: String): Journey? =
        read("coach.goalJourney", args(context, dismissedWorkouts).put("goalId", id).put("effortScale", effortScale))
            ?.let(::parseJourney)

    internal fun parseJourney(o: JSONObject): Journey {
        fun line(x: JSONObject) = Line(x.getString("title"), x.getString("text"))
        return Journey(
            progress = o.optJSONObject("progress")?.let {
                Progress(it.number("fraction"), it.text("line"), it.getString("count"), it.getString("explanation"),
                         it.optBoolean("canLog"), it.optString("placeholder"))
            },
            course = o.text("course"),
            route = o.optJSONArray("route").items().map {
                Waypoint(it.getString("id"), it.getDouble("value"), it.optString("unit"), it.getString("text"), it.getString("day"),
                         it.getString("date"), it.optBoolean("isReached"), it.optBoolean("isNext"), it.optBoolean("isEdited"),
                         it.text("reachedOn"))
            },
            trend = o.optJSONObject("trend")?.let(::line), trendExplanation = o.optString("trendExplanation"),
            weeks = o.optJSONObject("weeks")?.let { w ->
                Weeks(w.optInt("streak"), w.optInt("best"), w.optInt("planDone"), w.optInt("planTotal"), w.optInt("actionsDone"),
                      w.optInt("actionsTotal"),
                      w.optJSONArray("weeks").items().map {
                          Week(it.getString("label"), it.getString("state"), it.optString("spoken"), it.optBoolean("isCurrent"))
                      }, w.optString("explanation"))
            },
            reached = o.optJSONArray("reached").items().map(::line), next = o.text("next"),
            reachedExplanation = o.optString("reachedExplanation"),
            readiness = o.optJSONObject("readiness")?.let(::line), readinessExplanation = o.optString("readinessExplanation"),
            planned = o.optJSONArray("planned").items().map {
                Planned(it.getString("title"), it.getString("status"), it.optString("state"), it.getString("day"), it.optBoolean("isAhead"))
            },
        )
    }

    /** [action] "move" (with [value] in the shown unit and [day]), "remove" or "reset" (the whole route). */
    fun waypoint(goalId: String, action: String, waypoint: String? = null, value: Double? = null, day: String? = null): CoreGoals.Change =
        change("coach.goalWaypoint", JSONObject().put("goalId", goalId).put("action", action).apply {
            if (waypoint != null) put("waypoint", waypoint)
            if (value != null) put("value", value)
            if (day != null) put("day", day)
        })

    /** Something the wearer did for the goal today, kept in the plan book as done. */
    fun log(goalId: String, text: String): CoreGoals.Change =
        change("coach.goalLog", JSONObject().put("goalId", goalId).put("text", text))

    // MARK: Wire

    private fun args(context: Context, dismissedWorkouts: List<String>): JSONObject {
        // The body-measurement unit, so the core shows weights in kg or lb as this phone does.
        CorePrefs.writeBodyUnit(context)
        return JSONObject(CoreGoals.settings(context, dismissedWorkouts))
    }

    private fun read(op: String, args: JSONObject): JSONObject? {
        if (!SwiftCore.available) return null
        val json = SwiftCore.call(op, args.toString()) ?: return null
        if (json == "null") return null
        return runCatching { JSONObject(json) }.getOrNull()?.takeIf { !it.has("error") }
    }

    private fun change(op: String, args: JSONObject): CoreGoals.Change {
        if (!SwiftCore.available) return CoreGoals.Change(false, "unavailable")
        val json = SwiftCore.call(op, args.toString()) ?: return CoreGoals.Change(false, "unavailable")
        val o = runCatching { JSONObject(json) }.getOrNull() ?: return CoreGoals.Change(false, "unavailable")
        if (o.optBoolean("ok")) CoreShadow.noteDataChanged()
        return CoreGoals.Change(o.optBoolean("ok"), o.text("error"))
    }

    private fun choices(o: JSONObject): List<GoalChoice> = o.optJSONArray("goals").items().map {
        GoalChoice(it.getString("id"), it.getString("title"), it.optBoolean("selected"))
    }

    private fun JSONArray?.items(): List<JSONObject> = if (this == null) emptyList() else (0 until length()).map { getJSONObject(it) }
    private fun JSONArray?.texts(): List<String> = if (this == null) emptyList() else (0 until length()).map { getString(it) }
    private fun JSONObject.text(key: String): String? = if (has(key) && !isNull(key)) getString(key) else null
    private fun JSONObject.number(key: String): Double? = if (has(key) && !isNull(key)) getDouble(key) else null
}
