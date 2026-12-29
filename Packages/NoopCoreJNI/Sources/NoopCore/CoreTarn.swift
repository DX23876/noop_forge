import Foundation
import StrandCore

/// The place behind a theme's pages, for Android:
/// - `tarn.still` (`recovery`, absent when not known): the name of the bundled still for this moment, or for `at` in seconds, `{name}`.
/// - `tarn.trail` (`marks`, `[[x, y]]`): the trail through them as single points, `{points}`.
enum CoreTarn {
    struct Trail: Encodable, Equatable { let points: [[Double]] }
    struct Still: Encodable, Equatable { let name: String }

    static func run(_ op: String, _ args: [String: Any], now: Date = Date()) -> String? {
        if op == "tarn.trail" {
            let marks = (args["marks"] as? [[NSNumber]] ?? []).map { $0.map(\.doubleValue) }
            return CoreRead.json(Trail(points: TarnPlace.trail(marks)))
        }
        guard op == "tarn.still" else { return nil }
        let at = (args["at"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? now
        let recovery = (args["recovery"] as? NSNumber)?.doubleValue
        return CoreRead.json(Still(name: TarnPlace.still(date: at, recovery: recovery)))
    }
}
