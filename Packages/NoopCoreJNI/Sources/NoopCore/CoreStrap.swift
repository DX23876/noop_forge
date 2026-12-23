import Foundation
import StrandCore

/// Whether the strap's data arrives, for Android: the expiring handshake switch-off (`HelloRetrySchedule`) and the
/// warning Today shows (`StrapSyncHealth`). The BLE layer supplies what only it knows; the store supplies when the
/// strap last delivered history and anything at all. Times cross the bridge as unix seconds.
enum CoreStrap {
    struct Warning: Encodable, Equatable {
        let kind: String
        let cause: String
        let sinceSec: Int?
        let urgent: Bool
    }

    static func wire(_ warning: StrapSyncWarning?) -> String {
        guard let warning else { return "null" }
        return CoreRead.json(Warning(kind: warning.kind.rawValue, cause: warning.cause.rawValue,
                                     sinceSec: warning.since.map { Int($0.timeIntervalSince1970) },
                                     urgent: warning.urgent))
    }

    /// The strap's link facts as Kotlin's `strapLinkFactsJson()` sends them: one parser for the warning card and
    /// Today's state line, so the two readouts of the strap stand on the same facts.
    static func linkFacts(_ args: [String: Any]) -> StrapLinkFacts {
        StrapLinkFacts(hasStrap: args["hasStrap"] as? Bool ?? false,
                       connected: args["connected"] as? Bool ?? false,
                       connectedSince: date(args["connectedSinceSec"]),
                       handshakeOff: args["handshakeOff"] as? Bool ?? false,
                       pairingRefused: args["pairingRefused"] as? Bool ?? false,
                       historyAccess: (args["historyAccess"] as? String)
                           .flatMap(StrapHistoryAccess.init(rawValue:)) ?? .open,
                       radio: (args["radio"] as? String).flatMap(StrapRadioState.init(rawValue:)) ?? .unknown)
    }

    static func date(_ value: Any?) -> Date? {
        (value as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
    }

    static func run(_ op: String, _ args: [String: Any]) async -> String? {
        let now = date(args["nowSec"]) ?? Date()
        switch op {
        case "strap.helloRetryDue":
            let due = HelloRetrySchedule.isDue(latchedAt: date(args["latchedAtSec"]),
                                               retries: (args["retries"] as? NSNumber)?.intValue ?? 0, now: now)
            return due ? "true" : "false"
        case "strap.syncHealth":
            let facts = linkFacts(args)
            guard let (store, _) = ShadowSession.storeAndPath else { return "null" }
            // The reading Today's state line reads too (`TodayStateLine.strapReading`): Android passes both the same
            // `nowSec`, so the card and "No data from your strap since" stand on one clock.
            return wire(await TodayStateLine.strapReading(store: store, deviceId: ShadowSession.activeDeviceId,
                                                          facts: facts, now: now).warning)
        case "strap.radioText":
            // The iPhone's words for the same state (`StrapRadioText`); null when there is nothing to say.
            guard let radio = (args["radio"] as? String).flatMap(StrapRadioState.init(rawValue:)),
                  let host = (args["host"] as? String).flatMap(StrapRadioText.Host.init(rawValue:)),
                  let words = StrapRadioText.words(radio, host: host) else { return "null" }
            return CoreRead.json(words)
        case "strap.syncProblem":
            // The iPhone's words for a sync that brought nothing (`SyncProblemText`); null for an unknown case.
            guard let problem = SyncProblemText.problem(args, now: Int(now.timeIntervalSince1970)) else { return "null" }
            return CoreRead.json(["text": SyncProblemText.message(problem)])
        case "strap.historyAccess":
            // `StrapHistoryAccess`: one resolver for the pairing step, the Devices card and Today.
            return StrapHistoryAccess.assess(isWhoop5: args["isWhoop5"] as? Bool ?? false,
                                             lockState: args["lockState"] as? String,
                                             historyEmpty: args["historyEmpty"] as? Bool ?? false,
                                             firmware: args["firmware"] as? String).rawValue
        default:
            return nil
        }
    }
}
