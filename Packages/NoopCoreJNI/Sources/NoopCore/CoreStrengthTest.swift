import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The test week for strength on Android (`studio.strengthTest.*`) over the shared `StudioController+StrengthTest`.
///
/// Ops: `offer` the words before the start; `start` {days, place?} makes the week; `state` where it stands; `set`
/// {exerciseId, weightKg, reps, left}, `hurts` {exerciseId}, `undo` {exerciseId} while training; `confirm` {weights: {id: kg}}
/// takes weights over; `end` puts it away. Every op takes the weight settings of `CoreStrengthRound.mirrorSettings`.
///
/// Analysis migration required: no.
@MainActor
enum CoreStrengthTest {
    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        CoreStrengthRound.mirrorSettings(args)
        let store = host.reader.store, now = CoreClock(args).now, today = studio.today
        let equipment = (args["equipmentProfiles"] as? String) ?? UserDefaults.standard.string(forKey: EquipmentProfiles.settingsKey)
        let pain = (args["painReports"] as? String) ?? UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey)
        switch op {
        case "studio.strengthTest.offer":
            return CoreStudio.object([
                "title": CorePhrase.text(StrengthTestText.title), "pitch": CorePhrase.text(StrengthTestText.pitch), "safety": CorePhrase.text(StrengthTestText.safety),
                "beginner": studio.profile.experience == .beginner ? CorePhrase.text(StrengthTestText.beginner) as Any : NSNull(),
                "blocked": host.limits.stop || host.limits.holdWeights, "running": await StrengthTestBook.current(store) != nil,
                "suggested": StudioFirstSteps.suggestedDays(today: today, count: 3).map(\.rawValue)])
        case "studio.strengthTest.start":
            guard !host.limits.stop, !host.limits.holdWeights else { return CoreStudio.error("blocked") }
            let weekdays = Set((args["days"] as? [Any] ?? []).compactMap { ($0 as? NSNumber)?.intValue }.compactMap(TrainingWeekday.init(rawValue:)))
            guard (2...4).contains(weekdays.count) else { return CoreStudio.error("days") }
            let days = (0..<7).map { StudioDay.add(today, $0) }.filter { StudioDay.weekday($0).map(weekdays.contains) ?? false }
            let place = (args["place"] as? String).flatMap(PlanIntent.Place.init(rawValue:)) ?? .gym
            let lifts = await studio.strengthTestLifts(place: place, limits: host.limits, equipmentProfiles: equipment, painReports: pain)
            guard let week = StrengthTestWeek.make(lifts: lifts, days: days, beginner: studio.profile.experience == .beginner) else { return CoreStudio.error("nothing") }
            do { try await StrengthTestBook.save(week, store: store, now: now) } catch { return CoreStudio.error("store") }
            return CoreStudio.object(state(week, studio: studio))
        case "studio.strengthTest.state":
            guard let week = await StrengthTestBook.current(store) else { return CoreStudio.object(["standing": "none"]) }
            return CoreStudio.object(state(week, studio: studio))
        case "studio.strengthTest.set", "studio.strengthTest.hurts", "studio.strengthTest.undo":
            guard var week = await StrengthTestBook.current(store) else { return CoreStudio.error("none") }
            guard let id = args["exerciseId"] as? String else { return CoreStudio.error("args") }
            switch op {
            case "studio.strengthTest.set":
                guard let kg = (args["weightKg"] as? NSNumber)?.doubleValue, let reps = (args["reps"] as? NSNumber)?.intValue,
                      let left = (args["left"] as? String).flatMap(StrengthTestWeek.Left.init(rawValue:)),
                      week.add(.init(weightKg: kg, reps: reps, left: left), to: id, day: today) else { return CoreStudio.error("args") }
            case "studio.strengthTest.hurts": week.hurt(id, day: today)
            default: week.undo(id)
            }
            do {
                try await StrengthTestBook.save(week, store: store, now: now)
                let workoutId = week.workoutId(day: today)
                let old = try await store.nativeWorkouts(from: now - 2 * 86_400, to: now + 86_400).first { $0.id == workoutId }
                if let w = week.workout(day: today, title: CorePhrase.text(StrengthTestText.title), id: workoutId, startedAt: old?.startedAt ?? now, endedAt: now) {
                    try await store.upsertNativeWorkouts([w])
                } else if old != nil { try await store.deleteNativeWorkout(id: workoutId) }
            } catch { return CoreStudio.error("store") }
            return CoreStudio.object(state(week, studio: studio))
        case "studio.strengthTest.confirm":
            guard let week = await StrengthTestBook.current(store), let raw = args["weights"] as? [String: Any] else { return CoreStudio.error("args") }
            let taken = await studio.takeStrengthWeights(raw.compactMapValues { ($0 as? NSNumber)?.doubleValue }, test: week, now: now, repo: host)
            do { try await StrengthTestBook.save(taken, store: store, now: now) } catch { return CoreStudio.error("store") }
            return CoreStudio.object(state(taken, studio: studio))
        case "studio.strengthTest.end":
            do { try await StrengthTestBook.end(store) } catch { return CoreStudio.error("store") }
            return CoreStudio.object(["standing": "none"])
        default: return nil
        }
    }

    static func state(_ week: StrengthTestWeek, studio: StudioController) -> [String: Any] {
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
        case .today(let d): out["standing"] = "today"; out["day"] = d.day
        case .next(let day): out["standing"] = "next"; out["day"] = day; out["text"] = CorePhrase.text(StrengthTestText.next(day: CoreRunning.dayText(day)))
        case .finished: out["standing"] = "finished"; out["text"] = CorePhrase.text(StrengthTestText.finished)
        }
        out["days"] = week.days.map { ["day": $0.day, "lifts": $0.lifts.map(lift)] as [String: Any] }
        return out
    }
}
