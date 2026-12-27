import Foundation
import StrandCore

/// When the silent "strap not synced" reminder shows on Android (`SyncReminderPolicy`, the iPhone's rule); `fireAt`
/// absent when it is withdrawn. Needs no store. Analysis migration required: no.
enum CoreSyncReminder {
    private struct Wire: Encodable { let fireAt: Int? }

    static func run(_ args: [String: Any]) -> String? {
        func seconds(_ key: String) -> TimeInterval? { (args[key] as? NSNumber)?.doubleValue }
        let fire = SyncReminderPolicy.fireDate(enabled: args["enabled"] as? Bool ?? false,
                                               lastSyncedAt: seconds("lastSyncedAt"),
                                               now: seconds("now").map(Date.init(timeIntervalSince1970:)) ?? Date())
        return CoreRead.json(Wire(fireAt: fire.map { Int($0.timeIntervalSince1970) }))
    }
}
