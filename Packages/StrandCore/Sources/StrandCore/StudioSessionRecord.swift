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
        // Ready programmes too, core among them: no sets for a muscle and no strain of their own.
        case .mobility: return "Stretching"
        case .swimming: return "Pool swim"
        case .rowing: return "Rowing"
        case .hiit: return "HIIT"
        case .other: return title
        }
    }

    /// Mobility, stretching or a core round of a few minutes. It stays a workout of the day, but the day's training is still to
    /// do after it and nobody is asked how hard it was: an answer would turn its minutes into cardio.
    public static func isShortStretch(_ row: WorkoutRow) -> Bool {
        row.sport == workoutSport(.mobility, title: "") && row.endTs - row.startTs < 1_200
    }

    /// Whether the day's training is done with this workout: a walk and a few minutes of stretching leave it open.
    public static func isTraining(_ row: WorkoutRow) -> Bool {
        !isShortStretch(row) && AthleteModelPass.family(sport: row.sport, kind: .other) != .walking
    }

    /// The least activity a session is kept for.
    public static let leastSeconds = 60

    /// The manual workout row for a session that ran from `startTs` to `endTs` on the wall clock with
    /// `activeSeconds` outside pauses; nil under a minute of activity, which is a tap through the screen rather than a
    /// session. The window is the wall clock's, never `endTs - activeSeconds`: pauses and the time spent on the
    /// completion screen would otherwise shift it later, so strain, the session rating and the overlap dedup with a
    /// strap-detected or watch workout would read the wrong minutes. No note: the session title is the engine's English
    /// name, not something the wearer wrote.
    public static func workout(_ session: StudioSession, activeSeconds: Int, startTs: Int, endTs: Int) -> WorkoutRow? {
        guard activeSeconds >= leastSeconds, endTs > startTs else { return nil }
        return WorkoutRow(startTs: startTs, endTs: endTs,
                          sport: workoutSport(session.family, title: session.title), source: "manual",
                          durationS: Double(activeSeconds), energyKcal: nil, avgHr: nil, maxHr: nil, strain: nil,
                          distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
    }
}
