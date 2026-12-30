import Foundation

/// The hints of the first two weeks, one a day, in the order a new wearer needs them: what the first days cannot show yet,
/// then what belongs to the goal, and each value only once it can be there. The names are help topics (`HelpTopic`), whose
/// words and places the hints use.
///
/// Analysis migration required: no. Presentation only.
public enum FirstTwoWeeks {
    public static let days = 14
    /// A tour that was started and left alone holds the hints back this long, not for good.
    public static let tourHoldsBackDays = 2

    /// The topics in their order. `goals` are the packages picked in the setup, the first counts most.
    public static func plan(goals: [String], answers: SetupAnswers) -> [String] {
        let strap = answers.device == nil || answers.device == .strap
        let trains = answers.trains != false
        var out: [String] = ["firstDays"]
        out.append(contentsOf: goals.first.map { forGoal($0, strap: strap, trains: trains) } ?? [])
        if strap { out.append("strapWearCharge") }
        out.append(contentsOf: ["backup", "todayAdvice", "hrvRestingHR", "coreBattery", "fixNight", "setGoal", "designs"])
        for goal in goals.dropFirst() { out.append(contentsOf: forGoal(goal, strap: strap, trains: trains)) }
        out.append(contentsOf: ["momentum", "status", "arrangePages", "bell"])
        if strap { out.append("setAlarm") }
        out.append(contentsOf: ["importHistory", "logWeight", "logFood"])
        var seen = Set<String>()
        var unique = out.filter { seen.insert($0).inserted }
        // The value of the morning comes on the fourth morning, so its explanation waits for the fifth day.
        let earliest = SetupValue.recovery.appears.nightsNeeded
        let late = ["hrvRestingHR", "coreBattery"]
        if let at = unique.firstIndex(where: late.contains), at < earliest {
            unique.removeAll(where: late.contains)
            unique.insert(contentsOf: late, at: min(earliest, unique.count))
        }
        // Training Load needs two weeks, so it is told at their end.
        if trains { unique.insert("trainingLoad", at: min(days - 1, unique.count)) }
        return unique
    }

    /// Topics that say nothing to somebody without the strap.
    public static func leftOut(_ device: SetupDevice?) -> Set<String> {
        device == nil || device == .strap ? [] : ["strapWearCharge", "strapNotConnecting", "whoopApp", "setAlarm"]
    }

    private static func forGoal(_ goal: String, strap: Bool, trains: Bool) -> [String] {
        switch goal {
        case "sleep": return strap ? ["setAlarm"] : ["fixNight"]
        case "weightLoss", "weightGain": return ["logFood", "logWeight"]
        case "strength": return trains ? ["logSet"] : []
        case "endurance": return trains ? ["importWorkouts"] : []
        default: return []
        }
    }
}

extension SetupValue.Appears {
    var nightsNeeded: Int {
        switch self {
        case .today: return 0
        case .firstNight: return 1
        case .nights(let count): return count
        }
    }
}
