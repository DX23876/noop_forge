import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// Android's doors to the safety record (`TrainingSafety`) and the walking and running plans (`LadderPlan`): every
/// change is made here and handed back as the JSON Android stores, so no rule of either lives in Kotlin. The iPhone
/// calls the same types directly.
enum CoreTrainingSafety {

    /// `safety.update`: applies one change to the stored record and returns the new record.
    /// `action`: "report" (`signs`: warning sign names), "clear", "lifeState" (`state`, `since`),
    /// "knownCondition" (`value`), "pulseMedication" (`value`, or absent to forget the answer).
    static func update(_ args: [String: Any], today: String) -> String {
        var s = TrainingSafety.Settings.decode(args["settings"] as? String)
        switch args["action"] as? String {
        case "report":
            let signs = (args["signs"] as? [String] ?? []).compactMap(TrainingSafety.WarningSign.init(rawValue:))
            s.report(signs, today: today)
        case "clear":
            s.clearWarnings()
        case "lifeState":
            let state = (args["state"] as? String).flatMap(TrainingSafety.LifeState.init(rawValue:)) ?? .none
            s.lifeState = state
            s.lifeStateSince = state == .none ? nil : (args["since"] as? String ?? today)
        case "knownCondition":
            s.knownCondition = args["value"] as? Bool
        case "pulseMedication":
            s.pulseMedication = args["value"] as? Bool
        default:
            break
        }
        return s.encoded()
    }

    struct LadderWire: Encodable {
        /// The plan as Android stores it.
        var plan: String
        var kind: String
        var tier: String
        var weekdays: [Int]
        var startedOn: String
        var step: Int
        var stepCount: Int
        var steps: [LadderStep]
    }

    /// `ladder.make`: a new plan's stored JSON from its choices.
    static func make(_ args: [String: Any], today: String) -> String? {
        guard let kind = (args["kind"] as? String).flatMap(LadderPlan.Kind.init(rawValue:)) else { return nil }
        let tier = (args["tier"] as? String).flatMap(LadderPlan.Tier.init(rawValue:)) ?? .beginner
        let days = (args["weekdays"] as? [NSNumber] ?? []).compactMap { TrainingWeekday(rawValue: $0.intValue) }
        guard !days.isEmpty else { return nil }
        let start = (args["startStep"] as? NSNumber)?.intValue ?? 0
        return LadderPlan(kind: kind, tier: tier, weekdays: days, startedOn: args["startedOn"] as? String ?? today,
                          startStep: start).encoded()
    }

    /// `ladder.state`: the plan with its ladder and the step the wearer is on, read from the entries marked done.
    static func state(_ args: [String: Any], store: WhoopStore, today: String, holdProgression: Bool) async -> LadderWire? {
        guard let raw = args["plan"] as? String, let plan = LadderPlan.decode(raw) else { return nil }
        let done = (try? await store.plannedDays(from: plan.startedOn, to: today, source: plan.kind.source)) ?? []
        let step = LadderProgress.currentStep(plan: plan, done: done, today: today, holdProgression: holdProgression)
        return LadderWire(plan: raw, kind: plan.kind.rawValue, tier: plan.tier.rawValue,
                          weekdays: plan.weekdays.map(\.rawValue), startedOn: plan.startedOn, step: step,
                          stepCount: plan.ladder.count, steps: plan.ladder)
    }

    /// `ladder.answer`: the wearer's answer for one plan day (`LadderPlanSync.answer`): "done", "painful",
    /// "skipped" (with an optional `reason`) or "undo".
    static func answer(_ args: [String: Any], store: WhoopStore) async -> Bool {
        guard let id = args["id"] as? String,
              let answer = (args["answer"] as? String).flatMap(LadderPlanSync.Answer.init(rawValue:)) else { return false }
        return await LadderPlanSync.answer(store: store, id: id, answer, reason: args["reason"] as? String)
    }
}
