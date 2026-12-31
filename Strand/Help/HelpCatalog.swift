import Foundation

/// The one help source (owner 2026-11-28, onboarding round 7): every "where is it, how do I do it" answer the
/// app gives is written here once. The How it works page, the tour, the first-time tips and the coach all read
/// from it, so they cannot tell the wearer two different things and every sentence is translated once. Shared
/// with the Android core, which serves the same topics through `help.topics`.
///
/// A topic names where "Show me" leads as a `HelpTarget`, a platform-neutral key each app maps to its own
/// screens. The text says where a thing is in words, so a topic still helps where a platform cannot jump.
///
/// Analysis migration required: no. Presentation only.
enum HelpTopic: String, CaseIterable, Codable, Sendable {
    // Today
    case editTiles, arrangePages, rings, todayAdvice, momentum, bell, status, logEntry, logFood, logWeight
    // Strap
    case strapWearCharge, strapNotConnecting, whoopApp
    // Values
    case firstDays, fixNight, setAlarm, hrvRestingHR, coreBattery
    // Training
    case startWorkout, logSet, importWorkouts, trainingLoad
    // Goals and coach
    case setGoal, coach
    // Data and help
    case backup, importHistory, designs, reportProblem

    enum Section: String, CaseIterable, Sendable {
        case today, strap, values, training, goalsCoach, data

        var title: String {
            switch self {
            case .today: return String(localized: "Today")
            case .strap: return String(localized: "Your strap")
            case .values: return String(localized: "Your values")
            case .training: return String(localized: "Training")
            case .goalsCoach: return String(localized: "Goals and coach")
            case .data: return String(localized: "Your data and help")
            }
        }
    }

    var section: Section {
        switch self {
        case .editTiles, .arrangePages, .rings, .todayAdvice, .momentum, .bell, .status, .logEntry, .logFood, .logWeight: return .today
        case .strapWearCharge, .strapNotConnecting, .whoopApp: return .strap
        case .firstDays, .fixNight, .setAlarm, .hrvRestingHR, .coreBattery: return .values
        case .startWorkout, .logSet, .importWorkouts, .trainingLoad: return .training
        case .setGoal, .coach: return .goalsCoach
        case .backup, .importHistory, .designs, .reportProblem: return .data
        }
    }

    var title: String {
        switch self {
        case .editTiles: return String(localized: "Change your Today tiles")
        case .arrangePages: return String(localized: "Arrange Sleep, Training and Health")
        case .rings: return String(localized: "What Charge, Rest and Effort tell you")
        case .todayAdvice: return String(localized: "The advice for today")
        case .momentum: return String(localized: "What Momentum shows")
        case .bell: return String(localized: "The bell and your Inbox")
        case .status: return String(localized: "Sick, injured or taking a break")
        case .logEntry: return String(localized: "Add an entry")
        case .logFood: return String(localized: "Log food")
        case .logWeight: return String(localized: "Log your weight")
        case .strapWearCharge: return String(localized: "Wear, charge and sync your strap")
        case .strapNotConnecting: return String(localized: "When your strap does not connect")
        case .whoopApp: return String(localized: "Why not the official WHOOP app")
        case .firstDays: return String(localized: "Why the first days are not exact yet")
        case .fixNight: return String(localized: "Correct a night")
        case .setAlarm: return String(localized: "Set an alarm")
        case .hrvRestingHR: return String(localized: "HRV and resting heart rate, simply put")
        case .coreBattery: return String(localized: "What the Core Battery shows")
        case .startWorkout: return String(localized: "Start and record a workout")
        case .logSet: return String(localized: "Log a set")
        case .importWorkouts: return String(localized: "Bring in workouts from Apple Health or Hevy")
        case .trainingLoad: return String(localized: "What Training Load tells you")
        case .setGoal: return String(localized: "Set a goal")
        case .coach: return String(localized: "Connect the coach and ask it")
        case .backup: return String(localized: "Set up a backup and restore it")
        case .importHistory: return String(localized: "Import your history")
        case .designs: return String(localized: "Change how Forge looks")
        case .reportProblem: return String(localized: "Report a problem")
        }
    }

    /// One or two sentences: where it is and how it goes, in plain words.
    var body: String {
        switch self {
        case .editTiles:
            return String(localized: "Tap Arrange page under the tiles on Today, or hold any tile. Drag tiles to move them, use the corner buttons to resize or remove one. Add more with Add a widget.")
        case .arrangePages:
            return String(localized: "Hold a section on Sleep, Training or Health for a moment. The page turns into cards: drag one onto another to move it, the minus hides it and Done ends. Hidden sections wait at the bottom with a plus.")
        case .rings:
            return String(localized: "Charge says how ready your body is today, Rest how well you slept and Effort how much you have done so far. Tap a ring to see what shaped it.")
        case .todayAdvice:
            return String(localized: "The card under the rings says what suits today and why, measured against your week and your goal. Swipe it aside once you have read it. When your coach suggests a session you can accept it there, or tap the card to change it or pick another.")
        case .momentum:
            return String(localized: "Momentum gathers what stands out about you right now, such as a better night or a goal coming closer. Swipe a row on the tile to put it away for today; the Momentum page keeps everything.")
        case .bell:
            return String(localized: "A bell appears at the top of Today when something new is waiting. Tap it to open your Inbox. You also find the Inbox in the list at the end of Today.")
        case .status:
            return String(localized: "Tap the status under the date on Today to say you are sick, injured or on a break. Forge then stops pushing you to train and reads your values with that in mind.")
        case .logEntry:
            return String(localized: "Tap the plus at the top of a main page. What is due stands first, then food, drinks, your journal and a workout. Everything else is under More.")
        case .logFood:
            return String(localized: "Tap the plus at the top of a main page and pick Food. There you search for a food, scan a barcode or enter only the calories.")
        case .logWeight:
            return String(localized: "Tap the plus at the top of a main page. Type what the scale shows in the weight row and tap Save. Tap Today there to choose another day.")
        case .strapWearCharge:
            return String(localized: "Wear the strap snug above the wrist bone, day and night. Charge it once it runs low, ideally in the morning. Keep Forge nearby so it can collect what the strap stored.")
        case .strapNotConnecting:
            return String(localized: "Make sure Bluetooth is on and the strap has charge, then open Devices and tap Connect. If no other app is holding the strap, it usually connects within a minute.")
        case .whoopApp:
            return String(localized: "Keep your strap away from the official WHOOP app. It can install new firmware that locks the strap for Forge. That cannot be undone.")
        case .firstDays:
            return String(localized: "Forge learns what is usual for you from your own nights. Charge shows its first value after four nights and is settled after about two weeks.")
        case .fixNight:
            return String(localized: "Open Sleep, pick the night and change when you went to bed or woke up. Forge then scores that night again.")
        case .setAlarm:
            return String(localized: "Open Sleep and tap Alarms in the list at the bottom. Set your wake time and turn the alarm on. Your strap then wakes you with a buzz on your wrist.")
        case .hrvRestingHR:
            return String(localized: "HRV, short for heart rate variability, is how much your heartbeat varies at rest; higher than your usual means you are well recovered. Resting heart rate is your lowest calm pulse at night; lower than usual is a good sign.")
        case .coreBattery:
            return String(localized: "The Core Battery is your energy for the rest of the day. It starts with your night and sinks with training, stress and time awake. It is an estimate, how you feel counts more.")
        case .startWorkout:
            return String(localized: "Tap the plus at the top of a main page and pick Start workout. Your strap records your heart rate while you train.")
        case .logSet:
            return String(localized: "Start a strength workout. Enter weight and repetitions in the row of the set, then tap its check mark.")
        case .importWorkouts:
            return String(localized: "Tap the person at the top of a page, then Data and Data sources. Connect Apple Health or Hevy there. Workouts recorded there then show up in Forge by themselves.")
        case .trainingLoad:
            return String(localized: "Training Load compares what you did in the last days with what you are used to. In the good range you get fitter, far above it you need more rest. You find it on Training after about two weeks.")
        case .setGoal:
            return String(localized: "Tap the person at the top of a page, then My goals. Choose what you want to reach, such as a weight, more strength days or better sleep. Forge shows each day how close you are.")
        case .coach:
            return String(localized: "The coach needs an AI service. Tap the person at the top of a page, then the gear and AI Coach to connect one. After that, tap the coach button at the top of a main page and ask what you like.")
        case .backup:
            return String(localized: "Everything Forge stores stays on this phone. Tap the person at the top of a page, then Data and Backup. Choose a folder there, so a lost or new phone does not mean lost data.")
        case .importHistory:
            return String(localized: "Tap the person at the top of a page, then Data and Data sources. There you bring in your past from WHOOP, Apple Health, Fitbit, Garmin, Oura and other apps.")
        case .designs:
            return String(localized: "Tap the person at the top of a page, then the gear and Appearance. There are seven looks, and you can make one of your own.")
        case .reportProblem:
            return String(localized: "Tap the person at the top of a page, then Help. There you share the strap log and report what went wrong. The log helps find the cause quickly.")
        }
    }

    /// A symbol for the row. SF Symbols on Apple; Android maps the same names to its own icons.
    var symbol: String {
        switch self {
        case .editTiles: return "square.grid.2x2"
        case .arrangePages: return "hand.tap"
        case .rings: return "circle.circle"
        case .todayAdvice: return "lightbulb"
        case .momentum: return "sparkle"
        case .bell: return "bell"
        case .status: return "cross.case"
        case .logEntry: return "square.and.pencil"
        case .logFood: return "fork.knife"
        case .logWeight: return "figure.stand"
        case .strapWearCharge: return "battery.75percent"
        case .strapNotConnecting: return "antenna.radiowaves.left.and.right"
        case .whoopApp: return "exclamationmark.shield"
        case .firstDays: return "calendar"
        case .fixNight: return "bed.double"
        case .setAlarm: return "alarm"
        case .hrvRestingHR: return "heart"
        case .coreBattery: return "circle.dotted.circle"
        case .startWorkout: return "figure.run"
        case .logSet: return "dumbbell"
        case .importWorkouts: return "arrow.down.circle"
        case .trainingLoad: return "chart.bar"
        case .setGoal: return "flag"
        case .coach: return "sparkles"
        case .backup: return "externaldrive"
        case .importHistory: return "clock.arrow.circlepath"
        case .designs: return "paintpalette"
        case .reportProblem: return "ladybug"
        }
    }

    /// Where "Show me" leads, or nil when the topic is a piece of advice with no place of its own.
    var target: HelpTarget? {
        switch self {
        case .editTiles: return .todayEdit
        case .rings, .todayAdvice, .firstDays, .coreBattery, .trainingLoad: return .today
        case .momentum: return .momentum
        case .bell: return .updates
        case .status: return .status
        case .logEntry, .logFood, .logWeight: return .add
        case .startWorkout, .logSet: return .startWorkout
        case .strapWearCharge, .strapNotConnecting: return .devices
        case .whoopApp: return nil
        case .fixNight, .arrangePages: return .sleep
        case .setAlarm: return .alarms
        case .hrvRestingHR: return .metricHRV
        case .importWorkouts, .importHistory: return .dataSources
        case .setGoal: return .goals
        case .coach: return .coachSettings
        case .backup: return .backupSync
        case .designs: return .appearance
        case .reportProblem: return .settingsHelp
        }
    }
}

/// A place in the app, named the same on both platforms. Each app maps it to its own navigation.
enum HelpTarget: String, CaseIterable, Codable, Sendable {
    case today, todayEdit, momentum, updates, status, add
    case devices, sleep, alarms, metricHRV, dataSources, goals, coachSettings, backupSync, settingsHelp
    /// Reached from the search and from the help since the usability round: a workout started now, the sheet that adds a
    /// sleep, and the page that holds everything about the stored data.
    case startWorkout, addSleep, data
    /// The look of the app, from "Finish setting up".
    case appearance
}

enum HelpCatalog {
    /// The topics in the order the page lists them, section by section.
    static var topics: [HelpTopic] { HelpTopic.allCases }

    /// The topics whose title or text contains every word of `query`, ignoring case and accents. An empty query
    /// returns every topic.
    static func search(_ query: String, in topics: [HelpTopic] = HelpTopic.allCases) -> [HelpTopic] {
        let words = query.split(whereSeparator: \.isWhitespace).map { fold(String($0)) }.filter { !$0.isEmpty }
        guard !words.isEmpty else { return topics }
        return topics.filter { topic in
            let haystack = fold(topic.title + " " + topic.body + " " + topic.section.title)
            return words.allSatisfy { haystack.contains($0) }
        }
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    // MARK: - The coach

    /// The marker the coach ends a reply with when one topic answers the wearer's question.
    static let markerPrefix = "[[show:"

    /// The coach's part of the help source: the topics in the wearer's language, and the rule to end an
    /// answer about the app with the marker for the one topic that fits, so the chat can offer "Show me".
    static var coachClause: String {
        let list = HelpTopic.allCases.map { "- \($0.rawValue): \($0.title). \($0.body)" }.joined(separator: "\n")
        return """
        APP GUIDE. When the wearer asks where something is in Forge or how to do something in the app, answer \
        from this guide in one or two sentences and never describe a screen or button that is not in it. If \
        one topic fits, end the reply with a line holding only [[show:TOPIC]] with that topic's id, so the app \
        can offer a button that leads there. Use at most one such line and only for questions about the app, \
        never for health advice.
        \(list)
        """
    }

    /// Splits a coach reply into the text to show and the topic its marker names. The marker is removed even
    /// when it names no known topic, so a mistyped one never reaches the screen.
    static func split(_ reply: String) -> (text: String, topic: HelpTopic?) {
        guard reply.contains(markerPrefix) else { return (reply, nil) }
        var topic: HelpTopic?
        var text = reply
        while let start = text.range(of: markerPrefix) {
            guard let end = text.range(of: "]]", range: start.upperBound..<text.endIndex) else {
                // A marker still streaming in: hide it from where it starts.
                text = String(text[..<start.lowerBound])
                break
            }
            let id = text[start.upperBound..<end.lowerBound].trimmingCharacters(in: .whitespaces)
            if topic == nil { topic = HelpTopic(rawValue: id) }
            text.removeSubrange(start.lowerBound..<end.upperBound)
        }
        return (text.trimmingCharacters(in: .whitespacesAndNewlines), topic)
    }
}
