import Foundation

// WakeSchedule.swift: when the wearer wants to be woken, and what the phone rings for it.
//
// One schedule and one resolver for everything that wakes: the strap is armed with `WakeSchedule.next`, and the phone's
// own alarm (iOS 26, AlarmKit) is given `WakeSchedule.weekly`. Both read a day's time from `wakeMinute(onWeekday:)`, so
// a day with its own time and a day that is left out count for both and neither can ring at a time the other does not
// know. Every function takes its clock.
//
// Analysis migration required: no.

/// The wearer's wake schedule: one time, the days it counts on and the days with a time of their own.
public struct WakeSchedule: Equatable, Sendable {
    /// The usual wake time, minutes since local midnight.
    public let minutes: Int
    /// Calendar weekdays (1 = Sunday to 7 = Saturday). Empty means every day.
    public let weekdays: Set<Int>
    /// Wake minutes of the days with a time of their own.
    public let overrides: [Int: Int]

    public init(minutes: Int, weekdays: Set<Int>, overrides: [Int: Int] = [:]) {
        self.minutes = minutes
        self.weekdays = weekdays
        self.overrides = overrides
    }

    private static let day = 0..<(24 * 60)

    /// The wake minute on a weekday, nil when nothing wakes on it. A stored time or day out of range is not one; days
    /// that are all out of range leave no day at all rather than turning into "every day".
    public func wakeMinute(onWeekday weekday: Int) -> Int? {
        guard (1...7).contains(weekday), weekdays.isEmpty || weekdays.contains(weekday) else { return nil }
        if let own = overrides[weekday], Self.day.contains(own) { return own }
        return Self.day.contains(minutes) ? minutes : nil
    }

    /// The next wake strictly after `now`, today up to the same weekday next week.
    public func next(from now: Date, calendar: Calendar = .current) -> Date? {
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let minute = wakeMinute(onWeekday: calendar.component(.weekday, from: day)),
                  let fire = calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day),
                  fire > now else { continue }
            return fire
        }
        return nil
    }

    /// The same schedule as weekly alarms, one per time of day, earliest first: what the phone is given, so it keeps
    /// ringing every week without the app being opened in between.
    public var weekly: [WeeklyRing] {
        var days: [Int: Set<Int>] = [:]
        for weekday in 1...7 {
            if let minute = wakeMinute(onWeekday: weekday) { days[minute, default: []].insert(weekday) }
        }
        return days.map { WeeklyRing(minute: $0.key, weekdays: $0.value) }.sorted { $0.minute < $1.minute }
    }
}

/// When a change of the phone's zone or clock makes an alarm that was handed over as one moment wrong. The strap holds a
/// moment, so it has to be given the wake time again; a weekly alarm on the phone follows the clock by itself.
public enum WakeReplan {
    /// The clock is set by itself by fractions of a second many times a day. Only a jump a wearer would see counts.
    public static let jumpSeconds: TimeInterval = 60

    /// Whether the wall clock jumped between two readings, each a wall time beside a counter that nobody can set.
    public static func clockJumped(wall: TimeInterval, counter: TimeInterval,
                                   sinceWall: TimeInterval, sinceCounter: TimeInterval) -> Bool {
        abs((wall - sinceWall) - (counter - sinceCounter)) >= jumpSeconds
    }

    /// The moment that shows the same date and time in `new` as `epoch` showed in `old`: an alarm set on the phone
    /// moves along with its zone.
    public static func sameClockTime(epoch: Int, from old: TimeZone, to new: TimeZone) -> Int {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = old
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second],
                                            from: Date(timeIntervalSince1970: TimeInterval(epoch)))
        calendar.timeZone = new
        return calendar.date(from: parts).map { Int($0.timeIntervalSince1970) } ?? epoch
    }
}

/// One alarm on the phone that rings every week at one time on one or more days.
public struct WeeklyRing: Hashable, Sendable, Codable {
    /// Minutes since local midnight.
    public let minute: Int
    /// Calendar weekdays (1 = Sunday to 7 = Saturday).
    public let weekdays: Set<Int>

    public init(minute: Int, weekdays: Set<Int>) {
        self.minute = minute
        self.weekdays = weekdays
    }
}

/// The phone's own alarm beside the strap's: which alarms it should hold, and what to cancel and set to get there.
public enum PhoneRing {

    /// The alarms the phone should hold.
    ///
    /// None unless the wearer switched the phone on and the alarm itself is on. None either while the strap follows the
    /// phone's own alarm (`PhoneAlarmFollow`): that alarm rings by itself, and a second one would ring over it.
    public static func wanted(switchedOn: Bool, alarmOn: Bool, followsPhone: Bool, schedule: WakeSchedule) -> [WeeklyRing] {
        switchedOn && alarmOn && !followsPhone ? schedule.weekly : []
    }

    /// An alarm the system holds for the app. `ring` is nil when it is none of the weekly kind.
    public struct Held: Equatable, Sendable {
        public let id: UUID
        public let ring: WeeklyRing?

        public init(id: UUID, ring: WeeklyRing?) {
            self.id = id
            self.ring = ring
        }
    }

    public struct Changes: Equatable, Sendable {
        public let cancel: [UUID]
        public let schedule: [WeeklyRing]

        public var isEmpty: Bool { cancel.isEmpty && schedule.isEmpty }
    }

    /// What turns the alarms the phone holds into the ones it should hold.
    ///
    /// An alarm that is already right is left alone. The strap is armed again after every buzz, and cancelling here
    /// would silence the phone in the middle of ringing. A time that changed, a second copy and an alarm of another
    /// kind go.
    public static func changes(wanted: [WeeklyRing], held: [Held]) -> Changes {
        var missing = wanted
        var cancel: [UUID] = []
        for alarm in held {
            if let ring = alarm.ring, let index = missing.firstIndex(of: ring) {
                missing.remove(at: index)
            } else {
                cancel.append(alarm.id)
            }
        }
        return Changes(cancel: cancel, schedule: missing)
    }

    /// After everything was cancelled: whether an alarm may still ring. `held` is what the system lists now, nil when
    /// it could not be read; then only an alarm that was set before can still be there.
    public static func mayStillRing(held: [Held]?, wasSet: Bool) -> Bool {
        held.map { !$0.isEmpty } ?? wasSet
    }
}
