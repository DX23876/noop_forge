import Foundation
import StrandCore

/// "Finish setting up" and the notes about what moved, for Android (`setup.*`, `moved.*`): the rules of `FinishSetup`
/// and `MovedNotes` with the words of `FinishSetupList`, which the iPhone reads itself.
enum CoreFinishSetup {
    struct Row: Encodable, Equatable {
        let id: String, title: String, reason: String, target: String, status: String, asks: Bool
    }
    struct Page: Encodable {
        let title: String
        /// "2 of 5 done", or empty once nothing is open.
        let progress: String
        let withoutBackup: String
        let rows: [Row]
    }

    static func run(_ op: String, _ args: [String: Any], _ defaults: UserDefaults = .standard) -> String? {
        let item = (args["id"] as? String).flatMap(FinishSetup.Item.init)
        switch op {
        case "setup.finish":
            // A photo of the page: demo data never went through the setup. Registered, not stored.
            if args["demo"] as? Bool == true { defaults.register(defaults: [FinishSetup.startedKey: true]) }
            return CoreRead.json(page(offered: FinishSetup.offered(coachOn: args["coachOn"] as? Bool ?? false), done: items(args["done"]), defaults))
        case "setup.finishStart":
            FinishSetup.start(defaults)
        case "setup.finishDone":
            item.map { FinishSetup.markDone($0, defaults) }
        case "setup.finishDecline":
            item.map { FinishSetup.decline($0, defaults) }
        case "setup.finishUndo":
            item.map { FinishSetup.undoDecline($0, defaults) }
        case "moved.begin":
            MovedNotes.begin(usedBefore: (args["usedBefore"] as? NSNumber)?.boolValue ?? false, defaults)
        case "moved.take":
            let note = (args["place"] as? String).flatMap(MovedNotes.Place.init).flatMap { MovedNotes.take($0, defaults) }
            return CoreRead.json(["text": note.map(FinishSetupList.text) ?? ""])
        default:
            return nil
        }
        return "{}"
    }

    static func page(offered: Set<FinishSetup.Item>, done: Set<FinishSetup.Item>, _ defaults: UserDefaults) -> Page {
        let rows = FinishSetup.rows(offered: offered, done: done, defaults)
        return Page(title: FinishSetupList.title,
                    progress: FinishSetup.progress(rows).map { FinishSetupList.progress(done: $0.done, of: $0.of) } ?? "",
                    withoutBackup: FinishSetupList.withoutBackup,
                    rows: rows.map {
                        Row(id: $0.item.rawValue, title: FinishSetupList.title($0.item), reason: FinishSetupList.reason($0.item),
                            target: FinishSetupList.target($0.item).rawValue, status: $0.status.rawValue,
                            asks: FinishSetup.asksBeforeDeclining($0.item))
                    })
    }

    private static func items(_ raw: Any?) -> Set<FinishSetup.Item> {
        Set((raw as? [String] ?? []).compactMap(FinishSetup.Item.init))
    }
}
