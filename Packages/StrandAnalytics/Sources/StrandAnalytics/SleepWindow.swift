import Foundation

// SleepWindow.swift — the wearer's usual bedtime and wake time, one source for every reader (training plan phase 3,
// §9.3 Paket 7, Q64, Q65 and Q76): the evening food reminder, the quiet hours and the notification policy.
//
// Measured first: the median bedtime and wake time of the main nights of the last two weeks (`UsualSleepWindow`, the
// window the energy model already prices awake still time against). Without three such nights, the wake time the
// alarm settings know minus the sleep need; without that, 23:00 to 07:00. Read when asked, never stored: a stored
// window would be a second fact that can disagree with the nights.

public struct SleepWindow: Equatable, Sendable, Codable {

    public enum Source: String, Equatable, Sendable, Codable {
        /// From the wearer's own main nights.
        case measured
        /// From the alarm's wake time and the sleep need.
        case alarm
        /// Neither: 23:00 to 07:00.
        case standard
    }

    /// Minutes after local midnight.
    public let bedtimeMinute: Int
    public let wakeMinute: Int
    public let source: Source

    public init(bedtimeMinute: Int, wakeMinute: Int, source: Source) {
        self.bedtimeMinute = Self.wrap(bedtimeMinute)
        self.wakeMinute = Self.wrap(wakeMinute)
        self.source = source
    }

    public static let standard = SleepWindow(bedtimeMinute: 23 * 60, wakeMinute: 7 * 60, source: .standard)

    /// The quiet stretch before bedtime in which no training prompt and no food reminder goes out (Q64).
    public static let windDownMinutes = 120

    /// The window on the instant `now`: the main nights that ended by then (start and end, Unix seconds), else the
    /// alarm's wake time minus the sleep need, else the standard window.
    public static func resolve(nights: [(start: Int, end: Int)], now: Int,
                               alarmWakeMinute: Int? = nil, sleepNeedMinutes: Int? = nil,
                               calendar: Calendar = .current) -> SleepWindow {
        if let usual = UsualSleepWindow.measured(nights: nights, endingBy: now, calendar: calendar) {
            return SleepWindow(bedtimeMinute: usual.startMinute, wakeMinute: usual.endMinute, source: .measured)
        }
        if let wake = alarmWakeMinute {
            let need = max(4 * 60, min(sleepNeedMinutes ?? 8 * 60, 12 * 60))
            return SleepWindow(bedtimeMinute: wake - need, wakeMinute: wake, source: .alarm)
        }
        return standard
    }

    /// Whether `minute` (after local midnight) lies inside the sleep window.
    public func contains(minute: Int) -> Bool {
        Self.window(contains: Self.wrap(minute), start: bedtimeMinute, end: wakeMinute)
    }

    /// Whether `minute` lies in the `windDownMinutes` before bedtime.
    public func isWindingDown(minute: Int, windDown: Int = SleepWindow.windDownMinutes) -> Bool {
        Self.window(contains: Self.wrap(minute), start: bedtimeMinute - windDown, end: bedtimeMinute)
    }

    /// Whether `minute` lies in the wind-down or the sleep window: the hours a prompt must not reach.
    public func isRestTime(minute: Int) -> Bool {
        isWindingDown(minute: minute) || contains(minute: minute)
    }

    /// The minute of the day a held message goes: half an hour after waking.
    public var morningMinute: Int { min(wakeMinute + 30, 23 * 60) }

    /// Clock-face containment: `start == end` is empty, `start > end` spans midnight.
    public static func window(contains minute: Int, start: Int, end: Int) -> Bool {
        let s = wrap(start), e = wrap(end), m = wrap(minute)
        if s == e { return false }
        return s < e ? (m >= s && m < e) : (m >= s || m < e)
    }

    static func wrap(_ minute: Int) -> Int { ((minute % 1_440) + 1_440) % 1_440 }
}

// MARK: - Quiet hours

/// The quiet hours every notifier reads (Q65, Q76): the wearer's own switch, at the sleep window's times unless they
/// set their own. One resolver so the alerts, the strap's buzzes and the training prompts cannot keep different
/// nights.
public enum QuietHours {

    /// Where the times come from. Stored as a string under `timesKey`.
    public enum Times: String, Equatable, Sendable, Codable {
        /// The sleep window's bedtime to wake time.
        case sleep
        /// The start and end the wearer set.
        case custom
    }

    /// The existing switch and times (`NotificationSettingsStore`, Android `NotifPrefs`).
    public static let enabledKey = "notif.quietHoursEnabled"
    public static let startKey = "notif.quietStartMinutes"
    public static let endKey = "notif.quietEndMinutes"
    /// New in phase 3: "sleep" or "custom".
    public static let timesKey = "notif.quietTimes"

    public static let defaultStartMinute = 22 * 60
    public static let defaultEndMinute = 7 * 60

    public struct Settings: Equatable, Sendable {
        public var enabled: Bool
        public var times: Times
        public var startMinute: Int
        public var endMinute: Int

        public init(enabled: Bool, times: Times, startMinute: Int = QuietHours.defaultStartMinute,
                    endMinute: Int = QuietHours.defaultEndMinute) {
            self.enabled = enabled
            self.times = times
            self.startMinute = startMinute
            self.endMinute = endMinute
        }
    }

    /// Where the times come from when `timesKey` holds `stored`: the stored choice, else the wearer's own times when
    /// they set a start or end before this choice existed (never overwrite a choice made), else the sleep window.
    public static func times(stored: String?, customTimesSet: Bool) -> Times {
        if let stored, let times = Times(rawValue: stored) { return times }
        return customTimesSet ? .custom : .sleep
    }

    /// The window in force, nil while quiet hours are off.
    public static func window(_ settings: Settings, sleep: SleepWindow) -> (start: Int, end: Int)? {
        guard settings.enabled else { return nil }
        switch settings.times {
        case .sleep: return (sleep.bedtimeMinute, sleep.wakeMinute)
        case .custom: return (SleepWindow.wrap(settings.startMinute), SleepWindow.wrap(settings.endMinute))
        }
    }

    /// Whether `minute` falls in the quiet hours.
    public static func isQuiet(minute: Int, settings: Settings, sleep: SleepWindow) -> Bool {
        guard let window = window(settings, sleep: sleep) else { return false }
        return SleepWindow.window(contains: minute, start: window.start, end: window.end)
    }
}
