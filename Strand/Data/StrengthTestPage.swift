import Foundation
import StrandCore
import StrandTraining
import WhoopStore

// The test week for strength as a page, for both phones: what stands before the start, where the running week is, and what each
// tap does to it. The iPhone calls `StudioController` directly, Android through `studio.strengthTest.*` (`CoreStrengthTest`), so a
// week goes the same way on each. The rules are `StrengthTestWeek`'s, the words `StrengthTestText`'s.
//
// Analysis migration required: no. The answers are the wearer's input.

/// What the page needs besides the plan.
struct StrengthTestHost {
    var store: WhoopStore
    var repo: any StudioRepository
    var limits: PlanLimits
    var guidance: TrainingGuidanceReader.Snapshot?
    var now: Int
    var equipmentProfiles = UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)
    var painReports = UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
}

/// Why something was not done. The page says it where the core has words, else that it could not be saved.
enum StrengthTestRefusal: String, Error {
    case running, blocked, days, planned, nothing, none, waits, args, store
    var text: String? { StrengthTestText.refusal(rawValue)?.words }
}

/// Before the start.
struct StrengthTestOffer: Encodable, Equatable {
    struct Day: Encodable, Equatable, Identifiable { var weekday: Int; var title: String; var suggested: Bool; var id: Int { weekday } }
    struct Place: Encodable, Equatable, Identifiable { var id: String; var title: String }
    var title = StrengthTestText.title.words
    var pitch = StrengthTestText.pitch.words
    var safety = StrengthTestText.safety.words
    var beginner: String?
    var blocked: Bool
    var blockedText: String?
    var declined: Bool
    var running: Bool
    /// The followed plan has lifts without a weight, so the week may be offered without being asked for.
    var asks: Bool
    /// The days without a programme on them, today first.
    var days: [Day]
    var daysText = StrengthTestText.days.words
    /// Under the button while fewer or more days are chosen than the week takes.
    var minDays = StrengthTestText.dayCount.lowerBound
    var maxDays = StrengthTestText.dayCount.upperBound
    var tooFewText = StrengthTestText.tooFewDays.words
    var tooManyText = StrengthTestText.tooManyDays.words
    /// Where, only without a followed plan that says which exercises.
    var places: [Place]
    var begin = StrengthTestText.begin.words
    var freeDays: [Int] { days.map(\.weekday) }
    var suggested: [Int] { days.filter(\.suggested).map(\.weekday) }
}

/// The running week.
struct StrengthTestState: Encodable, Equatable {
    struct Answer: Encodable, Equatable, Identifiable { var key: String; var text: String; var id: String { key } }
    struct Weight: Encodable, Equatable { var kg: Double; var text: String; var plates: String? }
    struct DoneSet: Encodable, Equatable { var weightKg: Double; var weight: String; var reps: Int; var left: String; var text: String }
    struct Suggestion: Encodable, Equatable {
        var weightKg: Double
        var reps: Int
        var atLeast: Bool
        var tooHeavy: Bool
        var platesPerSideKg: [Double]
        var text: String
        /// What a minus and a plus step through.
        var weights: [Weight]
    }
    struct Lift: Encodable, Equatable, Identifiable {
        var exerciseId: String
        var name: String
        var sets: [DoneSet]
        /// `set`, `waits`, `done` or `pain`.
        var step = "set"
        var weightKg: Double?
        var reps: Int?
        var number: Int?
        var text: String?
        var hint: String?
        var platesPerSideKg: [Double]?
        var heavierKg: Double?
        /// The weights there are around the one of this set.
        var weights: [Weight]?
        var suggestion: Suggestion?
        var confirmedKg: Double?
        var id: String { exerciseId }
    }
    struct Day: Encodable, Equatable, Identifiable { var day: String; var title: String; var lifts: [Lift]; var id: String { day } }

    /// `none`, `today`, `next`, `waits` or `finished`.
    var standing: String
    var title = StrengthTestText.title.words
    /// The standing in one sentence.
    var text: String?
    var wait: String?
    var day: String?
    var days: [Day] = []
    var question = StrengthTestText.question.words
    var hurts = StrengthTestText.hurts.words
    var breathe = StrengthTestText.breathe.words
    var answers = StrengthTestWeek.Left.allCases.map { Answer(key: $0.rawValue, text: StrengthTestText.left($0).words) }
    var weightsTitle = StrengthTestText.weights.words
    var confirm = StrengthTestText.confirm.words
    var estimate = StrengthTestText.estimate.words
    var end = StrengthTestText.end.words
    var endAsk = StrengthTestText.endAsk.words
    /// Said once every weight found has been taken over.
    var taken: String?

    /// The lifts whose weight can be taken over.
    var found: [Lift] { days.flatMap(\.lifts).filter { $0.suggestion?.tooHeavy == false } }
}

extension StudioController {
    // MARK: Before the start

    func strengthTestOffer(_ h: StrengthTestHost) async throws -> StrengthTestOffer {
        let coming = (0..<7).map { StudioDay.add(today, $0) }, taken = try await strengthProgrammeDays(coming, store: h.store)
        let free = coming.filter { !taken.contains($0) }
        let suggested = StudioFirstSteps.suggestedDays(today: today, count: 3)
        let blocked = h.limits.stop || h.limits.holdWeights
        let hasPlan = active.map { plan in plan.week(plan.weekIndexOrNext(of: today)).contains { $0.family.isStrength } } ?? false
        return StrengthTestOffer(
            beginner: profile.experience == .beginner ? StrengthTestText.beginner.words : nil, blocked: blocked,
            blockedText: blocked ? StrengthTestRefusal.blocked.text : nil,
            declined: try await OfferAnswers.answer(.strengthTest, store: h.store) == .no,
            running: try await StrengthTestBook.current(h.store) != nil, asks: planLacksWeights,
            days: free.compactMap { day in
                StudioDay.weekday(day).map { .init(weekday: $0.rawValue, title: StrengthRoundText.dayText(day), suggested: suggested.contains($0)) }
            },
            places: hasPlan ? [] : [PlanIntent.Place.gym, .home].map { .init(id: $0.rawValue, title: StudioFirstText.place($0)) })
    }

    // MARK: The week

    func startStrengthTest(weekdays: Set<TrainingWeekday>, place: PlanIntent.Place, _ h: StrengthTestHost) async throws -> StrengthTestState {
        // A second start would write over the sets of the first and leave its plan days held back: end that one first.
        guard try await StrengthTestBook.current(h.store) == nil else { throw StrengthTestRefusal.running }
        guard !h.limits.stop, !h.limits.holdWeights else { throw StrengthTestRefusal.blocked }
        guard StrengthTestText.missing(days: weekdays.count) == nil else { throw StrengthTestRefusal.days }
        let days = (0..<7).map { StudioDay.add(today, $0) }.filter { StudioDay.weekday($0).map(weekdays.contains) ?? false }
        // A programme on fixed weekdays keeps its days; the sessions of the followed Studio plan give way below.
        guard try await strengthProgrammeDays(days, store: h.store).isEmpty else { throw StrengthTestRefusal.planned }
        let lifts = await strengthTestLifts(place: place, limits: h.limits, equipmentProfiles: h.equipmentProfiles, painReports: h.painReports)
        guard let week = StrengthTestWeek.make(lifts: lifts, days: days, beginner: profile.experience == .beginner) else { throw StrengthTestRefusal.nothing }
        try await StrengthTestBook.save(week, store: h.store, now: h.now)
        try await StrengthTestBook.hold(week, store: h.store, today: today, now: h.now)
        await load(repo: h.repo)
        return try await strengthTestState(week, h)
    }

    /// Nil when no test week is under way.
    func strengthTestState(_ h: StrengthTestHost) async throws -> StrengthTestState? {
        guard let week = try await StrengthTestBook.current(h.store) else { return nil }
        return try await strengthTestState(week, h)
    }

    enum StrengthTestStep { case set(weightKg: Double, reps: Int, left: StrengthTestWeek.Left), hurts, undo }

    /// A set done, an exercise that hurt, or the last set taken back. The sets of one day are one workout.
    func strengthTest(_ step: StrengthTestStep, exerciseId id: String, _ h: StrengthTestHost) async throws -> StrengthTestState {
        guard var week = try await StrengthTestBook.current(h.store) else { throw StrengthTestRefusal.none }
        let store = h.store, now = h.now
        // Training that runs past midnight stays one workout: the day of the last set, when it ended less than three hours ago.
        let recent = try await store.nativeWorkouts(from: now - 21 * 86_400, to: now + 86_400)
        func workout(_ day: String) -> NativeWorkout? { recent.first { $0.id == week.workoutId(day: day) } }
        let yesterday = StudioDay.add(today, -1)
        var day = today
        if workout(today) == nil, let w = workout(yesterday), now - w.endedAt < 3 * 3_600 { day = yesterday }
        // A set more or less of an exercise begun earlier belongs to that day's workout.
        if let r = week.records.first(where: { $0.exerciseId == id }) { day = r.day }
        switch step {
        case .set(let kg, let reps, let left):
            guard try await strengthTestWait(week, limits: h.limits, guidance: h.guidance, store: store) == nil else { throw StrengthTestRefusal.waits }
            guard week.add(.init(weightKg: kg, reps: reps, left: left), to: id, day: day) else { throw StrengthTestRefusal.args }
        case .hurts: week.hurt(id, day: day)
        case .undo: week.undo(id)
        }
        try await StrengthTestBook.save(week, store: store, now: now)
        let old = workout(day)
        // Taking a set back days later does not make that workout longer.
        let end = old.map { now - $0.endedAt < 3 * 3_600 ? now : $0.endedAt } ?? now
        if let w = week.workout(day: day, title: StrengthTestText.title.words, id: week.workoutId(day: day), startedAt: old?.startedAt ?? now, endedAt: end) {
            try await store.upsertNativeWorkouts([w])
        } else if let old { try await store.deleteNativeWorkout(id: old.id) }
        return try await strengthTestState(week, h)
    }

    /// The weights the wearer looked at go into the test week and the coming weeks of the followed plan.
    func confirmStrengthTest(_ weights: [String: Double], _ h: StrengthTestHost) async throws -> StrengthTestState {
        guard let week = try await StrengthTestBook.current(h.store) else { throw StrengthTestRefusal.none }
        let taken = try await takeStrengthWeights(weights, test: week, now: h.now, repo: h.repo)
        try await StrengthTestBook.save(taken, store: h.store, now: h.now)
        return try await strengthTestState(taken, h)
    }

    func endStrengthTest(_ h: StrengthTestHost) async throws {
        try await StrengthTestBook.end(h.store, today: today, now: h.now)
        await load(repo: h.repo)
    }

    // MARK: As the page shows it

    private func strengthTestState(_ week: StrengthTestWeek, _ h: StrengthTestHost) async throws -> StrengthTestState {
        let wait = try await strengthTestWait(week, limits: h.limits, guidance: h.guidance, store: h.store)
        return strengthTestState(week, wait: wait, planAsks: await StrengthTestBook.planAsks(h.store, day: today))
    }

    func strengthTestState(_ week: StrengthTestWeek, wait: StrengthTestWeek.Wait?, planAsks: Bool) -> StrengthTestState {
        func text(_ kg: Double) -> String { TrainingPreferences.formattedWeight(kg) }
        func around(_ kg: Double, _ gear: Loadable) -> [StrengthTestState.Weight] {
            gear.around(kg).map { .init(kg: $0, text: text($0), plates: gear.platesPerSide($0).map(Self.platesText)) }
        }
        func lift(_ l: StrengthTestWeek.Lift) -> StrengthTestState.Lift {
            let gear = self.gear(l.exerciseId), record = week.records.first { $0.exerciseId == l.exerciseId }
            var o = StrengthTestState.Lift(exerciseId: l.exerciseId, name: exerciseName(l.exerciseId), sets: (record?.sets ?? []).map {
                .init(weightKg: $0.weightKg, weight: text($0.weightKg), reps: $0.reps, left: $0.left.rawValue, text: "\(text($0.weightKg)) × \($0.reps)")
            })
            switch week.step(l, gear: gear) {
            case .set where wait != nil: o.step = "waits"
            case .set(let kg, let reps, let number, let first):
                o.weightKg = kg; o.reps = reps; o.number = number
                o.text = StrengthTestText.set(text(kg), reps: reps, number: number).words
                if first { o.hint = StrengthTestText.first.words }
                o.platesPerSideKg = gear.platesPerSide(kg)
                o.heavierKg = gear.next(above: kg)
                o.weights = around(kg, gear)
            case .done: o.step = "done"; o.text = StrengthTestText.done.words
            case .stoppedForPain: o.step = "pain"; o.text = StrengthTestText.pain.words
            }
            if let s = week.suggestion(l.exerciseId, reps: plannedReps(l.exerciseId), gear: gear) {
                o.suggestion = .init(weightKg: s.weightKg, reps: s.reps, atLeast: s.atLeast, tooHeavy: s.tooHeavy, platesPerSideKg: s.platesPerSideKg ?? [],
                                     text: StrengthTestText.suggestion(s, weight: text(s.weightKg)).words, weights: around(week.confirmed[l.exerciseId] ?? s.weightKg, gear))
            }
            o.confirmedKg = week.confirmed[l.exerciseId]
            return o
        }
        var out = StrengthTestState(standing: "today")
        out.days = week.days.map { .init(day: $0.day, title: StrengthRoundText.dayText($0.day), lifts: $0.lifts.map(lift)) }
        func next(_ day: String) { out.standing = "next"; out.day = day; out.text = StrengthTestText.next(day: StrengthRoundText.dayText(day)).words }
        switch week.standing(today: today, gear: { gear($0) }) {
        case .finished: out.standing = "finished"; out.text = StrengthTestText.finished.words
        case _ where wait != nil:
            out.standing = "waits"; out.wait = wait?.rawValue; out.text = wait.map { StrengthTestText.waits($0).words }
        // A day that was missed does not land on one the plan has strength on.
        case .today(let d) where planAsks && !week.records.contains(where: { $0.day == today }): next(max(d.day, StudioDay.add(today, 1)))
        case .today(let d):
            out.day = d.day
            out.text = StrengthTestText.today(out.days.first { $0.day == d.day }?.lifts.filter { $0.step == "set" }.count ?? d.lifts.count).words
        case .next(let day): next(day)
        }
        let found = out.found
        if !found.isEmpty, found.allSatisfy({ $0.confirmedKg != nil }) { out.taken = (active == nil ? StrengthTestText.kept : StrengthTestText.inPlan).words }
        return out
    }

    private static func platesText(_ plates: [Double]) -> String {
        guard !plates.isEmpty else { return StrengthTestText.bar.words }
        let unit = TrainingPreferences.weightUnit
        let numbers = plates.map { TrainingPreferences.displayWeight($0, unit: unit).formatted(.number.precision(.fractionLength(0...2)).locale(AppLanguage.activeLocale)) }
        return StrengthTestText.perSide(numbers.joined(separator: " + ") + " " + unit.symbol).words
    }
}
