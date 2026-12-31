import Foundation
import StrandCore
import WhoopStore

/// The plus sheet as both phones draw it: the core's order (`PlusMenu`), the names of its entries, the line that says
/// why something is due, and the last weight for the number field. The iPhone reads it here, Android through
/// `journal.plusSheet`. A phone adds only the symbol, its colour and how an entry opens.
///
/// Analysis migration required: no. Presentation only.
@MainActor
enum PlusSheet {
    struct DueLine: Encodable, Equatable, Identifiable {
        let block: PlusMenu.Block
        let line: String
        var id: String { block.rawValue }
    }
    struct EntryName: Encodable, Equatable, Identifiable { let id: PlusMenu.Entry; let title: String }

    struct Content: Encodable, Equatable {
        var due: [DueLine]
        var blocks: [PlusMenu.Block]
        var frequent: [EntryName]
        var more: [EntryName]
        /// The latest weigh-in in kilograms, what the field offers as its start; nil without one.
        var lastKg: Double?
    }

    /// What stands before the store has answered: the plain order, nothing due.
    static var plain: Content { content(PlusMenu.menu(.init()), fasting: false, lastKg: nil) }

    static func read(store: WhoopStore, reader: StoreReader, board: QuickLog.Board, workoutRunning: Bool,
                     reminder: PlusMenu.Reminder?, now: Date = Date()) async -> Content {
        let weighIns = await WeightTrackerPreparation.entries(store: store, reader: reader, days: PlusMenu.weighInDays, now: now)
        var facts = await PlusMenu.facts(store: store, board: board, weighInDaysKeys: weighIns.map(\.day), now: now)
        facts.workoutRunning = workoutRunning
        facts.weighInReminder = reminder
        let fasting = ((try? await store.runningFast()) ?? nil) != nil
        var last = weighIns.first?.value
        // Someone who has not stepped on the scale for months still gets their last weight to start from.
        if last == nil { last = await WeightTrackerPreparation.entries(store: store, reader: reader, now: now).first?.value }
        return content(PlusMenu.menu(facts), fasting: fasting, lastKg: last)
    }

    static func content(_ menu: PlusMenu.Menu, fasting: Bool, lastKg: Double?) -> Content {
        func names(_ entries: [PlusMenu.Entry]) -> [EntryName] { entries.map { EntryName(id: $0, title: title($0, fasting: fasting)) } }
        return Content(due: menu.due.map { DueLine(block: $0.block, line: line($0)) }, blocks: menu.blocks,
                       frequent: names(PlusMenu.frequent), more: names(PlusMenu.more), lastKg: lastKg)
    }

    static func title(_ entry: PlusMenu.Entry, fasting: Bool) -> String {
        switch entry {
        case .startWorkout: return String(localized: "Start workout")
        case .food: return String(localized: "Food")
        case .drink: return String(localized: "Drink")
        case .journal: return String(localized: "Journal")
        case .addWorkout: return String(localized: "Add workout")
        case .counter: return AppPages.title(.repCounter)
        case .sleep: return AppPages.title(.addSleep)
        case .fasting: return fasting ? String(localized: "End fast") : String(localized: "Start fast")
        case .status: return String(localized: "Sick, injured or a break")
        case .healthRecords: return AppPages.title(.healthRecords)
        case .breathe: return AppPages.title(.breathe)
        case .liveHeartRate: return String(localized: "Live heart rate")
        }
    }

    static func line(_ due: PlusMenu.Due) -> String {
        switch due.block {
        case .workout: return String(localized: "Your workout is running")
        case .quickLog: return String(localized: "Still open today: \(due.names.joined(separator: ", "))")
        case .fast: return String(localized: "You reached your fasting goal")
        case .weight:
            switch due.daysSince {
            case nil: return String(localized: "Your weigh-in for today")
            case 1: return String(localized: "Last weigh-in yesterday")
            case let days?: return String(localized: "Last weigh-in \(days) days ago")
            }
        case .journal: return String(localized: "Nothing in your journal today")
        case .frequent, .water, .counter: return ""
        }
    }
}
