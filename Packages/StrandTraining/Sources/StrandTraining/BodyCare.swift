import Foundation

// MARK: - "Go easy on my knee" (Training Load plan §9.7, Q73)
//
// The wearer can mark a body part to spare, with an end date or until removed. Every planner reads it: the strength
// plan holds the load of exercises that work the muscles around that part (never more than last time), and a marked
// knee, hip or ankle holds the walking and running plans' steps. When sessions hurt twice within two weeks, the app
// suggests having it looked at (Q73). Nothing here diagnoses; it only stops asking for more.

public enum BodyCare {

    public enum Part: String, Codable, CaseIterable, Sendable {
        case knee, hip, ankle, back, shoulder, elbow, wrist, neck

        /// Muscles (the exercise catalogue's ids) whose work loads the part.
        public var muscles: Set<String> {
            switch self {
            case .knee: return ["quadriceps", "hamstrings", "adductors", "abductors", "calves"]
            case .hip: return ["glutes", "hip_flexors", "adductors", "abductors", "hamstrings"]
            case .ankle: return ["calves", "tibialis"]
            case .back: return ["lower_back", "upper_back", "lats", "obliques"]
            case .shoulder: return ["front_delts", "side_delts", "rear_delts", "rotator_cuff", "chest", "upper_chest",
                                    "lower_chest", "upper_traps", "serratus"]
            case .elbow: return ["biceps", "triceps", "forearms"]
            case .wrist: return ["forearms"]
            case .neck: return ["upper_traps", "lower_traps"]
            }
        }

        /// A part walking and running load with every step.
        public var carriesSteps: Bool { self == .knee || self == .hip || self == .ankle }
    }

    /// One marked part and the day it may be loaded again (nil: until removed).
    public struct Mark: Codable, Equatable, Sendable {
        public let part: Part
        public let until: String?
        public init(part: Part, until: String?) { self.part = part; self.until = until }
    }

    /// The stored setting both platforms keep the marks under.
    public static let settingsKey = "training.bodyCare"

    public static func decode(_ raw: String?) -> [Mark] {
        guard let raw, let data = raw.data(using: .utf8),
              let marks = try? JSONDecoder().decode([Mark].self, from: data) else { return [] }
        return marks
    }

    public static func encode(_ marks: [Mark]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(marks)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    /// The marks in force on `today` (an end day is the last day spared).
    public static func active(_ marks: [Mark], today: String) -> [Mark] {
        marks.filter { $0.until.map { $0 >= today } ?? true }
    }

    /// Adds or replaces the mark of a part.
    public static func setting(_ marks: [Mark], _ mark: Mark) -> [Mark] {
        marks.filter { $0.part != mark.part } + [mark]
    }

    /// Whether an exercise works a spared part: its primary or a secondary muscle loads it.
    public static func spares(primaryMuscle: String?, secondary: [String], active: [Mark]) -> Bool {
        let muscles = Set([primaryMuscle].compactMap { $0 } + secondary)
        return active.contains { !$0.part.muscles.isDisjoint(with: muscles) }
    }

    /// Whether the walking and running plans hold their step: a spared knee, hip or ankle.
    public static func holdsSteps(_ active: [Mark]) -> Bool { active.contains { $0.part.carriesSteps } }

    /// Sessions marked painful within this many days that suggest having it looked at (Q73).
    public static let painWindowDays = 14
    public static let painSessions = 2

    /// Whether repeated pain suggests having it looked at: `painfulDays` are the days of sessions the wearer marked
    /// painful.
    public static func suggestCheck(painfulDays: [String], today: String) -> Bool {
        let from = PlannedWeek.addDays(today, -(painWindowDays - 1))
        return painfulDays.filter { $0 >= from && $0 <= today }.count >= painSessions
    }
}
