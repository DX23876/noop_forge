#if os(iOS)
import SwiftUI
import Combine
import StrandAnalytics
import StrandCore
import WhoopStore

/// The nightly vitals as every Forge screen shows them: Today's tiles, the Health tab's tiles and head, and the
/// bands on the heart page. One resolve per data refresh, logical day and unit choice, shared, so the screens
/// cannot hold different values, days or verdicts for the same night.
///
/// The nights are `Repository.nightVitals`, the one read behind these tiles, Today's lines and each vital's page
/// (`NightVitals`); the verdicts are `BodyVitalSigns.readings`. On top of them the snapshot carries the one logical day everything is read against, the newest stored day per
/// vital (so a blank tile can say when it last had a reading) and each vital's usual band (`VitalReadout`).
@MainActor
final class ForgeVitalsReadout: ObservableObject {
    static let shared = ForgeVitalsReadout()

    /// What a screen shows the vitals against: the loaded store, the logical day and the reader's units. A screen
    /// keys its resolve on this and treats a snapshot with an equal key as current, so a data refresh, which does
    /// not change the key, keeps the last snapshot on screen while the readout builds the next (`follow`) instead
    /// of putting every vital tile back to loading.
    struct Key: Hashable {
        /// A snapshot built before the store's first refresh holds no rows, so it is never current once loaded.
        let loaded: Bool
        let todayKey: String
        let unitSystem: String
        let temperature: String
        let skinTemp: String
    }

    /// Everything a resolve depends on: the key plus the source rows. `refreshSeq` stands for the rows: the
    /// Repository assigns `vitalRows` only in the publish that bumps it; `dayCount` covers previews, which set
    /// `days` alone. `analysis` stands for what an analysis pass writes beside the rows: the strap's own blood
    /// oxygen is a series, so a night whose row did not change again could land without a new `refreshSeq`, and the
    /// tile then said "No data yet" for the rest of the run while the page had the night (13.2.0, strap 5.0).
    struct Revision: Hashable {
        let key: Key
        let refreshSeq: Int
        let analysis: Int
        let dayCount: Int
    }

    /// Immutable once built; the readings' closures are pure number formatters, so handing a snapshot to the
    /// screens that wait on the same resolve shares nothing mutable.
    struct Snapshot: @unchecked Sendable {
        let revision: Revision
        var key: Key { revision.key }
        /// The logical day every line under the vitals is read against: the snapshot's one clock.
        var todayKey: String { key.todayKey }
        let readings: [BodyVitalReading]
        /// The newest stored day per reading key, including days past the carry window.
        let lastDay: [String: String]
        /// Each shown vital's usual band, by reading key. Missing where it could not be placed.
        let bands: [String: VitalReadout.UsualBand]
        /// The four night vitals behind the readings, by catalogue key: a tile draws its line from the very nights
        /// its figure comes from.
        let nights: [String: [NightVitals.Point]]

        func reading(_ key: String) -> BodyVitalReading? { readings.first { $0.key == key } }

        /// Which night a vital's value belongs to. A blank vital is stale when its newest stored night lies past
        /// the carry window, and has none otherwise (for example a night refused for an over-count).
        func recency(_ key: String) -> VitalReadout.Recency {
            if let r = reading(key), r.value != nil {
                return VitalReadout.recency(day: r.day, todayKey: todayKey)
            }
            let last = VitalReadout.recency(day: lastDay[key], todayKey: todayKey)
            if case .stale = last { return last }
            return .none
        }

        /// Counted over the very tiles the page shows below it, each by its own caption ("In your range", "Typical range").
        var headline: VitalReadout.Headline {
            VitalReadout.headline(readings.filter { $0.value != nil }.map(\.banding))
        }

        /// The newest day any counted vital was measured, for a head with nothing current to count.
        var newestLastDay: String? {
            Self.bandedKeys.compactMap { lastDay[$0] }.max()
        }

        /// The vitals the head and the bands speak about, in the order the Health tab shows them.
        static let bandedKeys = ["hrv", "rhr", "spo2", "resp", "skin"]
    }

    @Published private(set) var snapshot: Snapshot?
    private var inflight: (revision: Revision, task: Task<Snapshot, Never>)?
    /// The repository whose refreshes the readout follows once a screen has asked (`follow`).
    private weak var followedRepo: Repository?
    private var following: AnyCancellable?

    /// The key for `now` and the reader's current unit choices.
    func key(repo: Repository, now: Date) -> Key {
        let defaults = UserDefaults.standard
        return Key(loaded: repo.loaded, todayKey: BodyVitalSigns.logicalDayKey(now),
                   unitSystem: defaults.string(forKey: UnitPrefs.systemKey) ?? "",
                   temperature: defaults.string(forKey: UnitPrefs.temperatureKey) ?? "",
                   skinTemp: defaults.string(forKey: UnitPrefs.skinTempDisplayKey) ?? "")
    }

    /// Counts the resolves that started a build, so only the latest one stores its snapshot.
    private var generation = 0

    private func revision(repo: Repository, now: Date) -> Revision {
        Revision(key: key(repo: repo, now: now), refreshSeq: repo.refreshSeq,
                 analysis: repo.analysisRevision, dayCount: repo.days.count)
    }

    /// The snapshot for `now`, resolved at most once per revision however many screens ask at the same moment.
    @discardableResult
    func resolve(repo: Repository, now: Date = Date()) async -> Snapshot {
        follow(repo)
        let revision = self.revision(repo: repo, now: now)
        if let snapshot, snapshot.revision == revision { return snapshot }
        if let inflight, inflight.revision == revision { return await inflight.task.value }
        let task = Task { await Self.build(repo: repo, revision: revision, now: now) }
        inflight = (revision, task)
        generation &+= 1
        let started = generation
        let built = await task.value
        if inflight?.revision == revision { inflight = nil }
        // A slower resolve for an older revision never replaces a newer one: the build runs detached, so an older
        // one can finish last. Only the latest resolve started may store its result.
        if snapshot == nil || started == generation { snapshot = built }
        return built
    }

    /// Builds the next snapshot after each data refresh by itself, since the screens' key does not change with one:
    /// the last snapshot stays on screen until the new one replaces it. `@Published` sends before the value is
    /// stored, so the resolve runs on the next turn of the main actor, once the refresh has landed.
    private func follow(_ repo: Repository) {
        guard followedRepo !== repo else { return }
        followedRepo = repo
        following = repo.$refreshSeq.removeDuplicates()
            .combineLatest(repo.$days.map(\.count).removeDuplicates(),
                           repo.revisions.$analysis.removeDuplicates())
            .dropFirst()
            .sink { [weak self, weak repo] _ in
                Task { @MainActor in
                    guard let self, let repo else { return }
                    await self.resolve(repo: repo)
                }
            }
    }

    private static func build(repo: Repository, revision: Revision, now: Date) async -> Snapshot {
        // The flags the shipped Health tiles read, so an over-counted night is captioned identically.
        let overCount = await repo.exploreSeries(key: "hrv_rr_overcount", source: "my-whoop", days: 14)
        let nights = await repo.nightVitals()
        let overCountByDay = Dictionary(overCount.map { ($0.day, $0.value) }, uniquingKeysWith: { a, _ in a })
        let rows = repo.vitalMetricRows
        // The readings, bands and history walk every vital row of every day: off the main thread.
        return await Task.detached(priority: .userInitiated) {
            // Previews hold rows without a store.
            compute(rows: rows, nights: nights.isEmpty ? BodyVitalSigns.nights(sourceRows: rows) : nights,
                    revision: revision, now: now, overCountByDay: overCountByDay)
        }.value
    }

    nonisolated private static func compute(rows: [SourcedDailyMetric], nights: [String: [NightVitals.Point]],
                                            revision: Revision, now: Date,
                                            overCountByDay: [String: Double]) -> Snapshot {
        let key = revision.key
        let system = UnitSystem(rawValue: key.unitSystem) ?? .metric
        let readings = BodyVitalSigns.readings(
            sourceRows: rows,
            temperatureUnit: UnitPrefs.resolveTemperature(system: system, override: key.temperature),
            now: now,
            nights: nights,
            hrvOverCountByDay: overCountByDay,
            skinTempPreferred: SkinTempDisplay.Kind(rawValue: key.skinTemp) ?? .absolute)
        var lastDay = lastDays(rows)
        for (measure, points) in nights { lastDay[readingKey(forMeasure: measure) ?? measure] = points.last?.day }
        var bands: [String: VitalReadout.UsualBand] = [:]
        for r in readings {
            if let band = usualBand(r, rows: rows, nights: nights) { bands[r.key] = band }
        }
        return Snapshot(revision: revision, readings: readings, lastDay: lastDay, bands: bands, nights: nights)
    }

    // MARK: - The newest stored day per vital

    /// Skin temperature's; the four night vitals take theirs from their nights.
    nonisolated private static func lastDays(_ rows: [SourcedDailyMetric]) -> [String: String] {
        var out: [String: String] = [:]
        func note(_ key: String, _ day: String, _ has: Bool) {
            guard has, day > (out[key] ?? "") else { return }
            out[key] = day
        }
        for row in rows {
            let m = row.metric
            // Skin temperature has no Apple Health stand-in (`BodyVitalSigns`), so an Apple row does not count.
            note("skin", m.day, row.source != .appleHealth && (m.skinTempC != nil || m.skinTempDevC != nil))
        }
        return out
    }

    // MARK: - The usual band behind each verdict

    /// The usual band for a shown reading, from the nights before it, in the source order `BodyVitalSigns`
    /// resolves. The band is kept only when its verdict equals the
    /// reading's own: a band that disagreed with the tile's "In your range" would be a second answer to one
    /// question, so a vital whose history cannot be rebuilt exactly shows its value without a band.
    nonisolated private static func usualBand(_ r: BodyVitalReading, rows: [SourcedDailyMetric],
                                              nights: [String: [NightVitals.Point]]) -> VitalReadout.UsualBand? {
        guard let value = r.value, let day = r.day else { return nil }
        let series: [(day: String, value: Double)]
        switch r.key {
        case "hrv", "rhr": series = (nights[r.key] ?? []).map { ($0.day, $0.value) }
        case "resp": series = (nights["resp_rate"] ?? []).map { ($0.day, $0.value) }
        case "spo2": series = []
        case "skin":
            let absPoints = skinPoints(rows) { $0.skinTempC }
            // The series the tile is showing: the absolute column when that night's absolute is the figure.
            let fromAbsolute = absPoints.last(where: { $0.day == day })?.value == value
            series = fromAbsolute ? absPoints : skinPoints(rows) { $0.skinTempDevC }
        default:
            return nil
        }
        guard let band = VitalReadout.usualBand(key: r.key, value: value, history: history(before: day, series)) else { return nil }
        return band.result == r.banding ? band : nil
    }

    nonisolated private static func skinPoints(_ rows: [SourcedDailyMetric],
                                               _ value: (DailyMetric) -> Double?) -> [(day: String, value: Double)] {
        let order: [DailyMetricSource] = [.whoopImport, .noopComputed, .localCache]
        var byDay: [String: Double] = [:]
        for source in order {
            for row in rows where row.source == source {
                guard byDay[row.metric.day] == nil, let v = value(row.metric) else { continue }
                byDay[row.metric.day] = v
            }
        }
        return byDay.map { (day: $0.key, value: $0.value) }.sorted { $0.day < $1.day }
    }

    nonisolated private static func history(before day: String, _ points: [(day: String, value: Double)]) -> [Double?] {
        VitalBands.calendarSeries(points.filter { $0.day < day }.map { ($0.day, Optional($0.value)) })
    }

    // MARK: - Words

    /// The reading key of a Today measure, for the measures that are nightly vitals.
    nonisolated static func readingKey(forMeasure key: String) -> String? {
        switch key {
        case "hrv": return "hrv"
        case "rhr": return "rhr"
        case "spo2": return "spo2"
        case "resp_rate": return "resp"
        case "skin_temp": return "skin"
        default: return nil
        }
    }

    /// A day key as a short date in the reader's language: day and month, the year only when it is not this one.
    /// A sentence that goes on with a full stop takes the month in full: "2. Dez.." had two.
    static func dayText(_ day: String, todayKey: String,
                        month: Date.FormatStyle.Symbol.Month = .abbreviated) -> String? {
        TileReading.dayText(day, todayKey: todayKey, month: month)
    }

    /// The quiet line under a vital that is not from last night: "from 3 Dec" under an older value still shown,
    /// "Last reading 28 Nov" under a blank one. Nil for last night and for a vital never measured.
    /// With `lastKnown` (the stored figure past the carry window) a blank one reads "Last 55 ms · 28 Nov".
    static func recencyLine(_ recency: VitalReadout.Recency, todayKey: String, lastKnown: String? = nil) -> String? {
        switch recency {
        case .earlier(let day):
            return dayText(day, todayKey: todayKey).map { String(localized: "from \($0)") }
        case .stale(let day):
            guard let text = dayText(day, todayKey: todayKey) else { return nil }
            if let lastKnown { return String(localized: "Last \(lastKnown) · \(text)") }
            return String(localized: "Last reading \(text)")
        case .lastNight, .none:
            return nil
        }
    }

    /// The sentence over the vitals and the quiet line under it. One function, read by the Health tab and the
    /// heart page, so the two heads cannot word the same state differently.
    static func head(_ snapshot: Snapshot?, recalculating: Bool) -> (title: String, detail: String?) {
        // A snapshot built before the store's first refresh holds no rows; it knows as little as none at all.
        guard let snapshot, snapshot.key.loaded else { return (String(localized: "Reading your vitals…"), nil) }
        switch snapshot.headline {
        case .nothingScored:
            if recalculating {
                return (String(localized: "Your vitals are being recalculated"),
                        String(localized: "They come back as soon as the update finishes."))
            }
            if let last = snapshot.newestLastDay, let text = dayText(last, todayKey: snapshot.todayKey, month: .wide) {
                return (String(localized: "No readings in the last week"),
                        String(localized: "Last reading \(text). Wear the strap overnight to fill these in."))
            }
            return (String(localized: "No readings yet"),
                    String(localized: "They appear after your first night with the strap."))
        case .noUsualYet:
            return (String(localized: "Not enough nights yet to know your usual range"),
                    recalculating ? String(localized: "Recalculating, so figures may still change.") : nil)
        case .counted(let inRange, let of):
            return (String(localized: "\(inRange) of \(of) in range"),
                    recalculating ? String(localized: "Recalculating, so figures may still change.") : nil)
        }
    }

    /// Whether an update is recalculating stored analysis right now (the state the Today banner follows).
    static func isRecalculating(_ engine: IntelligenceEngine) -> Bool {
        AnalysisUpdateBanner.kind(of: engine.analysisMaintenancePhase) == .running
    }
}
#endif
