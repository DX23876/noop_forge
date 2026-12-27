import Foundation
import StrandCore

/// `strapWorkout.*`: the shared rule for starting and finishing a workout with a double tap (`StrapWorkoutTap`), for
/// Android's tap handler. Pure, so it answers before the store is open; a tap can be what woke the process.
enum CoreStrapWorkout {
    private struct Reply: Encodable {
        let answer: StrapWorkoutTap.Answer
        let buzzes: Int
    }

    static func run(_ op: String, _ args: [String: Any]) -> String {
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        func flag(_ key: String) -> Bool { (args[key] as? NSNumber)?.boolValue ?? false }
        let stop: StrapWorkoutTap.PendingStop? = number("stopTappedAt").flatMap { tapped in
            guard let start = number("stopWorkoutStart"), let paused = number("stopPausedAt") else { return nil }
            return .init(workoutStart: start, tappedAt: tapped, pausedAt: paused, wasPaused: flag("stopWasPaused"))
        }
        switch op {
        case "strapWorkout.answer":
            guard let now = number("now") else { return #"{"error":"args"}"# }
            let answer = StrapWorkoutTap.answer(.init(running: flag("running"), startedByTapAt: number("startedByTapAt"),
                                                      pendingStop: stop, busy: flag("busy")), now: now)
            return CoreRead.json(Reply(answer: answer, buzzes: answer.buzzes))
        case "strapWorkout.settle":
            guard let now = number("now"), let stop else { return #"{"error":"args"}"# }
            let settled = StrapWorkoutTap.settle(stop, workoutStart: number("workoutStart"), pausedAt: number("pausedAt"),
                                                 activeSeconds: number("activeSeconds") ?? 0, now: now)
            return CoreRead.json(["settlement": settled.rawValue])
        case "strapWorkout.sport":
            return CoreRead.json(["sport": StrapWorkoutTap.sport(chosen: args["chosen"] as? String,
                                                                 recent: args["recent"] as? [String] ?? [])])
        case "strapWorkout.limits":
            return CoreRead.json(["undoSeconds": StrapWorkoutTap.undoSeconds, "readySeconds": StrapWorkoutTap.readySeconds])
        default:
            return #"{"error":"unknownOp"}"#
        }
    }
}
