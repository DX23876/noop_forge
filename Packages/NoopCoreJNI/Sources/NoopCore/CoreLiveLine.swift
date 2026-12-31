import Foundation
import StrandCore

/// One extra line during a workout on Android (`liveLine.pick`), over the shared `LiveLine`.
enum CoreLiveLine {
    struct LineWire: Encodable { var shown: LiveLine.Shown? }

    /// `offRouteFor`, `cueIn`, `cueSince`, `lapSince`, `reserve`, `beat`, all optional; `before` the last answer's `shown`; `at` a clock in
    /// seconds that only runs forward.
    static func pick(_ args: [String: Any]) -> String {
        func n(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        guard let at = n("at") else { return #"{"error":"args"}"# }
        let input = LiveLine.Input(offRouteFor: n("offRouteFor"), turn: args["turn"] as? Bool ?? false, cueIn: n("cueIn"), cueSince: n("cueSince"), lapSince: n("lapSince"), reserve: n("reserve"), beat: args["beat"] as? Bool ?? false)
        return CoreRead.json(LineWire(shown: LiveLine.pick(input, before: CoreMeasures.decode(args["before"]), now: at)))
    }
}
