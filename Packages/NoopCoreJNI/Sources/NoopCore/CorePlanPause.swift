import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Pausing the training on Android, over the shared `PlanPauseBook`: `plan.pause.read`, `.preview`, `.set`, `.end`, `.undo`.
@MainActor
enum CorePlanPause {
    struct Wire: Encodable {
        var state: PlanPauseBook.State?
        var status: String?
        var refusal: PlanPauseBook.Refusal?
        var refusalText: String?
        var reasonText: String?, planText: String?, wayBackText: String?, assumptionText: String?, doctorText: String?, rebuildText: String?, unknownText: String?
        /// The spared areas to store under `training.bodyCare`, when the pause names some.
        var bodyCare: String?
        var titleText = CorePhrase.text(PlanPauseText.title), explainText = CorePhrase.text(PlanPauseText.explain), openEndText = CorePhrase.text(PlanPauseText.openEnd)
        var areasText = CorePhrase.text(PlanPauseText.areas), askDoctorText = CorePhrase.text(PlanPauseText.askDoctor), backText = CorePhrase.text(PlanPauseText.imBack)
        var clearedText = CorePhrase.text(PlanPauseText.cleared), undoText = CorePhrase.text(PlanPauseText.undo)
        /// Since when and until when, what follows from it line by line, and where the numbers come from (`PlanPauseWords`).
        var headText: String?, follows: [String]?, noteText: String?
        /// Whether a plan is followed: without one only the app's advice waits.
        var followed: Bool?
        var doctorSentence = CorePhrase.text(PlanPauseText.doctor)
        var partTexts = Dictionary(uniqueKeysWithValues: BodyCare.Part.allCases.map { ($0.rawValue, TrainingFlagshipText.part($0)) })
        var parts = BodyCare.Part.allCases.map(\.rawValue), reasons = PlanPause.Reason.allCases.map(\.rawValue)
        var reasonTexts = Dictionary(uniqueKeysWithValues: PlanPause.Reason.allCases.map { ($0.rawValue, CorePhrase.text(PlanPauseText.reason($0))) })

        init(_ s: PlanPauseBook.State?, marks: [BodyCare.Mark], today: String) {
            state = s
            guard let s else { return }
            headText = PlanPauseWords.head(s); follows = PlanPauseWords.follows(s); noteText = PlanPauseWords.note(s)
            status = s.status; reasonText = CorePhrase.text(PlanPauseText.reason(s.pause.reason))
            // With fever or chest complaints this sentence stands alone.
            guard !s.pause.seeDoctor else { doctorText = CorePhrase.text(PlanPauseText.doctor); return }
            planText = PlanPauseText.plan(s).map(CorePhrase.text); wayBackText = PlanPauseText.wayBack(s).map(CorePhrase.text)
            if !s.ease.isEmpty { assumptionText = CorePhrase.text(PlanPauseText.assumption) }
            if s.rebuild { rebuildText = CorePhrase.text(PlanPauseText.rebuild) }
            if !s.unknownExercises.isEmpty { unknownText = CorePhrase.text(PlanPauseText.unknown) }
            if !s.pause.parts.isEmpty { bodyCare = BodyCare.encode(PlanPauseBook.marks(s.pause, in: marks, today: today)) }
        }
        init(_ r: PlanPauseBook.Refusal) { refusal = r; refusalText = CorePhrase.text(PlanPauseText.refusal(r)) }
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args), now = clock.now
        let today = args["today"] as? String ?? WallClock.reading(now, timeZone: clock.timeZone).day
        let marks = BodyCare.decode(args[BodyCare.settingsKey] as? String)
        func answer(_ s: PlanPauseBook.State?) async -> String {
            var wire = Wire(s, marks: marks, today: today)
            wire.followed = await StudioPlanSync.followed(store: store, today: today)
            return CoreRead.json(wire)
        }
        // The wearer's own status says the same as the pause (`ActivityStatus.following`).
        func followStatus(_ s: PlanPauseBook.State?, changed: Bool) {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = clock.timeZone
            let at = Date(timeIntervalSince1970: TimeInterval(now))
            if let next = ActivityStatus.following(s, changed: changed, from: ActivityStatusStore.load(now: at), now: at, calendar: calendar) { ActivityStatusStore.save(next) }
        }
        let bad = #"{"error":"args"}"#
        do {
            switch op {
            case "plan.pause.read":
                if let demo = PlanDemoStates.pause(args["demo"] as? String, today: today) { return await answer(demo) }
                let s = await PlanPauseBook.read(store, today: today)
                if args["peek"] as? Bool != true { followStatus(s, changed: false) }
                return await answer(s)
            case "plan.pause.preview", "plan.pause.set":
                guard let reason = (args["reason"] as? String).flatMap(PlanPause.Reason.init(rawValue:)) else { return bad }
                let from = args["from"] as? String ?? today, back = args["back"] as? String
                guard PlannedDay.dayIsValid(from), back.map(PlannedDay.dayIsValid) ?? true else { return bad }
                let p = PlanPause(id: args["id"] as? String ?? UUID().uuidString, reason: reason, from: from, back: back,
                                  parts: (args["parts"] as? [String] ?? []).compactMap(BodyCare.Part.init(rawValue:)), seeDoctor: args["seeDoctor"] as? Bool ?? false)
                if op == "plan.pause.preview" { return await answer(try await PlanPauseBook.preview(p, store: store, today: today, now: now)) }
                let s = try await PlanPauseBook.set(p, store: store, today: today, now: now)
                followStatus(s, changed: true)
                await CoreStudio.reloadPlans()
                return await answer(s)
            case "plan.pause.end", "plan.pause.undo":
                guard let id = args["id"] as? String else { return bad }
                let back = args["back"] as? String
                guard back.map(PlannedDay.dayIsValid) ?? true else { return bad }
                var s: PlanPauseBook.State?
                if op == "plan.pause.undo" { try await PlanPauseBook.undo(id: id, store: store, today: today, now: now) }
                else { s = try await PlanPauseBook.end(id: id, back: back, cleared: args["cleared"] as? Bool ?? false, store: store, today: today, now: now) }
                followStatus(s, changed: true)
                await CoreStudio.reloadPlans()
                return await answer(s)
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch let r as PlanPauseBook.Refusal {
            return CoreRead.json(Wire(r))
        } catch {
            return #"{"error":"write"}"#
        }
    }
}
