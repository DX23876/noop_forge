import Foundation
import StrandAnalytics
import StrandTraining

/// The words of the flagship training parts (Training Load plan §9.7): the safety notes, the way back after a break,
/// the moments worth celebrating and the walking and running plans' sessions. Shared with the Android core, so both
/// apps say the same in every language. Everyday words, no method names (plain language for users).
enum TrainingFlagshipText {

    // MARK: Safety (Q67, Q68)

    static func warningSign(_ sign: TrainingSafety.WarningSign) -> String {
        switch sign {
        case .chestPain: return String(localized: "Chest pain or pressure")
        case .dizziness: return String(localized: "Dizziness")
        case .palpitations: return String(localized: "A racing or uneven heartbeat")
        case .breathlessness: return String(localized: "Unusual shortness of breath")
        case .fainting: return String(localized: "Fainting or nearly fainting")
        case .swollenCalf: return String(localized: "A swollen, painful calf")
        }
    }

    static var unwellTitle: String { String(localized: "Not feeling well?") }
    /// The sheet's footer: what saving a sign does (said before anything is reported).
    static var unwellFooter: String {
        String(localized: "If you tick one of these, training advice, step ups and tests pause until a doctor has looked at it or it has gone. If it is severe or does not stop, call emergency services.")
    }
    static var unwellPrompt: String {
        String(localized: "Did you notice any of these during or after training?")
    }

    /// The note shown while a warning sign is open.
    static var doctorNoteTitle: String { String(localized: "Please have this checked") }
    static var doctorNoteBody: String {
        String(localized: "You reported a warning sign. Training advice, progress and tests pause until a doctor has looked at it or it has gone. If it is severe or does not stop, call emergency services.")
    }
    static var clearWarnings: String { String(localized: "It has been checked or it has gone") }

    static var pregnancyTitle: String { String(localized: "Training while pregnant") }
    static var postpartumTitle: String { String(localized: "Training after the birth") }
    /// The signs to stop and call a doctor or midwife, ACOG's list (Committee Opinion 804; checked against the
    /// guideline comparison of Evenson et al. 2014, PMC4206837, table of warning signs, on 2026-11-30).
    static var pregnancyWarningSigns: String {
        String(localized: "Stop and call your doctor or midwife if you notice bleeding, fluid leaking, regular painful contractions, the baby moving less, dizziness, chest pain, a headache, breathlessness before you start, calf pain or swelling, or muscle weakness that affects your balance.")
    }
    static var pregnancyHolds: String {
        String(localized: "No step ups, no pace targets, no tests and no advice to eat less while this is set.")
    }
    static var clearanceNote: String {
        String(localized: "Before you start or step up, ask your doctor whether this training suits you.")
    }
    static var postpartumClearance: String {
        String(localized: "Before you return to running, ask your doctor or midwife whether you are ready.")
    }
    static var professionalNoteTitle: String { String(localized: "Look after your energy") }
    static var professionalNoteBody: String {
        String(localized: "Eating less, training a lot and a late period together can mean your body is short of energy. Please talk to a doctor or a sports dietitian. Until then there are no celebrations and no advice to eat less.")
    }
    static var pulseQuestionTitle: String { String(localized: "Does a medication change your pulse?") }
    static var pulseQuestionBody: String {
        String(localized: "Your pulse during the day is often much higher than at night. Some medicines raise or lower the pulse. If you take one, NOOP counts your effort by how hard it feels and by your steps instead. The answer stays on this phone.")
    }

    // MARK: The way back (Q73)

    static func comeback(_ reading: TrainingComeback.Reading) -> String? {
        if reading.away {
            return String(localized: "You are taking a break. Your usual waits for you, nothing is lost.")
        }
        if reading.lightWeek {
            return String(localized: "Welcome back. This week is lighter, so you get going again gently.")
        }
        return nil
    }

    // MARK: Moments (§9.7)

    static func moment(_ m: TrainingMoments.Moment) -> String {
        switch m.kind {
        case .firstSession: return String(localized: "Your first session. A great start!")
        case .firstEnoughWeek: return String(localized: "Your first week with enough movement. Well done!")
        case .comeback: return String(localized: "You are back. That is the hardest step.")
        case .walkStepUp:
            return String(localized: "Walking plan: on to step \(m.step ?? 0) of \(m.of ?? 0)")
        case .runStepUp:
            return String(localized: "Running plan: on to step \(m.step ?? 0) of \(m.of ?? 0)")
        case .walkPlanDone: return String(localized: "You reached the last step of your walking plan!")
        case .runPlanDone: return String(localized: "You reached the last step of your running plan!")
        }
    }

    // MARK: Load at a glance (Paket 1)

    static var loadCalendarTitle: String { String(localized: "This week's load") }
    static var previousWeek: String { String(localized: "Previous week") }
    static var nextWeek: String { String(localized: "Next week") }
    static var strengthLane: String { String(localized: "Strength") }
    static var cardioLane: String { String(localized: "Cardio") }
    static var usualZone: String { String(localized: "Your usual") }

    static func learning(lane: TrainingLaneKind, day: Int, of total: Int) -> String {
        lane == .strength
            ? String(localized: "Strength: getting to know you, day \(day) of \(total)")
            : String(localized: "Cardio: getting to know you, day \(day) of \(total)")
    }

    static func enoughSource(ownGoal: Bool) -> String {
        ownGoal ? String(localized: "Against your own weekly goal")
                : String(localized: "Against the WHO guideline for your focus")
    }

    // MARK: How was yesterday? (Q72) and the modes

    static var yesterdayTitle: String { String(localized: "How was yesterday?") }
    static func yesterdayEffort(_ sport: String) -> String { String(localized: "How hard did \(sport) feel?") }
    static func effort(_ e: YesterdayCheck.Effort) -> String {
        switch e {
        case .easy: return String(localized: "Easy")
        case .moderate: return String(localized: "Medium")
        case .hard: return String(localized: "Hard")
        }
    }
    static var sorenessQuestion: String { String(localized: "Sore muscles today?") }
    static func soreness(_ s: YesterdayCheck.Soreness) -> String {
        switch s {
        case .none: return String(localized: "No")
        case .some: return String(localized: "A little")
        case .alot: return String(localized: "A lot")
        }
    }
    static var modeTitle: String { String(localized: "Training view") }
    static func modeName(_ m: TrainingDetailMode) -> String {
        m == .simple ? String(localized: "Simple") : String(localized: "Detailed")
    }
    static var modeCaption: String {
        String(localized: "Simple shows what to do today and why. Detailed adds the bands, the method and the Lab.")
    }
    static var offerDetailed: String {
        String(localized: "You have trained for four weeks. Want to see more detail about your training?")
    }
    static var showDetailed: String { String(localized: "Show more detail") }
    static var keepSimple: String { String(localized: "Keep it simple") }

    // MARK: Body care (Q73)

    static func part(_ p: BodyCare.Part) -> String {
        switch p {
        case .knee: return String(localized: "Knee")
        case .hip: return String(localized: "Hip")
        case .ankle: return String(localized: "Ankle")
        case .back: return String(localized: "Back")
        case .shoulder: return String(localized: "Shoulder")
        case .elbow: return String(localized: "Elbow")
        case .wrist: return String(localized: "Wrist")
        case .neck: return String(localized: "Neck")
        }
    }

    static func sparing(_ m: BodyCare.Mark) -> String {
        if let until = m.until {
            return String(localized: "Going easy on: \(part(m.part)), until \(until)")
        }
        return String(localized: "Going easy on: \(part(m.part))")
    }

    static var goEasyOn: String { String(localized: "Go easy on…") }
    static var goEasyCaption: String {
        String(localized: "Exercises for this part keep their weight, and a knee, hip or ankle keeps the walking and running plans on their step.")
    }
    static var oneWeek: String { String(localized: "One week") }
    static var twoWeeks: String { String(localized: "Two weeks") }
    static var untilRemoved: String { String(localized: "Until I remove it") }
    static var remove: String { String(localized: "Remove") }
    static var painCheck: String {
        String(localized: "Your sessions hurt more than once in two weeks. Please have it looked at before you step up again.")
    }

    // MARK: Plans (Q37, Q69)

    static func planName(_ kind: LadderPlan.Kind) -> String {
        kind == .walk ? String(localized: "Walking plan") : String(localized: "Running plan")
    }

    static func tierName(_ tier: LadderPlan.Tier) -> String {
        tier == .beginner ? String(localized: "Run and walk") : String(localized: "Easy runs")
    }

    static func stepOf(_ step: Int, _ count: Int) -> String {
        String(localized: "Stage \(step + 1) of \(count)")
    }

    private static func minutes(_ m: Double) -> String {
        m.formatted(.number.precision(.fractionLength(0...1)).locale(AppLanguage.activeLocale))
    }

    private static func block(_ b: LadderBlock) -> String {
        let m = minutes(b.minutes)
        switch b.kind {
        case .walk: return String(localized: "\(m) min easy walking")
        case .briskWalk: return String(localized: "\(m) min brisk walking")
        case .incline: return String(localized: "\(m) min uphill")
        case .easyRun: return String(localized: "\(m) min easy running")
        case .steadyRun: return String(localized: "\(m) min steady running")
        }
    }

    /// The session in one line: "5 min easy walking, then 8 × 1 min easy running and 2 min easy walking".
    static func session(_ step: LadderStep) -> String {
        var parts: [String] = []
        var i = 0
        let blocks = step.blocks
        while i < blocks.count {
            let b = blocks[i]
            if b.repeats > 1, i + 1 < blocks.count, blocks[i + 1].repeats == b.repeats {
                parts.append(String(localized: "\(b.repeats) × \(block(b)) and \(block(blocks[i + 1]))"))
                i += 2
            } else {
                parts.append(block(b))
                i += 1
            }
        }
        return parts.joined(separator: String(localized: ", then "))
    }

    static var startWalkPlan: String { String(localized: "Start a walking plan") }
    static var startRunPlan: String { String(localized: "Start a running plan") }
    static var endPlan: String { String(localized: "End the plan") }
    static var today: String { String(localized: "Today") }
    static var days: String { String(localized: "Days") }
    static var startAt: String { String(localized: "Start at") }
    static var startPlan: String { String(localized: "Start") }
    static var cancel: String { String(localized: "Cancel") }
    static var save: String { String(localized: "Save") }

    // MARK: Settings (Q67, Q68)

    static var healthAndSafety: String { String(localized: "Health and safety") }
    static var pregnancy: String { String(localized: "Pregnancy") }
    static var notPregnant: String { String(localized: "Not pregnant") }
    static var pregnant: String { String(localized: "Pregnant") }
    static var afterBirth: String { String(localized: "After the birth") }
    static var knownCondition: String { String(localized: "A known heart, metabolic or kidney condition") }
    static var knownConditionCaption: String {
        String(localized: "Then NOOP suggests asking your doctor before you start or step up.")
    }
    static var pulseCaption: String {
        String(localized: "If yes, effort is counted by how hard it feels and by your steps. No name is stored.")
    }
    static var notAnswered: String { String(localized: "Not answered") }
    static var yes: String { String(localized: "Yes") }
    static var no: String { String(localized: "No") }

    static var markDone: String { String(localized: "Done") }
    static var markPainful: String { String(localized: "Done, but it hurt") }
    static var markSkipped: String { String(localized: "Skipped") }
    static var undo: String { String(localized: "Undo") }
    static var painNote: String {
        String(localized: "A session that hurt does not count toward the next step. If pain lasts three days or more, have it looked at.")
    }
}
