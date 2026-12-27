import Foundation

/// One wake schedule for the alarms of the page "Alarms", from a time when each alarm held a time of its own.
///
/// Android's phone alarm and its strap alarm each kept a wake time and times per day, and the page asked for both, so a
/// wearer could not tell which one wakes them. The page asks once now, as the iPhone's does (`SmartAlarmView`
/// `unifiedWakeMinutes`), and this decides which stored times that one schedule starts from. One rule stands above the
/// others: an alarm that is on is never moved and never switched off. Two alarms that are both on with different times
/// stay two, until the wearer joins them.
///
/// Pure. Analysis migration required: no.
public enum SharedWakeTimes {

    /// A usual wake time and the weekdays (1 = Sunday … 7 = Saturday) that differ from it, in minutes since midnight.
    public struct Times: Equatable, Sendable, Codable {
        public let minutes: Int
        public let overrides: [Int: Int]

        public init(minutes: Int, overrides: [Int: Int] = [:]) {
            self.minutes = minutes
            self.overrides = overrides.filter { (1...7).contains($0.key) && (0..<1_440).contains($0.value) }
        }

        public func minute(on weekday: Int) -> Int { overrides[weekday] ?? minutes }

        /// The same time on every day, however it was entered.
        public func rings(like other: Times) -> Bool {
            minutes == other.minutes && (1...7).allSatisfy { minute(on: $0) == other.minute(on: $0) }
        }
    }

    /// What is stored: the phone alarm's times (the reminder and the bedtime count back from them), the strap alarm's,
    /// and the older switch that buzzed the strap at the phone alarm's times.
    public struct Stored: Equatable, Sendable {
        public var phone: Times
        public var phoneOn: Bool
        /// Whether the wearer ever set the phone's times; otherwise they are the starting value.
        public var phoneSet: Bool
        public var phoneDays: Set<Int>
        public var strap: Times
        public var strapOn: Bool
        public var strapSet: Bool
        public var strapDays: Set<Int>
        /// The strap alarm takes the phone's own alarm instead of its times.
        public var strapFollowsPhone: Bool
        /// The strap also buzzes at the phone alarm's times, whether or not that alarm is on.
        public var buzzWithPhone: Bool

        public init(phone: Times, phoneOn: Bool, phoneSet: Bool, phoneDays: Set<Int>, strap: Times, strapOn: Bool,
                    strapSet: Bool, strapDays: Set<Int>, strapFollowsPhone: Bool, buzzWithPhone: Bool) {
            self.phone = phone
            self.phoneOn = phoneOn
            self.phoneSet = phoneSet
            self.phoneDays = phoneDays
            self.strap = strap
            self.strapOn = strapOn
            self.strapSet = strapSet
            self.strapDays = strapDays
            self.strapFollowsPhone = strapFollowsPhone
            self.buzzWithPhone = buzzWithPhone
        }
    }

    /// The stored alarms as one schedule. `strapKeepsOwn` when the strap alarm is on with other times than an alarm that
    /// is on too: nothing was changed then, and the page shows both and offers to join them.
    public static func joined(_ stored: Stored) -> (alarms: Stored, strapKeepsOwn: Bool) {
        var out = stored
        let strapRings = stored.strapOn && !stored.strapFollowsPhone
        let phoneRings = stored.phoneOn || stored.buzzWithPhone
        if !stored.phone.rings(like: stored.strap) {
            if strapRings && phoneRings { return (stored, true) }
            // Only the strap wakes them: its time is the one they rely on. With neither on, the time they set counts.
            if strapRings || (!phoneRings && !stored.phoneSet && stored.strapSet) { out.phone = stored.strap }
        }
        out.strap = out.phone
        // The older switch says what the strap alarm says. It becomes the strap alarm, at the same times on the same days.
        if out.buzzWithPhone {
            if !out.strapOn {
                out.strapOn = true
                out.strapFollowsPhone = false
                out.strapDays = out.phoneDays
                out.buzzWithPhone = false
            } else if !out.strapFollowsPhone && everyDay(out.strapDays) == everyDay(out.phoneDays) {
                out.buzzWithPhone = false
            }
        }
        return (out, false)
    }

    /// An empty choice means every day.
    private static func everyDay(_ days: Set<Int>) -> Set<Int> { days.isEmpty ? Set(1...7) : days }
}
