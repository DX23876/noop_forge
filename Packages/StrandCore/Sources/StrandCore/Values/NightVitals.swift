import Foundation
import StrandAnalytics
import WhoopStore

// NightVitals.swift: heart rate variability, resting heart rate, breathing and blood oxygen of each night.
//
// The one answer to "which value does a night have, and which night does a tile show". Today's tile, the Health
// tile, the trend line and the measure's own page all read it, on both phones. Before 2026-12-27 a tile took its
// figure from the daily rows, its line from the measure series and its page a third mix of both, so a blood
// oxygen the strap itself had measured stood on the page while the tile said "No data yet".
//
// Analysis migration required: no. A readout of stored values.

public enum NightVitals {
    /// Where a night's value comes from, strongest first: `merged` takes the first of them that has the day.
    public enum Origin: String, Codable, CaseIterable, Sendable {
        /// A strap's own export.
        case imported
        /// Worked out here from the strap's night.
        case computed
        /// Apple Health or Health Connect.
        case health
        /// Another band's own export.
        case band
        /// Blood oxygen as the strap measured it during sleep, kept beside the daily row.
        case strapOxygen
    }

    public struct Point: Equatable, Sendable {
        public let day: String
        public let value: Double
        public let origin: Origin
        public init(day: String, value: Double, origin: Origin) {
            self.day = day; self.value = value; self.origin = origin
        }
    }

    /// The band whose export keeps these measures as series of their own (`XiaomiImporter`).
    public static let bandSource = "xiaomi-band"

    /// The catalogue keys answered here. Skin temperature is a night's reading too, but it has two scales and its own
    /// rule for them (`SkinTempDisplay`).
    public static let keys: [String] = ["hrv", "rhr", "resp_rate", "spo2"]

    /// The daily row's figure for one of `keys`.
    public static func column(_ key: String, _ row: DailyMetric) -> Double? {
        switch key {
        case "hrv": return row.avgHrv
        case "rhr": return row.restingHr.map(Double.init)
        case "resp_rate": return row.respRateBpm
        case "spo2": return row.spo2Pct
        default: return nil
        }
    }

    /// One value a day, oldest first: the first lane that has the day gives it. A figure that is not a number, or not
    /// above zero, is no reading.
    public static func merged(_ lanes: [(origin: Origin, values: [(day: String, value: Double)])]) -> [Point] {
        var byDay: [String: Point] = [:]
        for lane in lanes {
            for v in lane.values where byDay[v.day] == nil && v.value.isFinite && v.value > 0 {
                byDay[v.day] = Point(day: v.day, value: v.value, origin: lane.origin)
            }
        }
        return byDay.values.sorted { $0.day < $1.day }
    }

    /// The night a tile shows: the newest one, while it may still stand for "now" (`Baselines.vitalCarryDays`).
    /// Newest night first and source second, so an older imported figure never hides what the strap measured last
    /// night.
    public static func current(_ points: [Point], todayKey: String) -> Point? {
        Baselines.freshestCarried(points.map { (day: $0.day, value: $0) }, todayKey: todayKey)?.value
    }
}

extension StoreReader {
    /// Every night's value of `key` (`NightVitals.keys`) between two day keys, oldest first; empty for any other key.
    public func nightVital(key: String, from: String, to: String) async -> [NightVitals.Point] {
        await nightVitals(keys: [key], from: from, to: to)[key] ?? []
    }

    /// The same for several vitals in one read of the daily rows.
    public func nightVitals(keys: [String] = NightVitals.keys, from: String, to: String) async -> [String: [NightVitals.Point]] {
        let wanted = keys.filter(NightVitals.keys.contains)
        guard !wanted.isEmpty else { return [:] }
        return await WhoopStore.sharingReads { await readNightVitals(wanted, from: from, to: to) }
    }

    private func readNightVitals(_ keys: [String], from: String, to: String) async -> [String: [NightVitals.Point]] {
        let health = [MetricResolver.appleHealthSource, MetricResolver.healthConnectSource]
        // The daily rows first: they are what every score was worked out from.
        var rows: [(origin: NightVitals.Origin, rows: [DailyMetric])] = [
            (.imported, await unionDailyMetrics(from: from, to: to)),
            (.computed, await unionComputedDailyMetrics(from: from, to: to)),
        ]
        for source in health {
            rows.append((.health, (try? await store.dailyMetrics(deviceId: source, from: from, to: to)) ?? []))
        }
        // Then a night only the measure series holds.
        let series = keys + (keys.contains("spo2") ? ["spo2_candidate"] : [])
        let ids = importedReadIds + computedReadIds + health + [NightVitals.bandSource]
        let stored = (try? await store.metricSeries(deviceIds: ids, keys: series, from: from, to: to)) ?? [:]
        func points(_ id: String, _ key: String) -> [(day: String, value: Double)] {
            (stored[id] ?? []).filter { $0.key == key }.map { ($0.day, $0.value) }
        }
        var out: [String: [NightVitals.Point]] = [:]
        for key in keys {
            var lanes: [(origin: NightVitals.Origin, values: [(day: String, value: Double)])] = rows.map { lane in
                (lane.origin, lane.rows.compactMap { row in NightVitals.column(key, row).map { (row.day, $0) } })
            }
            for id in importedReadIds { lanes.append((.imported, points(id, key))) }
            for id in computedReadIds { lanes.append((.computed, points(id, key))) }
            if key == "spo2" {
                // Apple's own heart-rate-variability series is another measure than the rows' (`HealthKitBridge`), so
                // only the saturation is taken from the health stores' series.
                for id in health { lanes.append((.health, points(id, key))) }
                for id in computedReadIds + importedReadIds { lanes.append((.strapOxygen, points(id, "spo2_candidate"))) }
            }
            lanes.append((.band, points(NightVitals.bandSource, key)))
            out[key] = NightVitals.merged(lanes)
        }
        return out
    }
}
