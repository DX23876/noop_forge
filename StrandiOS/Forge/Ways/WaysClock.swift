#if os(iOS)
import Foundation
import StrandCore

/// The clock the core is asked with.
enum WaysClock {
    static var now: Int { Int(Date().timeIntervalSince1970) }
    /// "2026-05-14", as the core writes days.
    static var today: String { WallClock.reading(now, timeZone: .current).day }
}
#endif
