import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

// Analysis migration required: no. Presentation: the catalogue of measures with the latest stored value of each.

/// "All metrics" on Android, as the iPhone's `MetricExplorerView` lists it: the catalogue by category, one row for each
/// measure with where it comes from, its latest reading and how much stands behind it. The search and both filters are
/// the iPhone's own rules (`MetricExplorerFilter`, `MetricExplorerSource`).
enum CoreMetricExplorer {
    struct Page: Encodable {
        let categories: [Category]
        let filters: [Filter]
        let withDataLabel: String
    }

    struct Filter: Encodable {
        let id: String
        let label: String
    }

    struct Category: Encodable {
        /// The catalogue's raw identifier, which a remembered folded category is stored under.
        let id: String
        let name: String
        let rows: [Row]
    }

    struct Row: Encodable {
        let key: String
        let source: String
        let title: String
        /// Raw unit of the stored value ("kg" stays "kg"); the page's own unit choice is the host's.
        let unit: String
        let decimals: Int
        let higherIsBetter: Bool?
        let sources: String
        /// The latest reading of the last sixty days as the row writes it, and its day; nil where there is none.
        let latest: String?
        let day: String?
        /// "Measured in 11 of 13 weeks", or what is missing.
        let basis: String?
        let hasData: Bool
    }

    struct Point: Encodable {
        let day: String
        let value: Double
    }

    /// The basis window and the shorter one the latest value is taken from, as the iPhone's row has them.
    static let basisWeeks = 13
    static let latestWindowDays = 60

    static func page(_ args: [String: Any], reader: StoreReader, now: Date = Date()) async -> Page {
        let query = args["query"] as? String ?? ""
        let onlyWithData = (args["withData"] as? Bool) ?? false
        let source = MetricExplorerSource(rawValue: args["source"] as? String ?? "") ?? .all
        let healthName = args["healthName"] as? String ?? "Health Connect"
        let system = UnitSystem(rawValue: args["system"] as? String ?? "") ?? .metric
        let temperature = TemperatureUnit(rawValue: args["temperature"] as? String ?? "") ?? .celsius
        let effort = EffortScale(rawValue: args["effortScale"] as? String ?? "") ?? .hundred
        let firstWeekday = (args["firstWeekday"] as? NSNumber)?.intValue ?? 2

        let today = StoreReader.localDayKey(now)
        let windowDays = basisWeeks * 7
        let from = StoreReader.localDayKey(now.addingTimeInterval(-Double(windowDays) * 86_400))
        let latestFrom = StoreReader.localDayKey(now.addingTimeInterval(-Double(latestWindowDays) * 86_400))
        let recent = await recentSeries(reader: reader, from: from, to: today)
        let held = await heldKeys(reader: reader)
        let everyDay = await CoreRead.dailyRows(from: "0000-01-01", to: today, reader: reader)
        var filled = Set<String>()
        for metric in MetricCatalog.all {
            let hasRecent = !(recent[metric.id] ?? []).isEmpty
            if hasRecent || isHeld(metric, held: held, days: everyDay, reader: reader) { filled.insert(metric.id) }
        }

        func label(_ metric: MetricDescriptor) -> String {
            guard metric.source == MetricResolver.appleHealthSource else { return metric.sourceLabel }
            // An Apple Health file can be imported here too, so the name follows the store that holds the measure.
            let fromFile = held[MetricResolver.appleHealthSource]?.contains(metric.key) == true
            return fromFile ? metric.sourceLabel : healthName
        }

        var categories: [Category] = []
        for category in MetricCatalog.categories {
            let name = MetricCatalog.categoryDisplayName(category)
            let groups = MetricCatalog.groupedByMeasurement(MetricCatalog.inCategory(category))
            let visible = MetricExplorerFilter.visibleGroups(groups, query: query, categoryName: name,
                                                             availability: onlyWithData ? .withData : .all,
                                                             nonEmptyIDs: filled)
            var rows: [Row] = []
            for group in visible {
                let kept = group.filter { source.includes($0) }
                guard let first = kept.first else { continue }
                let withData = kept.filter { filled.contains($0.id) }
                let metric = withData.first ?? first
                let names = (withData.isEmpty ? kept : withData).map(label)
                let series = recent[metric.id] ?? []
                let last = series.last.flatMap { $0.day >= latestFrom ? $0 : nil }
                let hasData = !withData.isEmpty
                let basis = DataBasis.count(dayKeys: series.map(\.day), today: today, windowDays: windowDays,
                                            firstWeekday: firstWeekday)
                let line: String
                if !hasData {
                    line = DataBasisWording.line(.empty, key: metric.key)
                } else if basis.phrase == .nothingYet {
                    line = String(localized: "Nothing in the last \(basisWeeks) weeks")
                } else {
                    line = DataBasisWording.line(basis, key: metric.key)
                }
                let latest = last.map {
                    metric.format($0.value, system: system, temperature: temperature, effortScale: effort)
                }
                rows.append(Row(key: metric.key, source: metric.source, title: metric.title, unit: metric.unit,
                                decimals: metric.decimals, higherIsBetter: metric.higherIsBetter,
                                sources: names.joined(separator: ", "), latest: latest, day: last?.day, basis: line,
                                hasData: hasData))
            }
            if !rows.isEmpty { categories.append(Category(id: category, name: name, rows: rows)) }
        }
        let filters = MetricExplorerSource.allCases.map {
            Filter(id: $0.rawValue, label: $0 == .appleHealth ? healthName : $0.label)
        }
        return Page(categories: categories, filters: filters, withDataLabel: MetricExplorerAvailability.withData.label)
    }

    /// Every stored day of one catalogue entry, ascending.
    static func series(key: String, source: String, reader: StoreReader, now: Date = Date()) async -> [Point] {
        let to = StoreReader.localDayKey(now)
        let from = "0000-01-01"
        let days = source == MetricResolver.whoopSource ? await CoreRead.dailyRows(from: from, to: to, reader: reader) : []
        let points = await stored(key: key, source: source, from: from, to: to, days: days, reader: reader)
        return points.map { Point(day: $0.day, value: $0.value) }
    }

    /// The phone's health store writes under another id on each platform; one catalogue entry stands for both.
    private static func stored(key: String, source: String, from: String, to: String, days: [DailyMetric],
                               reader: StoreReader) async -> [(day: String, value: Double)] {
        let points = await reader.exploreSeries(key: key, source: source, from: from, to: to, dailyRows: days,
                                                suppressedSleepWakeDays: [])
        guard points.isEmpty, source == MetricResolver.appleHealthSource else { return points }
        return await reader.exploreSeries(key: key, source: MetricResolver.healthConnectSource, from: from, to: to,
                                          dailyRows: days, suppressedSleepWakeDays: [])
    }

    /// The last thirteen weeks of every catalogue entry; the strap's in one store read.
    private static func recentSeries(reader: StoreReader, from: String, to: String) async
        -> [String: [(day: String, value: Double)]] {
        let days = await CoreRead.dailyRows(from: from, to: to, reader: reader)
        let strapKeys = MetricCatalog.all.filter { $0.source == MetricResolver.whoopSource }.map(\.key)
        let strap = await reader.exploreSeries(keys: strapKeys, source: MetricResolver.whoopSource, from: from, to: to,
                                               dailyRows: days, suppressedSleepWakeDays: [])
        var out: [String: [(day: String, value: Double)]] = [:]
        for metric in MetricCatalog.all {
            if metric.source == MetricResolver.whoopSource {
                out[metric.id] = strap[metric.key] ?? []
            } else {
                out[metric.id] = await stored(key: metric.key, source: metric.source, from: from, to: to, days: [],
                                              reader: reader)
            }
        }
        return out
    }

    /// Which keys each stored source holds at all, from one grouped query.
    private static func heldKeys(reader: StoreReader) async -> [String: Set<String>] {
        var held: [String: Set<String>] = [:]
        for entry in (try? await reader.store.metricCatalog()) ?? [] { held[entry.source, default: []].insert(entry.key) }
        return held
    }

    /// `Repository.nonEmptyMetricIDs`: whether a measure holds anything, however old.
    private static func isHeld(_ metric: MetricDescriptor, held: [String: Set<String>], days: [DailyMetric],
                               reader: StoreReader) -> Bool {
        if metric.source == MetricResolver.appleHealthSource,
           held[MetricResolver.healthConnectSource]?.contains(metric.key) == true { return true }
        guard metric.source == MetricResolver.whoopSource else {
            return held[metric.source]?.contains(metric.key) == true
        }
        let keys = [metric.key] + HeartZoneMinutes.countedKeys(for: metric.key)
        for id in reader.importedReadIds + reader.computedReadIds {
            guard let stored = held[id] else { continue }
            if keys.contains(where: { stored.contains($0) }) { return true }
        }
        return days.contains {
            MetricResolver.dailyColumn(key: metric.key, day: $0, restInputs: RestTraitLookup.empty.inputs(forDay: $0.day)) != nil
        }
    }
}
