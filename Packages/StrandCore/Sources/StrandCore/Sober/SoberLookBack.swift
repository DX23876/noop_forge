import Foundation
import StrandAnalytics
import WhoopStore

/// The look back of the sober counter: what repeats in the wearer's own entries, and their nights before and after the
/// start. It says what followed and never why: other things change in the same weeks too.
public enum SoberLookBack {

    // MARK: - What repeats

    /// Entries needed before anything is said to repeat.
    public static let minimumEntries = 5
    /// How often one trigger, one help or one window of the day has to come up.
    public static let minimumRepeats = 3
    /// The width of the window of the day, in hours.
    public static let windowHours = 3
    /// The part of all entries the window has to hold; evenly spread entries put an eighth into any three hours.
    public static let windowShare = 0.4

    public struct Repeat: Equatable, Codable, Sendable {
        /// A known id or the wearer's own words.
        public let name: String
        public let count: Int
    }

    public struct Patterns: Equatable, Codable, Sendable {
        /// Urges and relapses looked at.
        public let entries: Int
        /// Entries still missing before this can say something; 0 once it can.
        public let missing: Int
        /// The hours of the day that repeat: from this hour (0 to 23) for `windowHours` hours. Nil when none stands out.
        public let fromHour: Int?
        public let toHour: Int?
        public let inWindow: Int?
        public let triggers: [Repeat]
        public let helped: [Repeat]
    }

    public static func patterns(_ entries: [SoberEntry]) -> Patterns {
        let relevant = entries.filter { $0.kind != SoberEntryKind.use.rawValue }
        let missing = max(0, minimumEntries - relevant.count)
        guard missing == 0 else {
            return Patterns(entries: relevant.count, missing: missing, fromHour: nil, toHour: nil, inWindow: nil,
                            triggers: [], helped: [])
        }
        var byHour = [Int](repeating: 0, count: 24)
        for e in relevant {
            let local = (e.ts + e.tzOffsetSeconds) % 86_400
            byHour[(local < 0 ? local + 86_400 : local) / 3600] += 1
        }
        func inWindow(_ from: Int) -> Int { (0..<windowHours).reduce(0) { $0 + byHour[(from + $1) % 24] } }
        // The fullest window; of equal ones the one that starts on a busy hour, then the earliest.
        let best = (0..<24).max { a, b in
            let (x, y) = (inWindow(a), inWindow(b))
            if x != y { return x < y }
            return byHour[a] != byHour[b] ? byHour[a] < byHour[b] : a > b
        } ?? 0
        let count = inWindow(best)
        let stands = count >= minimumRepeats && Double(count) >= windowShare * Double(relevant.count)
        return Patterns(entries: relevant.count, missing: 0, fromHour: stands ? best : nil,
                        toHour: stands ? (best + windowHours) % 24 : nil, inWindow: stands ? count : nil,
                        triggers: repeats(relevant.compactMap(\.trigger)), helped: repeats(relevant.compactMap(\.helped)))
    }

    static func repeats(_ names: [String]) -> [Repeat] {
        Dictionary(grouping: names, by: { $0.lowercased() })
            .filter { $0.value.count >= minimumRepeats }
            .map { Repeat(name: $0.value[0], count: $0.value.count) }
            .sorted { ($1.count, $0.name) < ($0.count, $1.name) }
    }

    // MARK: - Nights before and after

    /// Nights looked at on each side of the start, and how many of them need a value.
    public static let windowNights = 28
    public static let minimumNights = 14

    /// One night, under the day the wearer woke up on.
    public struct Night: Equatable, Sendable {
        public let day: String
        public let sleepMinutes: Double?
        public let restingHr: Double?
        public let hrv: Double?
        public init(day: String, sleepMinutes: Double?, restingHr: Double?, hrv: Double?) {
            self.day = day
            self.sleepMinutes = sleepMinutes
            self.restingHr = restingHr
            self.hrv = hrv
        }
        public init(_ m: DailyMetric) {
            self.init(day: m.day, sleepMinutes: m.totalSleepMin, restingHr: m.restingHr.map(Double.init), hrv: m.avgHrv)
        }
    }

    public enum Measure: String, CaseIterable, Codable, Sendable { case sleep, restingHr, hrv }

    public enum Change: String, Codable, Sendable {
        /// Clear by the app's one significance rule (`SignificanceRule`).
        case higher, lower
        /// Compared, and no clear change followed.
        case same
        /// Too few nights with a value on one side.
        case tooFew
    }

    public struct Comparison: Equatable, Codable, Sendable {
        public let measure: Measure
        public let change: Change
        /// Averages; nil while there are too few nights. Sleep in minutes, heart rate per minute, HRV in ms.
        public let before: Double?
        public let after: Double?
        public let nightsBefore: Int
        public let nightsAfter: Int
    }

    /// The first day that counts as after the start: the logical day of the start (rolls over at 04:00) belongs to
    /// before, since its night ended before the habit did.
    public static func startDay(_ record: SoberRecord, timeZone: TimeZone) -> String? {
        guard let start = record.stretches.first?.startTs else { return nil }
        let cal = SoberCounter.calendar(timeZone)
        return SoberCounter.dayKey(LogicalDay.date(SoberCounter.date(start), calendar: cal), timeZone: timeZone)
    }

    /// The days whose nights `nights` needs, for the caller's read. Nil without a start.
    public static func range(_ record: SoberRecord, now: Int, timeZone: TimeZone) -> (from: String, to: String)? {
        guard let start = startDay(record, timeZone: timeZone) else { return nil }
        return (shift(start, by: -(windowNights - 1)), SoberCounter.dayKey(SoberCounter.date(now), timeZone: timeZone))
    }

    /// Compares the 28 nights up to the start with the first 28 nights without it. A night after a relapse and nights
    /// in a pause are left out. "Less instead of none" is compared the same way, from its start on.
    public static func nights(_ record: SoberRecord, nights: [Night], timeZone: TimeZone) -> [Comparison] {
        guard let start = startDay(record, timeZone: timeZone) else { return [] }
        let cal = SoberCounter.calendar(timeZone)
        func logicalDay(_ ts: Int) -> String {
            SoberCounter.dayKey(LogicalDay.date(SoberCounter.date(ts), calendar: cal), timeZone: timeZone)
        }
        // The night of a wake-up day belongs to a stretch that began on an earlier logical day and did not end before
        // that night was over. A relapse on logical day D touches the night that ends on D + 1, so the stretch that
        // starts with it counts from the night after.
        let spans = record.stretches.enumerated().map { i, s in
            let afterRelapse = i > 0 && record.stretches[i - 1].endedBy == SoberStretchEnd.relapse.rawValue
                && record.stretches[i - 1].endTs == s.startTs
            let from = logicalDay(s.startTs)
            return (from: afterRelapse ? shift(from, by: 1) : from, to: s.endTs.map(logicalDay))
        }
        let sorted = nights.sorted { $0.day < $1.day }
        let firstBefore = shift(start, by: -(windowNights - 1))
        let before = sorted.filter { $0.day >= firstBefore && $0.day <= start }
        let after = sorted.filter { night in
            night.day > start && spans.contains { $0.from < night.day && ($0.to.map { night.day <= $0 } ?? true) }
        }.prefix(windowNights)

        func values(_ list: some Sequence<Night>, _ m: Measure) -> [Double] {
            list.compactMap { n in
                switch m {
                case .sleep: return n.sleepMinutes.flatMap { $0 > 0 ? $0 : nil }
                case .restingHr: return n.restingHr.flatMap { $0 > 0 ? $0 : nil }
                case .hrv: return n.hrv.flatMap { $0 > 0 ? $0 : nil }
                }
            }
        }
        let sides = Measure.allCases.map { (measure: $0, before: values(before, $0), after: values(after, $0)) }
        let effects = sides.map { side -> BehaviorEffect? in
            var byDay: [String: Double] = [:]
            for (i, v) in side.before.enumerated() { byDay["b\(i)"] = v }
            for (i, v) in side.after.enumerated() { byDay["a\(i)"] = v }
            return BehaviorInsights.effect(behaviorDays: Set(side.after.indices.map { "a\($0)" }),
                                           controlDays: Set(side.before.indices.map { "b\($0)" }),
                                           outcomeByDay: byDay, behavior: "", outcome: "")
        }
        let clear = SignificanceRule.clear(pValues: effects.map { $0?.pApprox ?? .nan },
                                           pairs: sides.map { min($0.before.count, $0.after.count) },
                                           minimum: minimumNights)
        return sides.indices.map { i in
            let side = sides[i]
            let enough = min(side.before.count, side.after.count) >= minimumNights
            guard enough, let effect = effects[i] else {
                return Comparison(measure: side.measure, change: .tooFew, before: nil, after: nil,
                                  nightsBefore: side.before.count, nightsAfter: side.after.count)
            }
            return Comparison(measure: side.measure, change: !clear[i] ? .same : (effect.delta > 0 ? .higher : .lower),
                              before: effect.meanWithout, after: effect.meanWith,
                              nightsBefore: side.before.count, nightsAfter: side.after.count)
        }
    }

    /// `day` moved by whole days, on the calendar alone.
    static func shift(_ day: String, by days: Int) -> String {
        let p = DayKeyNumbers.of(day)
        let utc = TimeZone(identifier: "UTC")!
        let cal = SoberCounter.calendar(utc)
        guard p.count == 3, let date = cal.date(from: DateComponents(year: p[0], month: p[1], day: p[2])),
              let moved = cal.date(byAdding: .day, value: days, to: date) else { return day }
        return SoberCounter.dayKey(moved, timeZone: utc)
    }

    /// The comparison from the store, over the days as every other page reads them.
    public static func read(_ record: SoberRecord, reader: StoreReader, now: Int, timeZone: TimeZone) async -> [Comparison] {
        guard let range = range(record, now: now, timeZone: timeZone) else { return [] }
        let imported = await reader.unionDailyMetrics(from: range.from, to: range.to)
        let computed = await reader.unionComputedDailyMetrics(from: range.from, to: range.to)
        let merged = StoreReader.mergeDaily(imported: imported, computed: computed)
        return nights(record, nights: merged.map(Night.init), timeZone: timeZone)
    }
}
