import Foundation
import StrandCore
import StrandTraining

/// The words of the setup's pages (`SetupFlow`), once for both phones: the iPhone reads them here, Android through
/// `onboarding.words`. A score's name comes as an argument, so a sentence stays right whichever names the wearer chose.
///
/// Analysis migration required: no. Presentation only.
enum SetupText {
    /// The first page's slogan (owner 2026-12-31), English in every language as a name is.
    static let slogan = "Forge yourself"
    static var promise: String { String(localized: "Reach your goals with your own data.") }

    // MARK: Pages

    static func title(_ step: SetupStep) -> String? {
        switch step {
        case .figure: return String(localized: "Who comes along?")
        case .goal: return String(localized: "What is your goal?")
        case .experience: return String(localized: "How long have you been training?")
        case .trainingDays: return String(localized: "How many days a week?")
        case .equipment: return String(localized: "Where do you train?")
        case .design: return String(localized: "Choose your look")
        case .values: return String(localized: "Your four values")
        default: return nil
        }
    }

    static func line(_ step: SetupStep) -> String? {
        switch step {
        case .figure: return String(localized: "Someone who helps you through the setup and speaks up on Today now and then. Or nobody.")
        case .goal: return String(localized: "Pick up to three, the most important first.")
        case .experience: return String(localized: "Your first training plan starts from this.")
        case .trainingDays: return String(localized: "Pick what fits a normal week, not your best one.")
        case .equipment: return String(localized: "Forge then suggests exercises you can do there.")
        case .design: return String(localized: "Tap one and the whole app changes with it.")
        case .values: return String(localized: "What each one tells you and when you see it for the first time.")
        default: return nil
        }
    }

    // MARK: Pictures
    // Assets `setupPhoto_<name>`, on Android `setup_photo_<name>`. A picture with a person comes as `_m` and `_f` and
    // follows the wearer's own sex; without one the pictures take turns.

    static func photo(_ package: OnboardingPackage, person: MedalSeries.Person?) -> String? {
        switch package {
        case .weightLoss: return "weight_" + (person ?? .woman).rawValue
        case .strength: return "muscle_" + (person ?? .man).rawValue
        case .endurance: return "fit_" + (person ?? .woman).rawValue
        case .sleep: return "sleep"
        default: return nil
        }
    }

    /// nil is "Not at the moment".
    static func photo(_ e: TrainingExperience?, person: MedalSeries.Person?) -> String {
        switch e {
        case .beginner: return "start_" + (person ?? .woman).rawValue
        case .intermediate: return "while_" + (person ?? .man).rawValue
        case .advanced: return "years_" + (person ?? .woman).rawValue
        case nil: return "pause"
        }
    }

    static func photo(_ place: SetupAnswers.Place) -> String { place.rawValue }
    static func photo(_ value: SetupValue) -> String { value == .coreBattery ? "battery" : value.rawValue }

    // MARK: Buttons

    static var skipSetup: String { String(localized: "Skip setup") }
    static var skipPage: String { String(localized: "Skip for now") }
    static var close: String { String(localized: "Close") }
    static var again: String { String(localized: "Set up again") }
    static var againLine: String { String(localized: "Goal, training, look and figure, page by page.") }

    // MARK: The figure

    static var noFigure: String { String(localized: "No figure") }

    /// What it says once it was chosen.
    static func greeting(_ who: Figure.Person) -> String {
        switch who {
        case .svea: return String(localized: "Hi, I am Svea! Shall we get you set up?")
        case .marv: return String(localized: "Marv. Nice to meet you. This will not take long.")
        case .grist: return String(localized: "Grist, reporting for duty. A few questions, then you may go.")
        }
    }

    /// What it says on the last page.
    static func farewell(_ who: Figure.Person) -> String {
        switch who {
        case .svea: return String(localized: "That was it! See you on Today.")
        case .marv: return String(localized: "Done. I will be on Today if you need me.")
        case .grist: return String(localized: "Setup complete. No complaints. Dismissed.")
        }
    }

    // MARK: The goal

    /// The four goals with a picture; the other packages follow as rows.
    static let leadGoals: [OnboardingPackage] = [.weightLoss, .strength, .endurance, .sleep]
    static var otherGoals: [OnboardingPackage] { OnboardingPackage.allCases.filter { !leadGoals.contains($0) } }

    static func goal(_ package: OnboardingPackage) -> String {
        switch package {
        case .strength: return String(localized: "Build muscle")
        case .endurance: return String(localized: "Get fitter")
        default: return package.title
        }
    }

    // MARK: Training

    static func experience(_ e: TrainingExperience) -> (title: String, line: String) {
        switch e {
        case .beginner: return (String(localized: "New to this"), String(localized: "Just starting, or starting again."))
        case .intermediate: return (String(localized: "A while"), String(localized: "Regularly for some months."))
        case .advanced: return (String(localized: "Years"), String(localized: "Regularly for two years or more."))
        }
    }
    static var noTraining: String { String(localized: "Not at the moment") }
    static var noTrainingLine: String { String(localized: "Then Forge leaves training plans out of the setup.") }

    static func days(_ count: Int) -> String {
        count == 1 ? String(localized: "One day a week") : String(localized: "\(count) days a week")
    }

    static func place(_ place: SetupAnswers.Place) -> (title: String, line: String) {
        switch place {
        case .gym: return (String(localized: "In a gym"), String(localized: "Machines, cables and free weights."))
        case .home: return (String(localized: "At home"), String(localized: "With what you have there."))
        case .without: return (String(localized: "Without equipment"), String(localized: "Your own body is enough."))
        }
    }
    static var kit: String { String(localized: "What do you have there?") }

    // MARK: The values

    /// The score names are catalogue keys, so they follow the wearer's choice of names.
    static func name(_ value: SetupValue) -> String {
        switch value {
        case .recovery: return String(localized: "Charge")
        case .sleep: return String(localized: "Rest")
        case .effort: return String(localized: "Effort")
        case .coreBattery: return EnergyBatteryText.name.words
        }
    }

    static func tells(_ value: SetupValue) -> String {
        switch value {
        case .recovery:
            return String(localized: "How ready your body is today. High means you can ask a lot of it, low means an easy day does you good.")
        case .sleep:
            return String(localized: "How well you slept: how long, how deep and how steady.")
        case .effort:
            return String(localized: "How much your heart has worked today. Over the days it becomes your Training Load, which shows whether you do too much or too little.")
        case .coreBattery:
            return String(localized: "Your energy for the rest of the day. It starts with your night and sinks with training, stress and time awake.")
        }
    }

    /// When it first appears, from the engines' own numbers.
    static func appears(_ value: SetupValue) -> String {
        switch value {
        case .effort:
            let days = SetupValue.trainingLoadDays
            return String(localized: "Starts today. Training Load needs \(days) days of wearing it.")
        case .coreBattery:
            let score = name(.recovery)
            return String(localized: "Comes together with your first \(score). It is an estimate.")
        case .recovery, .sleep:
            switch value.appears {
            case .today: return String(localized: "Starts today.")
            case .firstNight: return String(localized: "There after your first night.")
            case .nights(let nights): return String(localized: "First value after \(nights) nights. After about two weeks it knows you well.")
            }
        }
    }
    static var pastHelps: String { String(localized: "If you bring in your past from another app, it often goes faster.") }

    // MARK: The end

    /// The one next step. A strap that was left for later comes first: without it there is no night to wait for.
    static func next(device: SetupDevice, connected: Bool, again: Bool) -> (title: String, line: String) {
        if again { return (String(localized: "All set"), String(localized: "Your new answers count from now on.")) }
        if device == .strap, !connected {
            return (String(localized: "Connect your strap next"),
                    String(localized: "Open Devices and tap Connect. Then wear it tonight and see your first night tomorrow."))
        }
        return (String(localized: "Wear it tonight"),
                String(localized: "Tomorrow morning you see your first night. Until then you can start a workout."))
    }

    static var weeklyGoal: String { String(localized: "Your first weekly goal") }

    static func weeklyGoal(_ goal: SetupWeeklyGoal.Proposal) -> String {
        switch goal.metric {
        case "sleepNights": return String(localized: "\(goal.target) nights with at least 7 hours of sleep")
        case "stepDays":
            let steps = 8_000.formatted()
            return String(localized: "\(goal.target) days with at least \(steps) steps")
        default:
            return goal.target == 1 ? String(localized: "One workout") : String(localized: "\(goal.target) workouts")
        }
    }
}
