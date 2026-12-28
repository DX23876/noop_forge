import Foundation
import StrandCore

/// The place behind a theme's pages, for Android:
/// - `tarn.still` (`recovery`, absent when not known): the name of the bundled still for this moment, `{name}`.
enum CoreTarn {
    struct Still: Encodable, Equatable { let name: String }

    static func run(_ op: String, _ args: [String: Any], now: Date = Date()) -> String? {
        guard op == "tarn.still" else { return nil }
        let recovery = (args["recovery"] as? NSNumber)?.doubleValue
        return CoreRead.json(Still(name: TarnPlace.still(date: now, recovery: recovery)))
    }
}
