import Foundation
import StrandCore

/// `quickAction.workout` {recent, asked?, running?}: what "Start workout" outside the app does (`QuickWorkoutStart`).
/// Pure, so the tile can name the activity before the store is open.
enum CoreQuickAction {
    private struct Reply: Encodable {
        /// "backToRunning", "choose", "strength" or "start".
        var answer: String
        var sport: String?
    }

    static func workout(_ args: [String: Any]) -> String {
        let running = (args["running"] as? NSNumber)?.boolValue ?? false
        let recent = args["recent"] as? [String] ?? []
        switch QuickWorkoutStart.answer(asked: args["asked"] as? String, recent: recent, running: running) {
        case .backToRunning: return CoreRead.json(Reply(answer: "backToRunning", sport: nil))
        case .choose: return CoreRead.json(Reply(answer: "choose", sport: nil))
        case .strength: return CoreRead.json(Reply(answer: "strength", sport: nil))
        case .start(let sport): return CoreRead.json(Reply(answer: "start", sport: sport))
        }
    }
}
