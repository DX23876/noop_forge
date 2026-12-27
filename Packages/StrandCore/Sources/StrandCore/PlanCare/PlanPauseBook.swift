import Foundation
import StrandTraining
import WhoopStore

// PlanPauseBook.swift: pausing the training, for every plan at once.
//
// A pause belongs to the wearer and not to one plan. It is stored once (`raceRecord`, kind `planPause`: no migration, part of a backup)
// and every reader asks for it here: the followed Training Studio plan (`StudioPlan.pauses`), the run and walk plan (`LadderPlanSync`), the
// weekdays of a strength plan (`PlannedWeek`), what the plans learn from kept days (`AthleteModelPass`) and the load of the last weeks
// (`TrainingLoadLanes`). The days of a pause are no missed days in any of them.
//
// Analysis migration required: no. The pause is the wearer's input.

public enum PlanPauseBook {
    public enum Refusal: String, Error, Codable, CaseIterable, Sendable {
        /// Another pause covers these days.
        case alreadyPaused
        /// The return lies before the first day off, or the first day lies too far back.
        case dates
        /// Fever or chest complaints: not before the wearer says a doctor has cleared it.
        case seeDoctor
        case notFound
    }

    /// The first day off may lie this far back ("I have been ill since Monday").
    public static let daysBack = 60

    // MARK: Reading

    /// Every pause, the oldest first.
    public static func all(_ store: WhoopStore) async -> [PlanPause] { (try? await pauses(store)) ?? [] }

    /// The same for whoever writes training days: a read that failed is an error there and not "no pause", or an ill wearer
    /// would find sessions.
    public static func pauses(_ store: WhoopStore) async throws -> [PlanPause] {
        try await store.raceRecords(.planPause).compactMap { RaceLibrary.read($0) as PlanPause? }.sorted { $0.from < $1.from }
    }

    /// The pause a page is about on `today`: the running one, else the next one planned, else the last one while its easier days last.
    public static func current(_ pauses: [PlanPause], today: String) -> PlanPause? {
        pauses.first { $0.covers(today) } ?? pauses.first { $0.from > today } ?? pauses.last { $0.easyUntil.map { $0 >= today } ?? false }
    }

    /// The days from `from` through `to` without training by the wearer's own word. A pause with named areas is not away: they train around it,
    /// unless their plan holds nothing else (`plan`): then it waits like in any other pause.
    public static func daysAway(_ pauses: [PlanPause], plan: StudioPlan? = nil, from: String, through to: String) -> Set<String> {
        let waiting = Set((plan?.pauses ?? []).filter { !$0.around }.map(\.pause.id))
        var out = Set<String>()
        for p in pauses where p.parts.isEmpty || waiting.contains(p.id) {
            var day = max(p.from, from)
            while day <= to, p.covers(day) { out.insert(day); day = StudioDay.add(day, 1) }
        }
        return out
    }

    public static func daysAway(store: WhoopStore, from: String, through to: String) async -> Set<String> {
        daysAway(await all(store), plan: try? await store.activeStudioPlan()?.plan, from: from, through: to)
    }

    /// The day a light week begins that the training advice should know of, nil when the pause asks for none.
    public static func lightFrom(_ pauses: [PlanPause], today: String) -> String? {
        pauses.last { p in p.parts.isEmpty && p.back.map { $0 <= today } ?? false && !p.wayBack.isEmpty }?.back
    }

    // MARK: What a page shows

    public struct State: Encodable, Sendable {
        public enum Phase: String, Encodable, Sendable { case planned, paused, wayBack, over }
        public enum Plan: String, Encodable, Sendable {
            /// No Training Studio plan is followed.
            case none
            /// The weeks wait for the return.
            case waits
            /// So short that no week has to wait.
            case goesOn
            /// The race keeps its date, so the weeks do too.
            case raceStays
            /// What does not load the injured area goes on.
            case around
        }
        public var pause: PlanPause
        public var phase: Phase
        public var plan: Plan
        /// The first session after the return.
        public var next: String?
        public var daysAway: Int
        public var ease: [PlanPause.Ease]
        public var easyUntil: String?
        /// So long away that a new look at the plan makes sense.
        public var rebuild: Bool
        /// Exercises whose muscles the app does not know: look at them yourself.
        public var unknownExercises: [String]
        /// For the phone's own status: `sick`, `injured` or `onBreak`.
        public var status: String { pause.reason == .ill ? "sick" : pause.reason == .injured ? "injured" : "onBreak" }
    }

    public static func state(_ p: PlanPause, plan: StudioPlan?, today: String) -> State {
        let phase: State.Phase = p.from > today ? .planned : p.covers(today) ? .paused : p.easyUntil.map { $0 >= today } ?? false ? .wayBack : .over
        let entry = plan?.pauses?.first { $0.pause.id == p.id }
        var kind = State.Plan.none
        var next: String?, unknown: [String] = []
        if let plan, let entry {
            kind = entry.around ? .around : entry.week != nil ? .waits : plan.goals.anchorEvent(today: p.from)?.dueDay != nil ? .raceStays : .goesOn
            if let back = p.back { next = plan.nextSession(after: StudioDay.add(max(back, today), -1))?.day }
            if entry.around {
                let ids = plan.datedWeek(plan.weekIndexOrNext(of: max(today, p.from))).flatMap { _, s -> [String] in if case .strength(let x) = s.content { return x.exercises.map(\.exerciseId) }; return [] }
                unknown = Set(ids).filter { !PlanPause.knows($0) }.sorted()
            }
        }
        let away = p.days(until: today)
        return State(pause: p, phase: phase, plan: kind, next: next, daysAway: away, ease: p.seeDoctor ? [] : p.wayBack, easyUntil: p.seeDoctor ? nil : p.easyUntil,
                     rebuild: away >= PlanPause.rebuildDays, unknownExercises: unknown)
    }

    public static func read(_ store: WhoopStore, today: String) async -> State? {
        guard let p = current(await all(store), today: today) else { return nil }
        return state(p, plan: try? await store.activeStudioPlan()?.plan, today: today)
    }

    // MARK: Changing

    static func checked(_ p: PlanPause, among all: [PlanPause], today: String, cleared: Bool = false) throws -> PlanPause {
        var p = p
        // Fever or chest complaints stay until a doctor has cleared them (`end`), whatever else is changed about the pause.
        if !cleared, all.contains(where: { $0.id == p.id && $0.seeDoctor }) {
            guard p.back == nil || p.seeDoctor else { throw Refusal.seeDoctor }
            p.seeDoctor = true
        }
        // Nobody is told when to come back before it is cleared.
        if p.seeDoctor { p.back = nil }
        guard StudioDay.days(from: today, to: p.from).map({ $0 >= -daysBack }) ?? false, p.back.map({ $0 > p.from }) ?? true else { throw Refusal.dates }
        let clash = all.contains { q in q.id != p.id && (p.back.map { q.from < $0 } ?? true) && (q.back.map { p.from < $0 } ?? true) }
        guard !clash else { throw Refusal.alreadyPaused }
        return p
    }

    /// What a pause would do, writing nothing.
    public static func preview(_ p: PlanPause, store: WhoopStore, today: String, now: Int) async throws -> State {
        let p = try checked(p, among: try await pauses(store), today: today)
        return state(p, plan: (try? await store.activeStudioPlan()?.plan)?.pausing(p, now: now), today: today)
    }

    /// Begins a pause, or changes the one with this id.
    @discardableResult
    public static func set(_ p: PlanPause, store: WhoopStore, today: String, now: Int) async throws -> State {
        try await set(p, cleared: false, store: store, today: today, now: now)
    }

    private static func set(_ p: PlanPause, cleared: Bool, store: WhoopStore, today: String, now: Int) async throws -> State {
        let p = try checked(p, among: try await pauses(store), today: today, cleared: cleared)
        try await RaceLibrary.write(.planPause, id: p.id, p, store: store, now: now)
        let plan = try await lay(store: store, from: p.from, back: p.back, today: today, now: now) { $0.pausing(p, now: now) }
        return state(p, plan: plan, today: today)
    }

    /// "I am back": training goes on from `back` (nil: today). `cleared` says that a doctor has cleared a pause that asked for one.
    @discardableResult
    public static func end(id: String, back: String? = nil, cleared: Bool = false, store: WhoopStore, today: String, now: Int) async throws -> State? {
        guard var p = try await pauses(store).first(where: { $0.id == id }) else { throw Refusal.notFound }
        guard !p.seeDoctor || cleared else { throw Refusal.seeDoctor }
        p.seeDoctor = false
        let day = back ?? today
        // Back on the first day off, or before it began: there was no pause.
        guard day > p.from else { try await undo(id: id, store: store, today: today, now: now); return nil }
        p.back = day
        return try await set(p, cleared: true, store: store, today: today, now: now)
    }

    /// Takes a pause back as if it had never been set.
    public static func undo(id: String, store: WhoopStore, today: String, now: Int) async throws {
        try await store.deleteRaceRecord(.planPause, id: id)
        _ = try await lay(store: store, from: today, back: nil, today: today, now: now) { $0.unpausing(id: id, now: now) }
    }

    /// Writes the followed plan with the change and lays its days anew. The open days from the first day off on go: they were not missed.
    /// Open days between the return and today were missed and stay so.
    private static func lay(store: WhoopStore, from: String, back: String?, today: String, now: Int, _ change: (StudioPlan) -> StudioPlan) async throws -> StudioPlan? {
        for source in [PlannedDay.Source.runPlan, .walkPlan] {
            let pauses = try await pauses(store)
            let ids = try await store.plannedDays(from: from, to: "9999-12-31", source: source).filter { $0.status.isOpen && holds($0.day, source, pauses) }.map(\.id)
            if !ids.isEmpty { try await store.deletePlannedDays(ids: ids) }
        }
        guard let plan = try await store.activeStudioPlan()?.plan else { return nil }
        let out = change(plan)
        try await store.saveStudioPlan(out)
        let gone = try await store.plannedDays(from: from, to: "9999-12-31", source: .studio)
            .filter { StudioMaterialize.belongs($0, to: plan.id) && $0.status.isOpen && ($0.day >= today || $0.day < (back ?? "9999-12-31")) }
        try await store.deletePlannedDays(ids: gone.map(\.id))
        try await StudioPlanSync.refresh(store: store, today: today, now: now)
        return out
    }

    /// Whether a run or walk plan holds still on `day`: in every pause but one around an area running does not load.
    public static func holds(_ day: String, _ source: PlannedDay.Source, _ pauses: [PlanPause]) -> Bool {
        pauses.contains { p in p.covers(day) && (p.parts.isEmpty || p.loads(source == .walkPlan ? .walking : .running)) }
    }

    // MARK: The areas

    /// The wearer's spared areas with those of this pause (`BodyCare.settingsKey`): the strength planner and the swaps read them there, and the
    /// app asks after two weeks whether it still hurts.
    public static func marks(_ p: PlanPause, in stored: [BodyCare.Mark], today: String) -> [BodyCare.Mark] {
        let active = Set(BodyCare.active(stored, today: today).map(\.part))
        return p.parts.isEmpty ? stored : BodyCare.marking(active.union(p.parts), in: stored, today: today)
    }
}
