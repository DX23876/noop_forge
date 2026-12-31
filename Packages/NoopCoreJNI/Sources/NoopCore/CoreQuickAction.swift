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

    /// `quickAction.fresh` {at, now}, unix seconds: whether a page asked for at `at` may still open.
    static func fresh(_ args: [String: Any]) -> String {
        guard let at = (args["at"] as? NSNumber)?.doubleValue, let now = (args["now"] as? NSNumber)?.doubleValue else {
            return #"{"error":"args"}"#
        }
        let request = QuickActionRequest(page: .startWorkout, at: Date(timeIntervalSince1970: at))
        return CoreRead.json(["fresh": request.isFresh(now: Date(timeIntervalSince1970: now))])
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
