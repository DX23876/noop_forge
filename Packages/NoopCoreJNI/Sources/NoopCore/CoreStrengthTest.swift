import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The test week for strength on Android (`studio.strengthTest.*`) over the shared `StudioController+StrengthTest`.
///
/// Ops: `offer` the words before the start; `start` {days, place?} makes the week; `state` where it stands; `set`
/// {exerciseId, weightKg, reps, left}, `hurts` {exerciseId}, `undo` {exerciseId} while training; `confirm` {weights: {id: kg}}
/// takes weights over; `end` puts it away. While the limits, a pause or the morning's advice speak against it the standing is
/// `waits` with a `text`, and `set` is refused as `waits`: the open day stays open. Every op takes the weight settings of `CoreStrengthRound.mirrorSettings`.
///
/// Analysis migration required: no.
@MainActor
enum CoreStrengthTest {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        CoreStrengthRound.mirrorSettings(args)
        let store = host.reader.store, now = CoreClock(args).now, today = studio.today
        let equipment = (args["equipmentProfiles"] as? String) ?? UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)
        let pain = (args["painReports"] as? String) ?? UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
        func answer(_ week: StrengthTestWeek) async throws -> String {
            let wait = try await studio.strengthTestWait(week, limits: host.limits, guidance: host.guidanceSnapshot, store: store)
            return CoreStudio.object(state(week, studio: studio, wait: wait, planAsks: await StrengthTestBook.planAsks(store, day: today)))
        }
        do { switch op {
        case "studio.strengthTest.offer":
            let coming = (0..<7).map { StudioDay.add(today, $0) }, taken = try await studio.strengthProgrammeDays(coming, store: store)
            let free = coming.filter { !taken.contains($0) }.compactMap(StudioDay.weekday)
            return CoreStudio.object([
                "title": CorePhrase.text(StrengthTestText.title), "pitch": CorePhrase.text(StrengthTestText.pitch), "safety": CorePhrase.text(StrengthTestText.safety),
                "beginner": studio.profile.experience == .beginner ? CorePhrase.text(StrengthTestText.beginner) as Any : NSNull(),
                "blocked": host.limits.stop || host.limits.holdWeights, "declined": try await OfferAnswers.answer(.strengthTest, store: store) == .no,
                "running": try await StrengthTestBook.current(store) != nil, "freeDays": free.map(\.rawValue),
                "suggested": StudioFirstSteps.suggestedDays(today: today, count: 3).filter(free.contains).map(\.rawValue)])
        case "studio.strengthTest.start":
            // A second start would write over the sets of the first and leave its plan days held back: end that one first.
            guard try await StrengthTestBook.current(store) == nil else { return CoreStudio.error("running") }
            guard !host.limits.stop, !host.limits.holdWeights else { return CoreStudio.error("blocked") }
            let weekdays = Set((args["days"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }.compactMap(TrainingWeekday.init(rawValue:)))
            guard (2...4).contains(weekdays.count) else { return CoreStudio.error("days") }
            let days = (0..<7).map { StudioDay.add(today, $0) }.filter { StudioDay.weekday($0).map(weekdays.contains) ?? false }
            // A programme on fixed weekdays keeps its days; the sessions of the followed Studio plan give way below.
            guard try await studio.strengthProgrammeDays(days, store: store).isEmpty else { return CoreStudio.error("planned") }
            let place = (args["place"] as? String).flatMap(PlanIntent.Place.init(rawValue:)) ?? .gym
            let lifts = await studio.strengthTestLifts(place: place, limits: host.limits, equipmentProfiles: equipment, painReports: pain)
            guard let week = StrengthTestWeek.make(lifts: lifts, days: days, beginner: studio.profile.experience == .beginner) else { return CoreStudio.error("nothing") }
            try await StrengthTestBook.save(week, store: store, now: now)
            try await StrengthTestBook.hold(week, store: store, today: today, now: now)
            await studio.load(repo: host)
            return try await answer(week)
        case "studio.strengthTest.state":
            guard let week = try await StrengthTestBook.current(store) else { return CoreStudio.object(["standing": "none"]) }
            return try await answer(week)
        case "studio.strengthTest.set", "studio.strengthTest.hurts", "studio.strengthTest.undo":
            guard var week = try await StrengthTestBook.current(store) else { return CoreStudio.error("none") }
            guard let id = args["exerciseId"] as? String else { return CoreStudio.error("args") }
            // Training that runs past midnight stays one workout: the day of the last set, when it ended less than three hours ago.
            let recent = try await store.nativeWorkouts(from: now - 21 * 86_400, to: now + 86_400)
            func workout(_ day: String) -> NativeWorkout? { recent.first { $0.id == week.workoutId(day: day) } }
            let yesterday = StudioDay.add(today, -1)
            var day = today
            if workout(today) == nil, let w = workout(yesterday), now - w.endedAt < 3 * 3_600 { day = yesterday }
            // A set more or less of an exercise begun earlier belongs to that day's workout.
            if let r = week.records.first(where: { $0.exerciseId == id }) { day = r.day }
            switch op {
            case "studio.strengthTest.set":
                guard try await studio.strengthTestWait(week, limits: host.limits, guidance: host.guidanceSnapshot, store: store) == nil else { return CoreStudio.error("waits") }
                guard let kg = (args["weightKg"] as? NSNumber)?.doubleValue, let reps = (args["reps"] as? NSNumber)?.intValue,
                      let left = (args["left"] as? String).flatMap(StrengthTestWeek.Left.init(rawValue:)),
                      week.add(.init(weightKg: kg, reps: reps, left: left), to: id, day: day) else { return CoreStudio.error("args") }
            case "studio.strengthTest.hurts": week.hurt(id, day: day)
            default: week.undo(id)
            }
            try await StrengthTestBook.save(week, store: store, now: now)
            let old = workout(day)
            // Taking a set back days later does not make that workout longer.
            let end = old.map { now - $0.endedAt < 3 * 3_600 ? now : $0.endedAt } ?? now
            if let w = week.workout(day: day, title: CorePhrase.text(StrengthTestText.title), id: week.workoutId(day: day), startedAt: old?.startedAt ?? now, endedAt: end) {
                try await store.upsertNativeWorkouts([w])
            } else if let old { try await store.deleteNativeWorkout(id: old.id) }
            return try await answer(week)
        case "studio.strengthTest.confirm":
            guard let week = try await StrengthTestBook.current(store), let raw = args["weights"] as? [String: Any] else { return CoreStudio.error("args") }
            let taken = try await studio.takeStrengthWeights(raw.compactMapValues { ($0 as? NSNumber)?.doubleValue }, test: week, now: now, repo: host)
            try await StrengthTestBook.save(taken, store: store, now: now)
            return try await answer(taken)
        case "studio.strengthTest.end":
            try await StrengthTestBook.end(store, today: today, now: now)
            await studio.load(repo: host)
            return CoreStudio.object(["standing": "none"])
        default: return nil
        } } catch { return CoreStudio.error("store") }
    }

    static func state(_ week: StrengthTestWeek, studio: StudioController, wait: StrengthTestWeek.Wait?, planAsks: Bool) -> [String: Any] {
        func text(_ kg: Double) -> String { TrainingPreferences.formattedWeight(kg) }
        var out: [String: Any] = [
            "question": CorePhrase.text(StrengthTestText.question), "hurts": CorePhrase.text(StrengthTestText.hurts), "breathe": CorePhrase.text(StrengthTestText.breathe),
            "answers": StrengthTestWeek.Left.allCases.map { ["key": $0.rawValue, "text": CorePhrase.text(StrengthTestText.left($0))] },
            "confirm": CorePhrase.text(StrengthTestText.confirm), "estimate": CorePhrase.text(StrengthTestText.estimate)]
        func lift(_ l: StrengthTestWeek.Lift) -> [String: Any] {
            let gear = studio.gear(l.exerciseId), record = week.records.first { $0.exerciseId == l.exerciseId }
            var o: [String: Any] = ["exerciseId": l.exerciseId, "name": studio.exerciseName(l.exerciseId),
                                    "sets": (record?.sets ?? []).map { ["weightKg": $0.weightKg, "weight": text($0.weightKg), "reps": $0.reps, "left": $0.left.rawValue] as [String: Any] }]
            switch week.step(l, gear: gear) {
            case .set where wait != nil: o["step"] = "waits"
            case .set(let kg, let reps, let number, let first):
                o["step"] = "set"; o["weightKg"] = kg; o["reps"] = reps; o["number"] = number
                o["text"] = CorePhrase.text(StrengthTestText.set(text(kg), reps: reps, number: number))
                if first { o["hint"] = CorePhrase.text(StrengthTestText.first) }
                o["platesPerSideKg"] = gear.platesPerSide(kg)
                o["heavierKg"] = gear.next(above: kg)
            case .done: o["step"] = "done"; o["text"] = CorePhrase.text(StrengthTestText.done)
            case .stoppedForPain: o["step"] = "pain"; o["text"] = CorePhrase.text(StrengthTestText.pain)
            }
            if let s = week.suggestion(l.exerciseId, reps: studio.plannedReps(l.exerciseId), gear: gear) {
                o["suggestion"] = ["weightKg": s.weightKg, "reps": s.reps, "atLeast": s.atLeast, "tooHeavy": s.tooHeavy, "platesPerSideKg": s.platesPerSideKg ?? [],
                                   "text": CorePhrase.text(StrengthTestText.suggestion(s, weight: text(s.weightKg)))] as [String: Any]
            }
            o["confirmedKg"] = week.confirmed[l.exerciseId]
            return o
        }
        switch week.standing(today: studio.today, gear: { studio.gear($0) }) {
        case .finished: out["standing"] = "finished"; out["text"] = CorePhrase.text(StrengthTestText.finished)
        case _ where wait != nil:
            out["standing"] = "waits"; out["wait"] = wait?.rawValue; out["text"] = wait.map { CorePhrase.text(StrengthTestText.waits($0)) }
        // A day that was missed does not land on one the plan has strength on.
        case .today(let d) where planAsks && !week.records.contains(where: { $0.day == studio.today }):
            let day = StudioDay.add(studio.today, 1)
            out["standing"] = "next"; out["day"] = max(d.day, day); out["text"] = CorePhrase.text(StrengthTestText.next(day: CoreRunning.dayText(max(d.day, day))))
        case .today(let d): out["standing"] = "today"; out["day"] = d.day
        case .next(let day): out["standing"] = "next"; out["day"] = day; out["text"] = CorePhrase.text(StrengthTestText.next(day: CoreRunning.dayText(day)))
        }
        out["days"] = week.days.map { ["day": $0.day, "lifts": $0.lifts.map(lift)] as [String: Any] }
        return out
    }
}
