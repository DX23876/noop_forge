#if os(iOS)
import AppIntents
import Foundation
import StrandCore
import StrandTraining

// The everyday actions for Siri, Shortcuts and the Action button. Each one stores through the function its page uses, or
// opens the app on that page (`QuickActionInbox`). The Control Center twins are in `QuickControlIntents`.

// MARK: - Workout

/// An activity of the catalogue, by its stored name; shown in the wearer's language.
struct SportEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Activity"
    static let defaultQuery = SportEntityQuery()
    var id: String
    var name: String

    init(_ sport: WorkoutCatalog.Sport) {
        id = sport.name
        name = sport.displayName
    }

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
}

struct SportEntityQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [SportEntity] {
        identifiers.compactMap { id in WorkoutCatalog.sport(named: id).map { SportEntity($0) } }
    }

    func entities(matching string: String) async throws -> [SportEntity] {
        WorkoutCatalog.matching(string).map { SportEntity($0) }
    }

    /// The ones Siri knows by name: those used last, then the usual three.
    @MainActor
    func suggestedEntities() async throws -> [SportEntity] {
        WorkoutQuickStart.activities(recent: RecentSportsPrefs.recent()).map { SportEntity($0) }
    }
}

/// Opens Forge and starts the activity as the Training tab's one-tap start does, with the route and zone it had last
/// time. A workout that already runs is shown instead.
struct StartWorkoutIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a workout"
    static let description = IntentDescription("Opens Forge and starts a workout. Without an activity it starts the one you used last.")
    static let openAppWhenRun = true

    @Parameter(title: "Activity")
    var sport: SportEntity?

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionInbox.put(page: QuickActionRequest.Page.startWorkout.rawValue, sport: sport?.id)
        return .result()
    }
}

// MARK: - Food

struct LogFoodIntent: AppIntent {
    static let title: LocalizedStringResource = "Log food"
    static let description = IntentDescription("Opens Forge where you add food.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickActionInbox.put(page: QuickActionRequest.Page.logFood.rawValue)
        return .result()
    }
}

// MARK: - Water

/// One cup in the wearer's own unit, so nobody is asked for an amount. "Log Water" keeps its amount for the shortcuts
/// that already use it.
struct LogCupOfWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Glass of Water"
    static let description = IntentDescription("Logs one cup of water, without asking for the amount.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard UserDefaults.standard.bool(forKey: HydrationStore.enabledKey) else { throw QuickLogShortcutError.waterOff }
        guard let repo = await BackupDataIntent.repository() else { throw QuickLogShortcutError.notRunning }
        let ml = Double(WaterText.units.cupMl)
        guard let receipt = await QuickLogWidgetBridge.store(repo: repo, id: QuickLog.water, token: UUID().uuidString,
                                                             amount: ml, unit: nil, scale: nil)
        else { throw QuickLogShortcutError.notSaved }
        await QuickLogWidgetBridge.refresh(repo: repo)
        let total = await repo.hydrationTotal(day: receipt.day)
        let goal = Double(repo.hydrationGoalML(profileSex: repo.coachProfile().sex))
        let today = WaterText.text(WaterText.units.total(total, of: goal))
        return .result(dialog: "Logged \(WaterText.drink(ml)) of water. Today: \(today).")
    }
}

// MARK: - Fasting

enum FastChange: String, AppEnum {
    case start, end
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Fasting"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .start: "Start fasting", .end: "End fasting"
    ]
}

/// A `LiveActivityIntent`, because only that may show the fast's Live Activity from the background.
struct FastIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Start or End a Fast"
    static let description = IntentDescription("Starts the fasting timer with the length you chose last, or ends it.")
    static let openAppWhenRun = false

    @Parameter(title: "Fasting")
    var change: FastChange

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let repo = await BackupDataIntent.repository() else { throw QuickLogShortcutError.notRunning }
        guard let outcome = await ForgeFastingModel.shared.turn(on: change == .start, repo: repo) else {
            throw QuickLogShortcutError.notSaved
        }
        switch outcome {
        case .started: return .result(dialog: "Your fast has started.")
        case .alreadyRunning: return .result(dialog: "A fast is already running.")
        case .ended(let fast):
            guard let line = FastingTimer.line(fast) else { return .result(dialog: "Your fast has ended.") }
            return .result(dialog: "Your fast has ended after \(line.durationText).")
        case .dropped: return .result(dialog: "The fast ran for less than a minute, so it was not kept.")
        case .nothingRuns: return .result(dialog: "No fast is running.")
        }
    }
}

// MARK: - Quick counter

/// The counter's movements (`RepMove`) with names Siri can hear.
enum CounterMove: String, AppEnum {
    case pushUps, squats, pullUps, dips, sitUps, lunges, calfRaises
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Exercise"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .pushUps: "Push-ups", .squats: "Squats", .pullUps: "Pull-ups", .dips: "Dips",
        .sitUps: "Sit-ups", .lunges: "Lunges", .calfRaises: "Calf raises"
    ]

    /// Spelled out, so a movement the core renames stops the build instead of the shortcut.
    var move: RepMove {
        switch self {
        case .pushUps: return .pushUps
        case .squats: return .squats
        case .pullUps: return .pullUps
        case .dips: return .dips
        case .sitUps: return .sitUps
        case .lunges: return .lunges
        case .calfRaises: return .calfRaises
        }
    }
}

struct CountRepetitionsIntent: AppIntent {
    static let title: LocalizedStringResource = "Count Repetitions"
    static let description = IntentDescription("Adds repetitions to the quick counter.")
    static let openAppWhenRun = false

    @Parameter(title: "Exercise")
    var exercise: CounterMove

    @Parameter(title: "Repetitions", requestValueDialog: "How many?")
    var repetitions: Int

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard RepCounterSettings.amountRange.contains(repetitions) else { throw QuickLogShortcutError.implausible }
        guard let repo = await BackupDataIntent.repository(), let store = await repo.storeHandle() else {
            throw QuickLogShortcutError.notRunning
        }
        let move = exercise.move
        let now = Int(Date().timeIntervalSince1970)
        let logged = try? await RepCounterBook.log(move, reps: repetitions, token: UUID().uuidString, store: store,
                                                   now: now, timeZone: .current)
        guard logged == true else { throw QuickLogShortcutError.notSaved }
        await RepCounterWidgetBridge.refresh(repo: repo)
        let board = await RepCounterBook.board(store, now: now, timeZone: .current)
        let today = board.rows.first { $0.move == move }?.total ?? repetitions
        let name = RepCounterText.name(move).words
        return .result(dialog: "\(name): \(repetitions) added, \(today) today.")
    }
}
#endif
