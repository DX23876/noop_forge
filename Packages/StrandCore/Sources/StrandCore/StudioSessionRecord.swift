import Foundation
import StrandTraining
import WhoopStore

/// The workout a finished guided Studio session leaves behind (S25). Before, the guided screen's "Save session" ran
/// a closure no caller passed, so a guided run or ride was recorded nowhere. The row takes the same path a manual
/// workout takes (overlap dedup, strain from the strap's measured heart rate), so it never invents a strain.
///
/// Analysis migration required: no.
public enum StudioSessionRecord {
    /// The workout catalogue's sport for a session family; `other` keeps the session's own title.
    public static func workoutSport(_ family: PlannedDay.Family, title: String) -> String {
        switch family {
        case .running: return "Running"
        case .cycling: return "Cycling"
        case .walking: return "Walking"
        case .hiking: return "Hiking"
        case .strength: return "Strength"
        case .mobility: return "Stretching"
        case .swimming: return "Pool swim"
        case .rowing: return "Rowing"
        case .hiit: return "HIIT"
        case .other: return title
        }
    }

    /// The manual workout row for a session that ran `seconds` and ended at `endTs`; nil under a minute, which is a
    /// tap through the screen rather than a session.
    public static func workout(_ session: StudioSession, seconds: Int, endTs: Int) -> WorkoutRow? {
        guard seconds >= 60 else { return nil }
        return WorkoutRow(startTs: endTs - seconds, endTs: endTs,
                          sport: workoutSport(session.family, title: session.title), source: "manual",
                          durationS: Double(seconds), energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                          distanceM: nil, zonesJSON: nil, notes: session.title, steps: nil)
    }
}
