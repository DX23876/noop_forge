import Foundation
import StrandCore
import StrandTraining

// A pause of the training and the wearer's own status are one statement ("I am ill"), so one rule keeps them equal on both
// phones: the iPhone calls it after a change to a pause, Android's core does so in `CorePlanPause`.
//
// Analysis migration required: no.

extension ActivityStatus {
    /// The status that goes with a pause, nil when the one set stays. `changed`: the wearer has just set, ended or taken back
    /// a pause. Without it the pause was only read, and a status somebody set by hand is never replaced.
    static func following(_ pause: PlanPauseBook.State?, changed: Bool, from current: ActivityStatus, now: Date = Date(),
                          calendar: Calendar = .current) -> ActivityStatus? {
        if let pause, pause.phase == .paused, let state = State(rawValue: pause.status) {
            guard changed || current.state == .active else { return nil }
            let until = pause.pause.back.flatMap { startOfDay($0, calendar: calendar) }
            if let until, until <= now { return nil }
            guard current.state != state || current.validUntil != until else { return nil }
            return ActivityStatus(state: state, validUntil: until, setAt: now)
        }
        // A pause that begins later says nothing about today.
        guard changed, pause?.phase != .planned, current.state != .active else { return nil }
        return .active
    }

    private static func startOfDay(_ day: String, calendar: Calendar) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Why the training would pause with this status, nil for "Active".
    var pauseReason: PlanPause.Reason? {
        switch state {
        case .active: return nil
        case .sick: return .ill
        case .injured: return .injured
        case .onBreak: return .travelling
        }
    }
}
