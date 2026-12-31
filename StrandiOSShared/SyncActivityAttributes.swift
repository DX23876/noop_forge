#if os(iOS)
import Foundation
import ActivityKit

/// Live Activity attributes for a strap history sync — the Lock Screen banner and the Dynamic Island
/// while NOOP pulls stored history off the strap.
///
/// A SEPARATE activity type from `NOOPActivityAttributes` (live HR), for the same reason the removed Lift
/// Log banner had its own: a different question with a different lifetime. It lives from the
/// moment a sync is asked for until a few seconds after it ends. While it is showing, the app suppresses
/// the live-HR activity rather than stacking two banners.
///
/// A short sync carries a chunk COUNT. A longer backlog carries the percent the app's own pages show
/// (`HistoryCatchUp`), never one of its own. Elapsed time is carried as a date and rendered with `Text(timerInterval:)`,
/// which ticks on its own; every word is localized APP-SIDE because the widget extension ships no catalog.
public struct SyncActivityAttributes: ActivityAttributes {
    public enum Phase: String, Codable, Hashable {
        /// Asked for by the Sync Strap shortcut while the strap link was still coming up.
        case connecting
        case syncing
        /// The strap reported HISTORY_COMPLETE.
        case done
        /// The offload ended on the idle watchdog, or never started.
        case interrupted
    }

    public struct ContentState: Codable, Hashable {
        public var phase: Phase
        /// Chunks acked so far this session. A count, never a fraction.
        public var chunks: Int
        /// When the activity's current run began; the widget counts up from here while active.
        public var startedAt: Date
        /// "Syncing…" / "Synced · 12 chunks" / "Sync interrupted" — resolved and localized app-side.
        public var status: String
        /// "Loaded up to 3:10 AM · About 25 minutes to go", as far as it is known. Nil otherwise.
        public var detail: String?
        /// 0 to 99 while a longer backlog loads. Nil otherwise, and in an activity an older version started.
        public var percent: Int?

        public init(phase: Phase, chunks: Int, startedAt: Date, status: String, detail: String?, percent: Int? = nil) {
            self.phase = phase
            self.chunks = chunks
            self.startedAt = startedAt
            self.status = status
            self.detail = detail
            self.percent = percent
        }
    }

    /// "Strap sync", localized app-side.
    public var title: String

    public init(title: String) {
        self.title = title
    }
}
#endif
