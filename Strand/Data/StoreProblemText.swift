import Foundation
import WhoopStore

/// The page that says the store did not open and what can be done, and the one that says what a rebuild carried over:
/// one text for both phones and the Mac. The iPhone and the Mac draw it in `StoreProblemView`, Android gets it as JSON
/// through `storage.problem` (`CoreStoreRescue`).
///
/// Every sentence says only what `StoreOpenProblem` can know from the error.
///
/// Analysis migration required: no. Presentation only.
struct StoreProblemPage: Encodable, Equatable {
    enum Step: String, Encodable, CaseIterable { case retry, copy, restore, report, rebuild }

    struct Action: Encodable, Equatable {
        let step: Step
        let title: String
        let detail: String?
    }

    let title: String
    let lines: [String]
    let actions: [Action]
    /// For the log and the problem report: the kind, SQLite's code and the step. No path, no data.
    let code: String

    init(_ problem: StoreOpenProblem) {
        code = problem.diagnosticCode
        let strap = String(localized: "Your strap keeps its history for a while. Forge takes nothing from it until your data opens again.")
        switch problem.kind {
        case .unreadable:
            title = String(localized: "Forge can't read your data right now")
            lines = [String(localized: "The system does not let Forge read the file with your data at the moment. This often passes by itself. If it stays, restart your device."),
                     strap]
        case .diskFull:
            title = String(localized: "No free space left")
            lines = [String(localized: "Forge needs some free space to open your data and found too little. Free some space, then try again."), strap]
        case .newer:
            title = String(localized: "Your data comes from a newer Forge")
            lines = [String(localized: "A newer version of Forge has used this data and this version can't open it. Install the newest version of Forge. Nothing was changed."),
                     strap]
        case .damaged:
            title = String(localized: "The file with your data is damaged")
            lines = [String(localized: "Forge can't open it as it is. Much of it may still be readable. Nothing was deleted."), strap]
        case .foreign:
            title = String(localized: "Forge does not recognise this file")
            lines = [String(localized: "Where your data should be lies a file that does not look like one Forge made. Forge has not changed it."), strap]
        case .migrationFailed:
            title = String(localized: "Your data could not be updated")
            lines = [String(localized: "This version of Forge stores your data a little differently and one step of the change did not work. Your data from before that step is still there."),
                     strap]
        }
        actions = Self.steps(problem).map(Self.action)
    }

    static func steps(_ problem: StoreOpenProblem) -> [Step] {
        problem.canRebuild ? [.retry, .copy, .restore, .report, .rebuild] : [.retry, .report]
    }

    private static func action(_ step: Step) -> Action {
        switch step {
        case .retry:
            return Action(step: step, title: String(localized: "Try again"), detail: nil)
        case .copy:
            return Action(step: step, title: String(localized: "Save a copy of your data"),
                          detail: String(localized: "The file as it is, for safekeeping."))
        case .restore:
            return Action(step: step, title: String(localized: "Restore from a backup"),
                          detail: String(localized: "If you have one. The file that is here now is kept."))
        case .report:
            return Action(step: step, title: String(localized: "Report a problem"),
                          detail: String(localized: "The cause is filled in. You see everything before you send it."))
        case .rebuild:
            return Action(step: step, title: String(localized: "Rebuild your data"),
                          detail: String(localized: "A new file with everything that can still be read. The old one is kept."))
        }
    }

    /// The first line of the problem report, which the wearer can change.
    static func reportDraft(code: String) -> String {
        String(localized: "Forge could not open my data (\(code)).")
    }
}

/// The question before a rebuild, and what went wrong with one.
enum StoreRebuildText {
    static func question(_ problem: StoreOpenProblem) -> String {
        let basis = String(localized: "Forge makes a new file and carries over everything it can still read. The old file stays on this device. This can take a few minutes, so keep Forge open.")
        guard problem.kind == .newer else { return basis }
        return basis + " " + String(localized: "Installing the newest version is the better way: what only that version knows would stay behind.")
    }

    static var emptyQuestion: String {
        String(localized: "Nothing could be read from the old file. You can restore a backup instead, or start with empty data. The old file stays on this device.")
    }

    static func message(_ error: StoreRescueError) -> String {
        switch error {
        case .notEnoughSpace(let needed, let free):
            let sizes = [needed, free].map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }
            return String(localized: "A rebuild needs \(sizes[0]) of free space. There are \(sizes[1]). Nothing was changed.")
        case .notNow:
            return String(localized: "Forge could not start this right now. Close Forge, open it again and try once more.")
        case .nothingReadable:
            return emptyQuestion
        case .failed:
            return String(localized: "The rebuild did not work. Your file is as it was before.")
        }
    }

    /// The short word of an error, which travels to Android and into the log.
    static func code(_ error: StoreRescueError) -> String {
        switch error {
        case .notEnoughSpace: return "notEnoughSpace"
        case .notNow: return "notNow"
        case .nothingReadable: return "nothingReadable"
        case .failed(let why): return "failed:" + why
        }
    }
}

/// What a rebuild carried over and what it left.
struct StoreRebuildResult: Encodable, Equatable {
    struct Row: Encodable, Equatable {
        let name: String
        let value: String
    }

    let title: String
    let text: String
    let carried: [Row]
    let left: [Row]

    init(_ report: StoreRescueReport) {
        if report.startedEmpty {
            title = String(localized: "Forge starts with empty data")
            text = String(localized: "Nothing could be read from the old file. It is still on this device.")
        } else if report.complete {
            title = String(localized: "Your data is back")
            text = String(localized: "Everything came over. The old file is still on this device.")
        } else {
            title = String(localized: "Your data was rebuilt")
            text = String(localized: "What could still be read came over. The old file is still on this device.")
        }
        let lines = report.lines
        carried = lines.filter { $0.carried > 0 }.map { Row(name: Self.name($0.group), value: $0.carried.formatted(.number)) }
        left = lines.filter { $0.left > 0 || $0.incomplete }.map { line in
            let value = line.incomplete || line.left == 0 ? String(localized: "A part") : line.left.formatted(.number)
            return Row(name: Self.name(line.group), value: value)
        }
    }

    private static func name(_ group: StoreRescueReport.Group) -> String {
        switch group {
        case .readings: return String(localized: "Strap readings")
        case .nights: return String(localized: "Nights")
        case .days: return String(localized: "Days")
        case .workouts: return String(localized: "Workouts")
        case .plans: return String(localized: "Training plans")
        case .food: return String(localized: "Food entries")
        case .body: return String(localized: "Weigh-ins")
        case .journal: return String(localized: "Journal answers")
        case .health: return String(localized: "Health records")
        case .coach: return String(localized: "Coach messages")
        case .other: return String(localized: "Other records")
        }
    }
}

/// What a demo start shows without a broken file: the name of a `StoreOpenProblem.Kind`, or `result` and `empty` for
/// the page after a rebuild. Nothing on the device is touched and the buttons that would do something are inert.
enum StoreProblemDemo {
    case problem(StoreOpenProblem)
    case result(StoreRescueReport)

    init?(name: String) {
        switch name {
        case "result":
            self = .result(StoreRescueReport(
                carried: ["hrSample": 9_412_655, "sleepSession": 291, "dailyMetric": 304, "workout": 148, "foodLogEntry": 1_126,
                          "bodyWeightEntry": 63, "journal": 512],
                left: ["workout": 2], unreadable: ["hrSample"]))
        case "empty":
            self = .result(StoreRescueReport(carried: [:], startedEmpty: true))
        default:
            // The whole name of the kind, or the short word: `migration`, `full`.
            let word = name.lowercased()
            let kinds = StoreOpenProblem.Kind.allCases
            guard !word.isEmpty, let kind = kinds.first(where: { $0.rawValue.lowercased().contains(word) }) else { return nil }
            self = .problem(StoreOpenProblem(kind: kind, code: kind == .damaged ? 11 : nil))
        }
    }
}
