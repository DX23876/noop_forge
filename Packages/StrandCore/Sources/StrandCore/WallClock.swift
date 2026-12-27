import Foundation
import WhoopStore

/// The moment a day and a time on the clock stand for in a zone. Computed from the zone's offsets alone, so the
/// iPhone and Android reach the same second also where the clock changes, which Foundation's calendar does not promise
/// across platforms.
public enum WallClock {
    /// Unix seconds of `minute` minutes after midnight on `day` in `timeZone`; nil when `day` is not a day.
    ///
    /// When the clock goes back and a time comes twice, the first one is meant. When it goes forward and a time does
    /// not exist, it is the moment as many minutes after the change as the time lay in the gap: 02:30 becomes 03:30.
    public static func moment(day: String, minute: Int, timeZone: TimeZone) -> Int? {
        guard let midnight = utcMidnight(day) else { return nil }
        let wall = midnight + minute * 60
        func offset(_ ts: Int) -> Int { timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts))) }
        let before = offset(wall - 86_400), after = offset(wall + 86_400)
        let first = wall - before
        if offset(first) == before { return first }
        let second = wall - after
        return offset(second) == after ? second : first
    }

    /// The day and the minutes after midnight a clock in `timeZone` shows at `ts`.
    public static func reading(_ ts: Int, timeZone: TimeZone) -> (day: String, minute: Int) {
        let local = ts + timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(ts)))
        let days = Int((Double(local) / 86_400).rounded(.down))
        return (key(days), (local - days * 86_400) / 60)
    }

    /// `day` moved by whole days; the same key when it is not a day.
    public static func shift(_ day: String, by days: Int) -> String {
        number(day).map { key($0 + days) } ?? day
    }

    /// 1 Sunday to 7 Saturday.
    public static func weekday(_ day: String) -> Int? {
        number(day).map { (($0 + 4) % 7 + 7) % 7 + 1 }
    }

    /// Whole days since 1970-01-01.
    static func number(_ day: String) -> Int? { utcMidnight(day).map { Int((Double($0) / 86_400).rounded(.down)) } }

    private static func utcMidnight(_ day: String) -> Int? {
        let p = DayKeyNumbers.of(day)
        guard p.count == 3 else { return nil }
        // Days from civil (Howard Hinnant's public-domain formula): exact for every Gregorian day.
        let y = p[1] <= 2 ? p[0] - 1 : p[0]
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (p[1] + (p[1] > 2 ? -3 : 9)) + 2) / 5 + p[2] - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return (era * 146_097 + doe - 719_468) * 86_400
    }

    private static func key(_ number: Int) -> String {
        let z = number + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let doe = z - era * 146_097
        let yoe = (doe - doe / 1460 + doe / 36_524 - doe / 146_096) / 365
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        let d = doy - (153 * mp + 2) / 5 + 1
        let m = mp < 10 ? mp + 3 : mp - 9
        return String(format: "%04d-%02d-%02d", yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
    }
}
