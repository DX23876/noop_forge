import Foundation
import StrandCore

/// The Training tab's arrangement for Android (`training.layout.*`, #96), through `TrainingTabLayout`, the rule the
/// iPhone reads, so both phones order, fill in and hide sections the same way. No store: Android keeps the two
/// lists in its preferences and sends them as `order` and `hidden` (string arrays).
///
/// - `training.layout.resolve`: the stored lists read back.
/// - `training.layout.move`: one section moved from row `from` to land at row `to` (the row it ends up on).
/// - `training.layout.hide`: `section` hidden or shown (`hidden_`, a boolean).
///
/// Each answers `{order, hidden, visible, isDefault}`.
enum CoreTrainingLayout {
    static func run(_ op: String, _ args: [String: Any]) -> String? {
        var layout = TrainingTabLayout.resolve(order: args["order"] as? [String], hidden: args["hidden"] as? [String])
        switch op {
        case "training.layout.resolve":
            break
        case "training.layout.move":
            let from = (args["from"] as? NSNumber)?.intValue ?? 0, to = (args["to"] as? NSNumber)?.intValue ?? 0
            // A list drag's destination counts the row before the move; Android reports where the row ends up.
            layout.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        case "training.layout.hide":
            guard let section = (args["section"] as? String).flatMap(TrainingTabLayout.Section.init(rawValue:)) else {
                return #"{"error":"section"}"#
            }
            layout.setHidden(section, (args["hidden_"] as? Bool) ?? true)
        default:
            return nil
        }
        return CoreRead.json(Wire(order: layout.storedOrder, hidden: layout.storedHidden,
                                  visible: layout.visible.map(\.rawValue), isDefault: layout.isDefault))
    }

    private struct Wire: Encodable {
        let order: [String]
        let hidden: [String]
        let visible: [String]
        let isDefault: Bool
    }
}
