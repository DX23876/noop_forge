import Foundation

// MARK: - The plan waits
//
// Ill, injured, travelling or something else: the wearer pauses the plan, with an end or without one. The plan waits, the days in
// between are no missed days, and the way back is gentle.
//
// How a Training Studio plan waits: the week that was interrupted stays where it was, without the days of the pause. The first week the
// wearer had not begun moves to their return, and every later one with it (`StudioPlan.weekStart`, `weekIndex(of:)`). Nothing in the plan
// is rewritten: the wait and the gentle days are laid over it when a week is read, so ending the pause earlier, later or taking
// it back is only another entry.
//
// - A race keeps its date, so a plan with one ahead cannot wait: its weeks go on by the calendar.
// - Injured, with the area named: the plan goes on with what does not load the area. When nothing is left of it, it waits.
//
// How gentle the return is. The pages of the published guidance could not be opened where this was written (the session's network does
// not reach them), so every number below is an assumption, apart from the week after seven days away, which the app decided earlier (Q73).
// The search results agree on the direction: no training with fever, a gradual return, and no fixed number of days for everybody.
//
// Analysis migration required: no. The pause is the wearer's input; nothing derived is stored.

public struct PlanPause: Codable, Equatable, Sendable, Identifiable {
    public enum Reason: String, Codable, CaseIterable, Sendable { case ill, injured, travelling, other }

    public var id: String
    public var reason: Reason
    /// The first day off.
    public var from: String
    /// The first day back; nil while the end is open.
    public var back: String?
    /// The areas an injury concerns.
    public var parts: [BodyCare.Part]
    /// Fever or chest complaints: the app says to see a doctor and nothing else, until the wearer says it is cleared.
    public var seeDoctor: Bool

    public init(id: String, reason: Reason, from: String, back: String? = nil, parts: [BodyCare.Part] = [], seeDoctor: Bool = false) {
        self.id = id; self.reason = reason; self.from = from; self.back = back; self.parts = reason == .injured ? parts : []; self.seeDoctor = seeDoctor
    }

    public func covers(_ day: String) -> Bool { day >= from && back.map { day < $0 } ?? true }

    /// Days off, up to the return or `today`.
    public func days(until today: String) -> Int { max(0, StudioDay.days(from: from, to: back ?? today) ?? 0) }

    // MARK: The way back

    /// Some days of easier training. `rounds` is how often a session is made lighter (`PlanAdaptation.lighter`): once leaves about
    /// three quarters of it, twice a little over half, always easy.
    public struct Ease: Codable, Equatable, Sendable {
        public var days: Int; public var rounds: Int
        public init(days: Int, rounds: Int) { self.days = days; self.rounds = rounds }
    }

    /// Days away from which looking at the plan anew makes sense. Assumption.
    public static let rebuildDays = 28
    /// After a short illness at least so many easy days, else as many as it lasted. Assumption.
    static let shortIllnessDays = 3

    /// The easier days after `days` off. An illness or injury is answered one step more gently than a holiday of the same length. Never more
    /// than three weeks: a longer one would no longer be this plan.
    public static func wayBack(_ reason: Reason, days: Int) -> [Ease] {
        let steps: [[Ease]] = [[], [Ease(days: 7, rounds: 1)], [Ease(days: 7, rounds: 2), Ease(days: 7, rounds: 1)], [Ease(days: 14, rounds: 2), Ease(days: 7, rounds: 1)]]
        guard days > 0 else { return [] }
        let step = days < PlanAdaptation.breakDays ? 0 : days < 14 ? 1 : days < rebuildDays ? 2 : 3
        switch reason {
        case .travelling, .other: return steps[step]
        case .injured: return steps[min(step + 1, 3)]
        case .ill: return step == 0 ? [Ease(days: max(shortIllnessDays, days), rounds: 1)] : steps[min(step + 1, 3)]
        }
    }

    public var wayBack: [Ease] { back.map { Self.wayBack(reason, days: days(until: $0)) } ?? [] }

    /// The last easier day, nil without any.
    public var easyUntil: String? {
        let n = wayBack.reduce(0) { $0 + $1.days }
        return back.flatMap { n > 0 ? StudioDay.add($0, n - 1) : nil }
    }

    /// How often a session of `day` is made lighter, 0 outside the way back.
    public func rounds(on day: String) -> Int {
        guard let back, var n = StudioDay.days(from: back, to: day), n >= 0 else { return 0 }
        for e in wayBack { if n < e.days { return e.rounds }; n -= e.days }
        return 0
    }

    // MARK: What loads an area

    /// The endurance sports that load an area. Assumption, on the careful side.
    static func loading(_ part: BodyCare.Part) -> Set<PlannedDay.Family> {
        let steps: Set<PlannedDay.Family> = [.running, .walking, .hiking]
        switch part {
        case .knee, .hip: return steps.union([.cycling, .rowing])
        case .ankle: return steps
        case .back: return [.running, .hiking, .rowing]
        case .shoulder, .neck: return [.swimming, .rowing]
        case .elbow, .wrist: return [.swimming, .rowing]
        }
    }

    /// What stays of a session when the named areas are left alone, nil when nothing does. An exercise counts by its first and further
    /// muscles, as everywhere (`BodyCare.spares`); one the app does not know the muscles of stays.
    public func around(_ s: StudioSession, library: [String: TrainingExercise] = [:]) -> StudioSession? {
        let marks = parts.map { BodyCare.Mark(part: $0, until: nil) }
        switch s.content {
        case .rest, .mobility, .fixed: return s
        case .strength(var st):
            let left = st.exercises.filter { ex in
                guard let a = PlanScheduler.anatomy(ex.exerciseId, library) else { return true }
                return !BodyCare.spares(primaryMuscle: a.primaryMuscleIds.first, secondary: Array(a.primaryMuscleIds) + Array(a.secondaryMuscleIds), active: marks)
            }
            guard !left.isEmpty else { return nil }
            guard left.count < st.exercises.count else { return s }
            var out = s
            out.minutes = max(1, Int((Double(s.minutes) * Double(left.count) / Double(st.exercises.count)).rounded()))
            st.exercises = left
            out.content = .strength(st)
            return out
        default:
            // Intervals of any kind and sports the app cannot place are left out.
            if s.family == .hiit || s.family == .other { return nil }
            return loads(s.family) ? nil : s
        }
    }

    public func loads(_ s: StudioSession) -> Bool { around(s) != s }

    public func loads(_ family: PlannedDay.Family) -> Bool { parts.contains { Self.loading($0).contains(family) } }

    /// Whether the app knows what an exercise loads.
    public static func knows(_ exerciseId: String) -> Bool { PlanScheduler.anatomy(exerciseId, [:]) != nil }
}

/// A pause as one Studio plan answers it.
public struct StudioPause: Codable, Equatable, Sendable {
    public var pause: PlanPause
    /// The first plan week that moves to the return, nil when the plan goes on by the calendar.
    public var week: Int?
    /// By how many weeks; nil while the end is open.
    public var weeks: Int?
    /// The plan goes on with what does not load the injured area.
    public var around: Bool
}

extension StudioPlan {

    // MARK: Reading

    private var waits: [(week: Int, weeks: Int?)] {
        (pauses ?? []).compactMap { p in p.week.map { ($0, p.weeks) } }.sorted { ($0.week, $0.weeks ?? .max) < ($1.week, $1.weeks ?? .max) }
    }

    /// Weeks the plan had waited by the time week `index` began.
    func waited(before index: Int) -> Int { waits.reduce(0) { $0 + ($1.week <= index ? $1.weeks ?? 0 : 0) } }

    /// The plan week of the calendar week `c` (counted from the start day), nil while the plan waits.
    func weekIndex(ofCalendarWeek c: Int) -> Int? {
        var gone = 0
        for w in waits {
            guard c >= w.week + gone else { break }
            guard let n = w.weeks, c >= w.week + gone + n else { return nil }
            gone += n
        }
        return c - gone
    }

    /// The plan week of `day`, or while the plan waits the one it goes on with; `totalWeeks` after its end, 0 before it starts.
    public func weekIndexOrNext(of day: String) -> Int {
        guard let d = StudioDay.days(from: startDay, to: day), d >= 0 else { return 0 }
        if let i = weekIndex(ofCalendarWeek: d / 7) { return min(i, totalWeeks) }
        var gone = 0
        for w in waits { if let n = w.weeks, d / 7 >= w.week + gone + n { gone += n } else { return min(w.week, totalWeeks) } }
        return totalWeeks
    }

    /// The pause that holds `day`, nil outside one.
    public func pause(on day: String) -> StudioPause? { pauses?.first { $0.pause.covers(day) } }

    /// The sessions of a week as pauses leave them: easier in the days after one.
    func afterPauses(_ sessions: [StudioSession], week index: Int) -> [StudioSession] {
        guard let pauses, !pauses.isEmpty, let first = StudioDay.weekday(startDay) else { return sessions }
        let start = weekStart(index)
        return sessions.map { s in
            guard !s.reasons.contains(.afterPause), !s.isRace, PlanAdaptation.movable(s) else { return s }
            // The run-walk programme takes an easier step of its ladder instead (`StudioRunWalk.advanced`).
            if runWalk != nil, s.id.hasPrefix(StudioRunWalk.idPrefix) { return s }
            let day = StudioDay.add(start, (s.weekday.rawValue - first.rawValue + 7) % 7)
            var out = s
            for p in pauses {
                let n = p.pause.rounds(on: day)
                // Whoever trained around an injury only comes back to what was left out.
                guard n > 0, !p.around || p.pause.loads(s) else { continue }
                for _ in 0..<n { out = PlanAdaptation.lighter(out) }
                out.reasons.append(.afterPause)
                break
            }
            return out
        }
    }

    /// The dated sessions without those of a pause.
    func withoutPauses(_ dated: [(day: String, session: StudioSession)]) -> [(day: String, session: StudioSession)] {
        guard let pauses, !pauses.isEmpty else { return dated }
        return dated.compactMap { day, s in
            guard let p = pauses.first(where: { $0.pause.covers(day) }) else { return (day, s) }
            return p.around ? p.pause.around(s).map { (day, $0) } : nil
        }
    }

    // MARK: Pausing

    /// The plan with this pause, a new one or a changed one of the same id.
    public func pausing(_ pause: PlanPause, now: Int) -> StudioPlan {
        var out = unpausing(id: pause.id, now: now)
        guard pause.back.map({ $0 > pause.from }) ?? true else { return out }
        let base = out
        func calendarWeek(_ day: String) -> Int { Int((Double(StudioDay.days(from: startDay, to: day) ?? 0) / 7).rounded(.down)) }
        func counted(_ i: Int) -> [String] { base.datedWeek(i).filter { PlanAdaptation.counts($0.session) }.map(\.day) }

        var entry = StudioPause(pause: pause, week: nil, weeks: nil, around: false)
        if !pause.parts.isEmpty, let i = base.weekIndex(of: max(pause.from, startDay)) {
            entry.around = (i...min(i + 1, totalWeeks - 1)).contains { w in
                base.datedWeek(w).contains { $0.day >= pause.from && PlanAdaptation.counts($0.session) && pause.around($0.session) != nil }
            }
        }
        let race = base.goals.anchorEvent(today: pause.from)?.dueDay != nil
        if !entry.around, !race, pause.back.map({ $0 > startDay }) ?? true {
            var first = pause.from < startDay ? 0 : base.weekIndexOrNext(of: pause.from)
            if first < totalWeeks, counted(first).contains(where: { $0 < pause.from }) { first += 1 }
            if first < totalWeeks {
                if let back = pause.back {
                    // The week of the return when at least half of its sessions still lie ahead there, else the next one.
                    let planned = calendarWeek(base.weekStart(first)), returning = calendarWeek(back)
                    let into = (StudioDay.days(from: startDay, to: back) ?? 0) - returning * 7
                    let days = counted(first).compactMap { StudioDay.days(from: base.weekStart(first), to: $0) }
                    let fits = days.filter { $0 >= into }.count * 2 >= days.count
                    let weeks = (fits ? returning : returning + 1) - planned
                    if weeks > 0 { entry.week = first; entry.weeks = weeks }
                } else {
                    entry.week = first
                }
            }
        }
        out.pauses = ((base.pauses ?? []) + [entry]).sorted { $0.pause.from < $1.pause.from }
        out.updatedAt = now
        return out
    }

    /// The plan as if this pause had never been.
    public func unpausing(id: String, now: Int) -> StudioPlan {
        guard let pauses, pauses.contains(where: { $0.pause.id == id }) else { return self }
        var out = self
        let left = pauses.filter { $0.pause.id != id }
        out.pauses = left.isEmpty ? nil : left
        out.updatedAt = now
        return out
    }
}
