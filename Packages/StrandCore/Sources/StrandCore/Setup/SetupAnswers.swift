import Foundation
import StrandTraining

/// What the setup asked about training. No other store holds these answers: the training profile is read from the log,
/// which is empty on the first day, and the Studio asks for days and place only when a plan is made. Both start from here
/// until they know better.
///
/// Analysis migration required: no. Presets for questions, nothing derived.
public struct SetupAnswers: Codable, Equatable, Sendable {
    /// Where the wearer trains, in the setup's words.
    public enum Place: String, Codable, CaseIterable, Sendable {
        case gym, home, without

        /// The Studio's place for it. Without equipment is training at home with nothing.
        public var intent: PlanIntent.Place { self == .gym ? .gym : .home }
    }

    public static let key = "onboarding.answers"
    /// The equipment a home can hold, as the setup lists it.
    public static let homeKit = ["dumbbell", "band", "kettlebell", "bench", "pull-up-bar", "barbell"]
    public static let dayOptions = Array(1...6)

    public var device: SetupDevice?
    /// nil until asked. `trains` false is "Not at the moment".
    public var trains: Bool?
    public var experience: TrainingExperience?
    public var days: Int?
    public var place: Place?
    /// What the wearer has at home, out of `homeKit`.
    public var kit: [String]?
    /// The equipment selection the setup last wrote, so it never replaces one the wearer made in the settings.
    public var writtenEquipment: [String]?

    public init() {}

    public static func load(_ defaults: UserDefaults = .standard) -> SetupAnswers {
        guard let raw = defaults.string(forKey: key), let data = raw.data(using: .utf8),
              let answers = try? JSONDecoder().decode(SetupAnswers.self, from: data) else { return SetupAnswers() }
        return answers
    }

    public func save(_ defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults.set(String(decoding: data, as: UTF8.self), forKey: Self.key)
    }

    /// What stands ticked for a home: what was said, dumbbells before anything was.
    public var homeItems: Set<String> { Set(kit ?? ["dumbbell"]) }

    /// The equipment ids the answer stands for. Empty is the app's own "everything", which is what a gym has.
    public var equipment: [String]? {
        switch place {
        case nil: return nil
        case .gym: return []
        case .without: return ["bodyweight"]
        case .home:
            return (Self.homeKit.filter(homeItems.contains) + ["bodyweight"]).sorted()
        }
    }

    /// The equipment selection to store, nil when nothing is to change: a selection the wearer made themselves stays.
    public func equipmentToStore(current: [String]) -> [String]? {
        guard let wanted = equipment else { return nil }
        let own = !current.isEmpty && Set(current) != Set(writtenEquipment ?? [])
        return own || Set(wanted) == Set(current) ? nil : wanted
    }

    /// The training experience: the higher of what the log shows and what the wearer said, so an answer helps on the first
    /// day and the log takes over once it shows more.
    public static func experience(log: TrainingExperience?, said: TrainingExperience?) -> TrainingExperience {
        let order: [TrainingExperience] = [.beginner, .intermediate, .advanced]
        let fromLog = log.flatMap(order.firstIndex(of:)) ?? 0
        let fromAnswer = said.flatMap(order.firstIndex(of:)) ?? 0
        return order[max(fromLog, fromAnswer)]
    }
}

/// The weekly goal the setup ends with: one, about what matters most, small enough for a first week.
public enum SetupWeeklyGoal {
    /// `metric` is a `PeriodMetric` raw value; its usual threshold applies.
    public struct Proposal: Equatable, Sendable {
        public let metric: String
        public let target: Int
    }

    /// `lead` is the first of the picked packages (`OnboardingPackage` raw value). Nobody who picked nothing gets a goal.
    public static func proposal(lead: String?, answers: SetupAnswers) -> Proposal? {
        guard let lead else { return nil }
        if lead == "sleep" { return Proposal(metric: "sleepNights", target: 5) }
        let forTraining = ["strength", "endurance", "weightGain", "weightLoss", "healthyAging"].contains(lead)
        guard forTraining else { return nil }
        if answers.trains != false, let days = answers.days, days > 0 { return Proposal(metric: "workouts", target: days) }
        return lead == "weightLoss" || lead == "healthyAging" ? Proposal(metric: "stepDays", target: 5) : nil
    }
}
