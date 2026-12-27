import Foundation
import StrandAnalytics
import StrandCore
import StrandImport
import WhoopStore

/// The measures Today's tile gallery offers, in its order, and the source each one is READ from.
///
/// One table, because a tile's history must not be fetched from different places on the two phones. Until
/// 2026-11-19 the iPhone carried this list with its sources in `ForgeWidgetMeasures` while Android asked for
/// every measure under the strap's source, so its weight tile read an empty series and its two-column form
/// silently fell back to the usual-and-range line: "Weighed today · ±0,0 kg this week" on one phone and no
/// line at all on the other, from the same data.
///
/// Pure data. Analysis migration required: no.
enum TileMeasures {

    /// The catalogue's own groups, which the gallery now shows as sections (owner, 2026-11-18). A list of
    /// twenty-odd measures in one run is a list nobody reads to the end.
    enum Section: String, CaseIterable, Sendable {
        case charge, rest, effort, heart, body, food, mind
    }

    /// Catalogue key, preferred source and the section it is offered under, in the gallery's order.
    ///
    /// Charge, Effort and Rest lead their own sections and are only ever drawn across the whole row, since
    /// the three rings above already say today's number.
    static let all: [(key: String, source: String, section: Section)] = [
        ("recovery", MetricResolver.whoopSource, .charge),

        ("sleep_performance", MetricResolver.whoopSource, .rest),
        ("sleep_total_min", MetricResolver.whoopSource, .rest),
        ("sleep_debt_min", MetricResolver.whoopSource, .rest),

        ("strain", MetricResolver.whoopSource, .effort),
        ("steps", MetricResolver.whoopSource, .effort),
        ("active_kcal", MetricResolver.appleHealthSource, .effort),
        ("hr_zones13_min", MetricResolver.whoopSource, .effort),
        ("hr_zones45_min", MetricResolver.whoopSource, .effort),

        ("hrv", MetricResolver.whoopSource, .heart),
        ("rhr", MetricResolver.whoopSource, .heart),
        ("spo2", MetricResolver.whoopSource, .heart),
        ("resp_rate", MetricResolver.whoopSource, .heart),
        // The measured VO₂max (`MeasuredVO2`), never NOOP's estimate; a tile saved with the estimate's key reads
        // this one (`MeasuredVO2.headlineKey`).
        ("vo2max", MetricResolver.appleHealthSource, .heart),
        ("stress", MetricResolver.whoopSource, .heart),

        ("weight", "noop-weight", .body),
        ("body_fat", MetricResolver.appleHealthSource, .body),
        ("lean_mass", MetricResolver.appleHealthSource, .body),
        ("skin_temp", MetricResolver.whoopSource, .body),
        // One age heads anything (Training Load plan Q32): AgeLess, its own card. Fitness age and body age join the
        // fitness profile later and stay in the Lab until then; a saved tile of either becomes the AgeLess card
        // (`retiredAgeKeys`).
        ("vitality", MetricResolver.whoopSource, .body),

        // The two nutrition keys name a lane here only for the route they open; what they SHOW is
        // resolved for every reader in `NutritionReads` (Apple Health, an import, the food log, a typed
        // correction), so the tile cannot hold different days from the Food page.
        ("calories_in", "nutrition-csv", .food),
        // The one macro with a goal of its own in the core, so the only one worth a tile beside the
        // Nutrition card (owner, 2026-11-18).
        ("protein_g", "nutrition-csv", .food),

        ("mood", "noop-mood", .mind),
    ]

    /// Which colour a measure is drawn in, NAMED rather than coloured.
    ///
    /// Each phone keeps its own palette and its own way of resolving a colour; which measure gets which
    /// colour is one decision, and it belongs here. The two tables had drifted apart: the iPhone drew
    /// Charge, Effort and Rest in the plain accent blue because its table never listed them, and protein
    /// blue where Android drew it in the energy colour; Android drew the weight and the skin temperature
    /// in the sleep violet where the iPhone used amber. Four measures, two phones, one account
    /// (2026-11-19).
    ///
    /// Unlisted falls to `rest`, which is what Android's table already did.
    enum Tint: String, Sendable, CaseIterable {
        case charge, effort, rest, cyan, rose, amber, energy
    }

    /// Measures whose saved Today tile becomes the AgeLess card (Q32): one age heads anything.
    static let retiredAgeKeys: Set<String> = ["fitness_age", "body_age"]

    static func tint(forKey key: String) -> Tint {
        switch key {
        case "recovery", "steps", "vo2max", "vo2max_est": return .charge
        case "strain", "stress": return .effort
        case "sleep_performance", "sleep_total_min", "sleep_debt_min": return .rest
        case "hrv", "spo2", "mood": return .cyan
        case "rhr", "resp_rate", "hr_zones13_min", "hr_zones45_min": return .rose
        case "weight", "skin_temp", "body_fat", "lean_mass": return .amber
        case "active_kcal", "energy_kcal", "calories_in", "protein_g": return .energy
        default: return .rest
        }
    }

    /// How long a measure's newest value may stand on a tile.
    enum Standing: Sendable {
        /// A day's total: yesterday's is not today's, so without a value today the tile has none.
        case dayTotal
        /// A night's or a day's reading: an older one stands for a week, with its date (`Baselines.vitalCarryDays`).
        case night
        /// Measured now and then: the last one stands until the next, with its date.
        case lasting
    }

    static func standing(forKey key: String) -> Standing {
        if key == "strain" || MeasureFacts.drawsTheWeek(forKey: key) { return .dayTotal }
        switch key {
        case "weight", "body_fat", "lean_mass", "vo2max", "vo2max_est", "vitality", "fitness_age", "body_age", "mood":
            return .lasting
        default: return .night
        }
    }

    /// Whether the page of `key` under `source` is the one its tile opens, and so reads the tile's own history
    /// (`StoreReader.tileHistory`). The catalogue's entry of the same measure from another single source keeps that
    /// source's readings alone.
    static func isTilePage(key: String, source: String) -> Bool {
        all.contains { $0.key == key && MetricCatalog.detailSource(key: key, source: $0.source) == source }
    }

    /// The keys alone, in the same order.
    static var keys: [String] { all.map(\.key) }

    /// The source a key is read from, the strap's for anything the gallery does not name.
    static func source(forKey key: String) -> String {
        all.first { $0.key == key }?.source ?? MetricResolver.whoopSource
    }

    /// How far back a tile reads, decided here so both phones hold the same history in their hands.
    ///
    /// Sixty days covers the thirty a tile draws plus the thirty its change chip is read against. What is
    /// measured now and then needs a year instead: VO2max, the fitness age and the two body ages move too
    /// slowly for a month to show anything, and their own row-wide form is a year (owner, 2026-11-19), and a
    /// weigh-in of three months ago still stands on the Weight page, so its tile must find it too.
    static func windowDays(forKey key: String) -> Int {
        standing(forKey: key) == .lasting ? 365 : 60
    }
}

/// One measure's history as a Today tile reads it: the days it has, oldest first, and the scale they are on
/// where that is a question.
struct TileHistory: Sendable {
    let days: [String]
    let values: [Double]
    /// Which of skin temperature's two scales these values are on, nil for every other measure.
    let skinKind: SkinTempDisplay.Kind?
    /// Where each day's value comes from, for the night vitals (`NightVitals`); empty for every other measure.
    let origins: [NightVitals.Origin]
    /// The source behind a day that the measure's own source does not have, by day key; empty where none was filled.
    let filled: [String: String]

    init(days: [String], values: [Double], skinKind: SkinTempDisplay.Kind? = nil, origins: [NightVitals.Origin] = [],
         filled: [String: String] = [:]) {
        self.days = days; self.values = values; self.skinKind = skinKind; self.origins = origins; self.filled = filled
    }

    init(_ nights: [NightVitals.Point]) {
        self.init(days: nights.map(\.day), values: nights.map(\.value), origins: nights.map(\.origin))
    }

    init(_ points: [(day: String, value: Double)], filled: [String: String] = [:]) {
        self.init(days: points.map(\.day), values: points.map(\.value), filled: filled)
    }

    /// One value a day, oldest first: the first of `lanes` that has the day gives it. What any lane after the first
    /// gave is named in `filled`.
    init(lanes: [(source: String, points: [(day: String, value: Double)])]) {
        var byDay: [String: Double] = [:], filled: [String: String] = [:]
        for (index, lane) in lanes.enumerated() {
            for p in lane.points where byDay[p.day] == nil {
                byDay[p.day] = p.value
                if index > 0 { filled[p.day] = lane.source }
            }
        }
        self.init(byDay.keys.sorted().map { (day: $0, value: byDay[$0]!) }, filled: filled)
    }

    /// `series` with the day of the newest night taken from the night itself: the daily row can hold another total
    /// for it (another source, a nap folded in), and the Sleep page and the timeline show the night.
    static func withLatestNight(_ series: [(day: String, value: Double)], wakeDay: String,
                                asleepMinutes: Double) -> [(day: String, value: Double)] {
        series.filter { $0.day < wakeDay } + [(day: wakeDay, value: asleepMinutes)] + series.filter { $0.day > wakeDay }
    }

    var points: [MeasureFacts.Point] {
        zip(days, values).map { MeasureFacts.Point(day: $0, value: $1) }
    }

    static let none = TileHistory(days: [], values: [])
}

extension StoreReader {

    /// Read a tile's history for `key`, by the route that measure needs.
    ///
    /// The page a tile opens reads the same (`MetricExplorerView`, Android's `VitalDetailScreen` and Explore), so a
    /// tile and its page cannot hold different days.
    ///
    /// Some measures do not come from the plain Explore read, and each is a case where reading the stored
    /// column instead prints a plausible figure that is not the one the rest of the app shows:
    ///
    /// - **Steps** go through the app's one step resolver and the source the wearer chose (`StepsSource`),
    ///   the same read the steps page, the rolling tile and AgeLess use. The stored `steps` column alone is
    ///   the strap's count, so a phone-steps wearer would see a different total on Today than on the steps
    ///   page.
    /// - **Skin temperature** is bimodal: one column holds a wrist temperature from an import and a
    ///   baseline move from the computed pipeline (#1705), so the pair is read per night and reduced to the
    ///   newest night's scale. Averaging across the two is arithmetic on two scales and looks entirely
    ///   plausible.
    /// - **Heart rate variability, resting heart rate, breathing and blood oxygen** are a night's readings, one
    ///   value a night from the strongest source that has it (`NightVitals`), the strap's own saturation included.
    /// - **Weight** is the wearer's weigh-ins over the health store's (`WeightSeries`), as the Weight page has it.
    /// - **Body fat and lean mass** take what the wearer typed on the Body page over the health store's.
    /// - **Active energy** is what the phone's health store counted. Health Connect's import keeps it in its daily row
    ///   alone, so that row is read behind the store's series. The strap's `activeKcalEst` is never read here: despite
    ///   its name it is a whole-day burn with the resting part in it. The energy model fills the other days
    ///   (`Repository.tileHistory`, `CoreEnergyDetail.activeHistory`).
    /// - Everything else takes each day from its gallery source, and a day that source lacks from any other
    ///   catalogue source of the same measure. Until 2026-12-27 another source was asked only when the first was
    ///   empty, so one old import hid every later day of the source in use.
    ///
    /// - **VO₂max** is the measured value only (`MeasuredVO2`: the entered test while it counts, else Apple Health,
    ///   else Health Connect), as the line of the source that heads it. NOOP's estimate never fills a tile, and a
    ///   tile saved with the estimate's key reads the measured one. No measurement is an empty history, which the
    ///   tile words as "no measurement yet".
    func tileHistory(key requested: String, from: String, to: String, dailyRows: [DailyMetric],
                     suppressedSleepWakeDays: Set<String>,
                     skinTempPrefer: SkinTempDisplay.Kind = .absolute,
                     manualVO2: (day: String, value: Double)? = nil) async -> TileHistory {
        let key = MeasuredVO2.headlineKey(requested)
        if key == MeasuredVO2.measuredKey {
            func points(_ source: String) async -> [(day: String, value: Double)] {
                await exploreSeries(key: key, source: source, from: CycleSnapshot.add(-365, to: from) ?? from, to: to,
                                    dailyRows: [], suppressedSleepWakeDays: [])
                    .map { (day: $0.day, value: $0.value) }
            }
            let apple = await points(MetricResolver.appleHealthSource)
            let healthConnect = await points(MetricResolver.healthConnectSource)
            let tests = FitnessFieldTests.stored()
            let reading = MeasuredVO2.resolve(manual: manualVO2, appleHealth: apple, healthConnect: healthConnect,
                                              strapTests: tests, through: to)
            let line = MeasuredVO2.line(for: reading, appleHealth: apple, strapTests: tests,
                                        healthConnect: healthConnect, through: to)
            // The window's readings, and the headline itself even when it was measured before the window opened.
            let shown = line.filter { $0.day >= from }
            let kept = shown.isEmpty ? Array(line.suffix(1)) : shown
            return TileHistory(days: kept.map(\.day), values: kept.map(\.value))
        }
        if key == "steps" {
            let points = await MetricResolver.resolvedSteps(store: store, actualWhoopSource: activeDeviceId,
                                                            from: from, to: to).points
            return TileHistory(days: points.map(\.day), values: points.map(\.value))
        }
        if key == "skin_temp" {
            let readings = dailyRows
                .filter { $0.day >= from && $0.day <= to }
                .sorted { $0.day < $1.day }
                .compactMap { row -> (day: String, reading: SkinTempDisplay.Reading)? in
                    SkinTempDisplay.leadReading(absC: row.skinTempC, devC: row.skinTempDevC,
                                                prefer: skinTempPrefer).map { (row.day, $0) }
                }
            // The newest night decides the scale and the older nights on the other one are dropped rather
            // than mixed in: the kind is KNOWN here instead of guessed from how large the number looks.
            guard let kind = readings.last?.reading.kind else { return .none }
            let kept = readings.filter { $0.reading.kind == kind }
            return TileHistory(days: kept.map(\.day), values: kept.map(\.reading.value), skinKind: kind)
        }
        if NightVitals.keys.contains(key) {
            return TileHistory(await nightVital(key: key, from: from, to: to))
        }
        if key == WhoopStore.bodyWeightMetricKey {
            return TileHistory(await WeightSeries.series(reader: self, from: from, to: to).map { (day: $0.day, value: $0.value) })
        }
        if BodyMetricsReader.appleHealthBodyKeys.contains(key) {
            var typed: [LabMarkerRow] = []
            for scope in Set([activeDeviceId, MetricResolver.appleHealthSource]) {
                typed += ((try? await store.labMarkers(deviceId: scope, category: LabMarkerCategory.bodyMeasurement.rawValue)) ?? [])
                    .filter { $0.markerKey == key && $0.day >= from && $0.day <= to }
            }
            // The day's last entry, as the Body page reads it.
            var lanes = [(source: activeDeviceId,
                          points: typed.sorted { $0.takenAt > $1.takenAt }.compactMap { row in row.value.map { (day: row.day, value: $0) } })]
            for source in [MetricResolver.appleHealthSource, MetricResolver.healthConnectSource] {
                lanes.append((source, await series(key: key, source: source, from: from, to: to, suppressedSleepWakeDays: [])))
            }
            return TileHistory(lanes: lanes)
        }
        var sources = [TileMeasures.source(forKey: key)]
        sources += MetricCatalog.all.filter { $0.key == key && !sources.contains($0.source) }.map { $0.source }
        if sources.contains(MetricResolver.appleHealthSource) { sources.append(MetricResolver.healthConnectSource) }
        var lanes: [(source: String, points: [(day: String, value: Double)])] = []
        for source in sources {
            lanes.append((source, await exploreSeries(key: key, source: source, from: from, to: to,
                                                      dailyRows: dailyRows,
                                                      suppressedSleepWakeDays: suppressedSleepWakeDays)))
            if key == "active_kcal" {
                let rows = (try? await store.appleDaily(deviceId: source, from: from, to: to)) ?? []
                lanes.append((source, rows.compactMap { row in row.activeKcal.map { (day: row.day, value: $0) } }))
            }
        }
        return TileHistory(lanes: lanes)
    }
}
