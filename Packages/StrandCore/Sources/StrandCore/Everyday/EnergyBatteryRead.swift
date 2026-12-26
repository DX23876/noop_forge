// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-everyday-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics
import WhoopStore

// EnergyBatteryRead.swift: the energy battery (`EnergyBattery`) from what the store holds, for both phones.
//
// Analysis migration required: no. Computed when read, stored nowhere.

public enum EnergyBatteryRead {
    /// How far back the sleeps go that the sleep pressure of the morning rests on.
    static let sleepDays = 8
    /// A main sleep under this counts as a nap: the night was not recorded, or there was none. ASSUMPTION.
    static let minNightMinutes = 120.0

    /// The main sleep of each day as one block, everything else on its own.
    struct Sleeps: Equatable { var wakeTs: Int; var all: [EnergyBattery.Sleep] }

    static func sleeps(_ sessions: [CachedSleepSession], now: Int, habitualMidsleepSec: Int?, calendar: Calendar) -> Sleeps? {
        var all: [EnergyBattery.Sleep] = [], wake: Int?
        for day in SleepNight.days(sessions.filter { $0.effectiveStartTs < now }, calendar: calendar) {
            let offset = calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(day.last?.endTs ?? now)))
            let main = SleepNight.main(day, offsetSec: offset, habitualMidsleepSec: habitualMidsleepSec)
            let inMain = Set(main?.group.map(\.startTs) ?? [])
            if let main, main.minutes.asleep >= minNightMinutes {
                all.append(.init(start: main.onset, end: main.wake, asleepMinutes: main.minutes.asleep))
                if main.wake <= now { wake = max(wake ?? 0, main.wake) }
            }
            for block in day where !(inMain.contains(block.startTs) && (main?.minutes.asleep ?? 0) >= minNightMinutes) && SleepNight.isNap(block) {
                let start = block.effectiveStartTs, staged = SleepNight.asleepMinutes(block.stagesJSON, effectiveStartTs: start)
                // A nap entered by hand or not staged yet holds no minutes asleep; nine tenths of it count (ASSUMPTION).
                all.append(.init(start: start, end: block.endTs, asleepMinutes: staged > 0 ? staged : 0.9 * Double(block.endTs - start) / 60))
            }
        }
        return wake.map { Sleeps(wakeTs: $0, all: all) }
    }

    /// The app's hourly stress against the wearer's own calm pulse, and that pulse; nil and empty before it is known.
    public struct Stress: Sendable {
        public var calmPulse: Double?
        public var hours: [DaytimeStress.HourPoint]
        public init(calmPulse: Double?, hours: [DaytimeStress.HourPoint]) { self.calmPulse = calmPulse; self.hours = hours }
        /// The next day of a span; its calm pulse is the newer one.
        public mutating func add(_ next: Stress) { calmPulse = next.calmPulse ?? calmPulse; hours += next.hours }
    }

    /// The usual bedtime after a waking. One that does not lie 10 to 20 hours after it (a night shift, a new time zone)
    /// says nothing about this day; 16 hours awake stand in for it (ASSUMPTION).
    static func bedtime(after wakeTs: Int, window: SleepWindow, calendar: Calendar) -> Int {
        let minute = window.bedtimeMinute
        let next = calendar.nextDate(after: Date(timeIntervalSince1970: TimeInterval(wakeTs + 3_600)),
                                     matching: DateComponents(hour: minute / 60, minute: minute % 60), matchingPolicy: .nextTime)
        let ts = next.map { Int($0.timeIntervalSince1970) } ?? 0
        return (10 * 3_600...20 * 3_600).contains(ts - wakeTs) ? ts : wakeTs + 16 * 3_600
    }

    /// `stress` returns the app's hourly stress reading for a span; the hosts score it (`DaytimeStressSpan`). `maxHR` is
    /// the maximum heart rate of the profile, `age` bounds what counts as a measured one.
    public static func read(reader: StoreReader, now: Int, calendar: Calendar, maxHR: Double, age: Double = 0, sex: String,
                            stress: (_ from: Int, _ to: Int) async -> Stress) async -> Result<EnergyBattery.Reading, EnergyBattery.Missing> {
        let offset = calendar.timeZone.secondsFromGMT(for: Date(timeIntervalSince1970: TimeInterval(now)))
        let sessions = await reader.allSleepSessions(from: now - sleepDays * 86_400, to: now + 86_400)
        let habitual = await reader.habitualMidsleepSec(from: now - 4_000 * 86_400, to: now + 86_400, offsetSec: offset)
        guard let sleeps = sleeps(sessions, now: now, habitualMidsleepSec: habitual, calendar: calendar) else { return .failure(.night) }
        // Charge and resting heart rate of the day the wearer woke on, as the day rows of the app hold them.
        let day = WallClock.reading(sleeps.wakeTs, timeZone: calendar.timeZone).day, from = WallClock.reading(sleeps.wakeTs - 14 * 86_400, timeZone: calendar.timeZone).day
        let rows = StoreReader.applyingEditedSleepSessions(sessions, to: StoreReader.mergeDaily(
            imported: await reader.unionDailyMetrics(from: from, to: day), computed: await reader.unionComputedDailyMetrics(from: from, to: day),
            userEditedDays: StoreReader.userEditedDays(sessions)))
        guard let charge = rows.last(where: { $0.day == day })?.recovery else { return .failure(.charge) }
        let window = await SleepWindowRead.current(reader: reader, now: now, calendar: calendar)
        // What training reached on two days of the last three months, as the training load reads it.
        let peaks = await reader.exploreSeries(key: DailyAnalysis.workoutPeakKey, source: MetricResolver.whoopSource,
                                               from: WallClock.shift(day, by: -MaxHeartRate.windowDays), to: day, dailyRows: [], suppressedSleepWakeDays: [])
        let measured = MaxHeartRate.measuredLevels(days: [day], peaks: Dictionary(peaks.map { ($0.day, $0.value) }, uniquingKeysWith: max), age: age)[day]?.bpm
        let tension = await stress(sleeps.wakeTs, now)
        let inputs = EnergyBattery.Inputs(
            wakeTs: sleeps.wakeTs, charge: charge, sleeps: sleeps.all,
            pulse: await reader.hrBuckets(from: sleeps.wakeTs, to: now, bucketSeconds: 60).map { .init(ts: $0.ts, bpm: $0.bpm) },
            stress: tension.hours.map { .init(startTs: $0.startTs, level: $0.level) }, calmPulse: tension.calmPulse,
            restingHR: rows.sorted { $0.day < $1.day }.last { $0.restingHr != nil }?.restingHr.map(Double.init) ?? StrainScorer.defaultRestingHR,
            maxHR: maxHR, measuredMaxHR: measured, sex: sex, bedtimeTs: bedtime(after: sleeps.wakeTs, window: window, calendar: calendar))
        return EnergyBattery.read(inputs, now: now)
    }
}

/// The words of the energy battery, which the app calls Forgecore. The name is the same in every language and stands in one key: a sentence
/// that needs it takes `name` as an argument and never spells it out.
public enum EnergyBatteryText {
    public static let name = CatalogPhrase("battery.title", "Forgecore")
    /// What it is, in one plain sentence, below the name.
    public static let what = CatalogPhrase("battery.what", "What you have left for today")
    public static let estimate = CatalogPhrase("battery.estimate", "An estimate from your sleep, Charge, pulse and stress. It does not measure how you feel.")
    public static func value(_ v: Double) -> CatalogPhrase { CatalogPhrase("battery.value", "%lld of 100", [.int(Int(v.rounded()))]) }
    public static func morning(_ v: Double) -> CatalogPhrase { CatalogPhrase("battery.morning", "%lld after waking", [.int(Int(v.rounded()))]) }
    public static func atBedtime(_ v: Double) -> CatalogPhrase {
        CatalogPhrase("battery.bedtime", "About %lld at bedtime if the rest of the day stays calm", [.int(Int(v.rounded()))])
    }
    public static func cause(_ c: EnergyBattery.Cause) -> CatalogPhrase {
        switch c {
        case .awake: return CatalogPhrase("battery.cause.awake", "Time awake")
        case .load: return CatalogPhrase("battery.cause.load", "Training and moving")
        case .stress: return CatalogPhrase("battery.cause.stress", "Stress")
        case .quiet: return CatalogPhrase("battery.cause.quiet", "Quiet time")
        case .nap: return CatalogPhrase("battery.cause.nap", "Nap")
        }
    }
    /// Under a day with gaps; nil when nearly everything was measured.
    public static func gaps(_ r: EnergyBattery.Reading) -> CatalogPhrase? {
        let hours = (1 - r.measured) * Double((r.curve.last?.ts ?? r.wakeTs) - r.wakeTs) / 3_600
        return r.measured >= 0.9 || hours < 0.25 ? nil : CatalogPhrase("battery.gaps", "No pulse for about %.1f hours today. Only the time itself is counted for them.", [.double(hours)])
    }
    /// Why the morning and Charge can look different, when they do; nil otherwise. Neither proves the other wrong.
    public static func morningNote(_ r: EnergyBattery.Reading) -> CatalogPhrase? { morningNote(charge: r.charge, start: r.start, asleepMinutes: r.asleepMinutes) }
    static func morningNote(charge: Double, start: Double, asleepMinutes: Double) -> CatalogPhrase? {
        if charge >= 67, start <= charge - 8 {
            return CatalogPhrase("battery.belowCharge", "Charge says your body recovered well. This value also counts your sleep, and there was little of it in the last nights.")
        }
        // Said only when it is true: six hours at least.
        if charge < 50, start >= charge + 20, asleepMinutes >= 360 {
            return CatalogPhrase("battery.aboveCharge", "Charge is low, but you have slept. This value counts both, so it starts higher than Charge.")
        }
        return nil
    }
    /// Under the training part.
    public static let training = CatalogPhrase("battery.training", "Training uses some of it. That is what it is there for.")
    public static let noStress = CatalogPhrase("battery.noStress", "Stress is not counted yet. It needs some more days with your strap to know your calm pulse.")
    public static func maximum(_ r: EnergyBattery.Reading) -> CatalogPhrase? {
        r.measuredMaxHR.map { CatalogPhrase("battery.maximum", "Your pulse reached %lld, more than the maximum in your profile. This page counts with the measured value.", [.int(Int($0.rounded()))]) }
    }
    public static func phase(_ p: EnergyBattery.Phase) -> CatalogPhrase {
        switch p {
        case .load: return cause(.load)
        case .after: return CatalogPhrase("battery.phase.after", "After training")
        case .stress: return cause(.stress)
        case .quiet: return cause(.quiet)
        case .nap: return cause(.nap)
        }
    }
    public static let missing = CatalogPhrase("battery.missing", "Not enough data yet")
    public static func reason(_ m: EnergyBattery.Missing) -> CatalogPhrase {
        switch m {
        case .night: return CatalogPhrase("battery.missing.night", "It starts with a night. Wear your strap while you sleep.")
        case .charge: return CatalogPhrase("battery.missing.charge", "Last night has no Charge yet.")
        case .readings: return CatalogPhrase("battery.missing.readings", "Your strap measured too little since you woke up.")
        case .lastNight: return CatalogPhrase("battery.missing.lastNight", "Your last night was probably not recorded.")
        }
    }
}
