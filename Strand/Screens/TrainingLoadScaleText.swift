import Foundation
import StrandAnalytics
import StrandCore

/// The words of the Training Load scale, the same on every surface of both phones: the page, Today, the widget, the
/// notification and the coach. Nothing here judges; `AmountScale` and `LoadStrain` have done that.
enum TrainingLoadScaleText {
    static func lane(_ kind: TrainingLaneKind) -> String {
        kind == .strength ? String(localized: "Strength") : String(localized: "Cardio")
    }

    static func word(_ word: LoadAmountWord) -> String {
        switch word {
        case .tooLittle: return String(localized: "load.scale.tooLittle", defaultValue: "Too little")
        case .good: return String(localized: "load.scale.good", defaultValue: "Good")
        case .aLot: return String(localized: "load.scale.aLot", defaultValue: "A lot")
        case .easyWeek: return String(localized: "load.scale.easyWeek", defaultValue: "Easy week")
        case .soFar: return String(localized: "load.scale.soFar", defaultValue: "So far")
        case .notMeasured: return String(localized: "load.scale.notMeasured", defaultValue: "Not enough measured")
        case .resting: return String(localized: "load.scale.resting", defaultValue: "On a break")
        }
    }

    /// The amount itself: "180 min", or "3 days, 42 sets".
    static func amount(_ reading: LoadScaleReading) -> String {
        if reading.lane == .cardio { return String(localized: "\(reading.amount) min") }
        let days = reading.strengthDays == 1 ? String(localized: "1 day") : String(localized: "\(reading.strengthDays) days")
        guard reading.amount > 0 else { return days }
        return "\(days), " + (reading.amount == 1 ? String(localized: "1 set") : String(localized: "\(reading.amount) sets"))
    }

    /// What the mark stands for.
    static func mark(_ lane: TrainingLoadScale.Lane) -> String {
        let value = lane.mark.value
        if lane.reading.lane == .cardio {
            switch lane.mark.kind {
            case .good: return String(localized: "Good from \(value) min")
            case .step: return String(localized: "Next step: \(value) min")
            case .goal, .ownGoal: return String(localized: "Your goal: \(value) min")
            }
        }
        switch lane.mark.kind {
        case .good: return String(localized: "Good from \(value) strength days")
        case .step: return value == 1 ? String(localized: "Next step: 1 strength day") : String(localized: "Next step: \(value) strength days")
        case .goal, .ownGoal: return String(localized: "Your goal: \(value) strength days")
        }
    }

    // MARK: The page's sentence

    /// The first line: what stands against training as before, else how the week adds up.
    /// The photo behind the headline: `little`, `good`, `alot`, `strained` or `easy`, with the wearer's own sex. Without one
    /// the pictures take turns. Assets `loadPhoto_<state>_<m|f>`, on Android `load_photo_<state>_<m|f>`.
    static func photo(_ scale: TrainingLoadScale, person: MedalSeries.Person?) -> String {
        let state = photoState(scale)
        let turn: MedalSeries.Person = ["good", "strained"].contains(state) ? .man : .woman
        return state + "_" + (person ?? turn).rawValue
    }

    static func photoState(_ scale: TrainingLoadScale) -> String {
        if scale.strain.holdsBack { return "strained" }
        let lanes = [scale.strength, scale.cardio].compactMap { $0 }
        let words = lanes.map(\.reading.word)
        if words.contains(.resting) || lanes.contains(where: \.isFirstWeekBack) { return "easy" }
        if scale.strain.message == .bigStep { return "alot" }
        if scale.unrated { return "good" }
        if words.contains(.aLot), words.allSatisfy(\.isEnough) { return "alot" }
        if words.contains(where: \.isEnough) || words.isEmpty { return "good" }
        return words.contains(.easyWeek) && !words.contains(.tooLittle) ? "easy" : "little"
    }

    static func headline(_ scale: TrainingLoadScale) -> String {
        if let line = strain(scale.strain.message) { return line }
        if scale.unrated { return String(localized: "Your amount is not rated. You see what you did.") }
        guard let strength = scale.strength, let cardio = scale.cardio else {
            return String(localized: "Move for an hour on most days, the way you like it. This page rates adults only.")
        }
        let words = [strength.reading.word, cardio.reading.word]
        if words.contains(.resting) { return String(localized: "You are on a break. Nothing is rated. Your goal stays.") }
        if strength.isFirstWeekBack || cardio.isFirstWeekBack {
            return String(localized: "First week back. Do a bit more than half of what you did before.")
        }
        switch (strength.reading.word.isEnough, cardio.reading.word.isEnough) {
        case (true, true):
            guard words.contains(.aLot) else { return String(localized: "A good amount of both. Keep it up.") }
            return keepsUp(scale) ? String(localized: "You do a lot. Your body is keeping up.")
                : String(localized: "You do a lot. We cannot see yet how your performance holds up.")
        case (true, false):
            return cardio.reading.word == .tooLittle ? String(localized: "Enough strength training. Your heart would like a bit more.")
                : String(localized: "Enough strength training this week.")
        case (false, true):
            return strength.reading.word == .tooLittle ? String(localized: "Enough cardio. Your muscles would like a bit more.")
                : String(localized: "Enough cardio this week.")
        case (false, false):
            if words.contains(.tooLittle) { return String(localized: "Your body would benefit from more movement.") }
            if words.contains(.easyWeek) { return String(localized: "A quiet week after good ones. That is fine.") }
            return String(localized: "Your first days are being counted.")
        }
    }

    /// Every lane that holds a lot has a performance the app can see, and it holds.
    private static func keepsUp(_ scale: TrainingLoadScale) -> Bool {
        for lane in [scale.strength, scale.cardio] {
            guard let lane, lane.reading.word == .aLot else { continue }
            if lane.performance != .held { return false }
        }
        return true
    }

    /// Nil where there is nothing to say.
    static func strain(_ message: StrainReading.Message) -> String? {
        switch message {
        case .none: return nil
        case .bigStep: return String(localized: "A lot more than you are used to. How you feel decides what comes next.")
        case .watch: return String(localized: "One sign points to tiredness. Keep an eye on it.")
        case .tooMuchNow: return String(localized: "This is more than you can take right now. Take a few easier days.")
        case .tooMuchStill: return String(localized: "Your performance has been down for three weeks and you still train hard. Take an easy week.")
        case .littleRecovery: return String(localized: "You train hard and recover too little. Take a few easier days and get more sleep.")
        case .notAtBest: return String(localized: "You are not at your best right now. Take it easier and look at sleep, food and stress.")
        case .notComingBack:
            return String(localized: "Your performance is still down although you eased off. Give it more rest and look at sleep, food and stress.")
        case .getChecked: return String(localized: "Your performance has been down for more than two months. Please have a doctor take a look.")
        case .back: return String(localized: "Your performance is back. The hard weeks are behind you.")
        }
    }

    /// What the message rests on, one short line each.
    static func reasons(_ scale: TrainingLoadScale, nights: RecoveryState) -> [String] {
        guard scale.strain.message != .none, scale.strain.message != .back else { return [] }
        var out: [String] = []
        for kind in [TrainingLaneKind.strength, .cardio] {
            guard let lane = scale.lane(kind) else { continue }
            if lane.inHardPhase {
                out.append(kind == .strength ? String(localized: "Much more strength training than usual")
                    : String(localized: "Much more cardio than usual"))
            }
            if lane.performance == .down {
                out.append(kind == .strength ? String(localized: "You lift less than a few weeks ago")
                    : String(localized: "Your heart works harder for the same distance"))
            }
        }
        if nights == .strained { out.append(String(localized: "Your nights show strain")) }
        if scale.feeling == .wornOut { out.append(String(localized: "You feel worn out")) }
        return out
    }

    /// Signs that belong to a doctor whatever the training says. Shown beside every message that asks to ease off.
    static func doctor(_ strain: StrainReading) -> String? {
        guard strain.holdsBack else { return nil }
        let signs = String(localized: "Fever, chest pain, fainting, a racing heart, shortness of breath or losing weight without wanting to are signs for a doctor.")
        return strain.suggestDoctor && strain.message != .getChecked
            ? String(localized: "You also feel worn out. Talk to a doctor if it does not get better.") + " " + signs : signs
    }

    // MARK: A lane's sentence

    static func sentence(_ lane: TrainingLoadScale.Lane, scale: TrainingLoadScale) -> String? {
        guard !scale.unrated else { return nil }
        let reading = lane.reading
        switch reading.word {
        case .resting: return nil
        case .notMeasured: return String(localized: "Too few days were measured to say more.")
        case .soFar: return String(localized: "This is what the first days hold. After a week you see how it adds up.")
        case .easyWeek: return String(localized: "A quiet week after good ones. That is fine.")
        case .aLot, .good:
            if lane.target.value > reading.counted { return belowGoal(lane, scale: scale) }
            if lane.inHardPhase {
                return String(localized: "This is a good amount and a big step up for you. Stay here for two weeks before you add more.")
            }
            // The word says it already.
            if reading.word == .good { return nil }
            return lane.performance == .held ? String(localized: "You do a lot. Your body is keeping up.")
                : String(localized: "You do a lot. We cannot see yet how your performance holds up.")
        case .tooLittle: return tooLittle(lane)
        }
    }

    private static func belowGoal(_ lane: TrainingLoadScale.Lane, scale: TrainingLoadScale) -> String {
        let value = lane.target.value
        if lane.reading.lane == .strength { return String(localized: "Good for your health. Your goal is \(value) strength days a week.") }
        if lane.target.kind == .goal, scale.cardioFocus == .loseWeight {
            return String(localized: "Good for your health. For losing weight, aim for \(value) min a week.")
        }
        return String(localized: "Good for your health. Your goal is \(value) min a week.")
    }

    private static func tooLittle(_ lane: TrainingLoadScale.Lane) -> String {
        let reading = lane.reading, step = lane.mark.kind == .step ? lane.mark.value : nil
        if reading.lane == .strength {
            return reading.strengthDays == 1
                ? String(localized: "One strength day already helps. A second one gets you to a good amount.")
                : String(localized: "This is too little, even if it is normal for you. One strength day is a good next step.")
        }
        if reading.missingToGood <= 30 { return String(localized: "Almost there. One short walk is missing.") }
        guard let step else { return String(localized: "This is too little, even if it is normal for you.") }
        if reading.amount >= step { return String(localized: "Your next step is done. That is how it grows.") }
        return String(localized: "This is too little, even if it is normal for you. \(step) min a week is a good next step.")
    }

    /// "Two days were not measured", nil without a gap.
    static func gap(_ lane: TrainingLoadScale.Lane) -> String? {
        guard lane.reading.word != .resting, lane.unmeasuredDays > 0 else { return nil }
        return lane.unmeasuredDays == 1 ? String(localized: "One day was not measured. You did at least this much.")
            : String(localized: "\(lane.unmeasuredDays) days were not measured. You did at least this much.")
    }

    /// What a usual week looks like, only as background.
    static func usual(_ lane: TrainingLoadScale.Lane) -> String? {
        guard let usual = lane.usual else { return nil }
        if lane.reading.lane == .cardio { return String(localized: "Your usual week: \(usual) min") }
        return usual == 1 ? String(localized: "Your usual week: one set") : String(localized: "Your usual week: \(usual) sets")
    }

    /// The whole lane read out, since the line itself is a picture.
    static func spoken(_ lane: TrainingLoadScale.Lane, scale: TrainingLoadScale) -> String {
        var parts = [self.lane(lane.reading.lane), amount(lane.reading)]
        if !scale.unrated { parts += [word(lane.reading.word), mark(lane)] }
        return parts.joined(separator: ", ")
    }

    // MARK: The question

    static let feelingQuestion = String(localized: "How have you felt this week?")
    static func feeling(_ feeling: WeekFeeling) -> String {
        switch feeling {
        case .fresh: return String(localized: "load.feeling.fresh", defaultValue: "Fresh")
        case .normal: return String(localized: "load.feeling.normal", defaultValue: "Normal")
        case .wornOut: return String(localized: "load.feeling.wornOut", defaultValue: "Worn out")
        }
    }
    static let skip = String(localized: "Skip")
    static let unratedTitle = String(localized: "Don't rate my amount")
    static let unratedNote = String(localized: "For example during pregnancy, with a disability or a chronic illness. You still see what you did.")
}
