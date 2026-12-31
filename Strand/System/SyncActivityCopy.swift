import Foundation
import StrandCore

/// The words and phase the strap-sync Live Activity shows, resolved here — platform-neutral, no
/// ActivityKit — so the mapping is covered by `StrandTests` (which runs on the macOS leg only). The iOS
/// controller turns a `Line` into the activity's content state; the widget renders the strings as-is.
///
/// A short sync shows the chunk count, a longer backlog how far it is (`HistoryCatchUp`). "Interrupted" stands when
/// `LiveState.lastSyncError` says the idle watchdog ended the offload, and when a longer backlog is not all here yet:
/// "Synced" at 40 percent would be untrue.
enum SyncActivityCopy {
    enum Phase: String {
        case connecting, syncing, done, interrupted
    }

    struct Line: Equatable {
        let phase: Phase
        let chunks: Int
        let status: String
        let detail: String?
        /// 0 to 99 while a longer backlog loads.
        var percent: Int?
    }

    static func connecting() -> Line {
        Line(phase: .connecting, chunks: 0, status: String(localized: "Connecting…"), detail: nil)
    }

    static func syncing(chunks: Int, catchUp: HistoryCatchUp.Readout?) -> Line {
        if let catchUp {
            let words = SyncProgressWords(catchUp)
            return Line(phase: .syncing, chunks: chunks, status: words.status, detail: words.detail, percent: words.percent)
        }
        return Line(phase: .syncing, chunks: chunks,
                    status: chunks > 0 ? String(localized: "Syncing… \(chunks) parts") : String(localized: "Syncing…"),
                    detail: nil)
    }

    /// `unfinished`: where a longer backlog stands that is not all here (`LiveState.unfinishedCatchUp`).
    static func final(lastSyncError: String?, chunks: Int, unfinished: HistoryCatchUp.Readout? = nil) -> Line {
        if let unfinished {
            let words = SyncProgressWords(unfinished)
            return Line(phase: .interrupted, chunks: chunks, status: String(localized: "Sync interrupted"),
                        detail: words.percent == nil ? words.reached : words.status)
        }
        if lastSyncError != nil {
            return Line(phase: .interrupted, chunks: chunks,
                        status: String(localized: "Sync interrupted"),
                        detail: chunks > 0 ? String(localized: "\(chunks) parts loaded") : nil)
        }
        return Line(phase: .done, chunks: chunks,
                    status: chunks > 0 ? String(localized: "Synced · \(chunks) parts") : String(localized: "Synced"),
                    detail: nil)
    }

    static func notStarted() -> Line {
        Line(phase: .interrupted, chunks: 0, status: String(localized: "Sync didn't start"), detail: nil)
    }
}
