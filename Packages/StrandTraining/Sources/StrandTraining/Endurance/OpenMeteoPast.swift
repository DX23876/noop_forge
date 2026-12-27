import Foundation

// MARK: - The weather of hours that were, from Open-Meteo
//
// Requests and answers only; the app fetches, and only after the wearer's yes (`PastWeather`). A request names a place rounded to
// about 10 km and days, never a time of day and nothing about the wearer. Sunlight and cloud are asked for too: without them the sun
// counts as a clear sky.
//
// Analysis migration required: no

extension OpenMeteo {
    /// One address, with the hours its answer is read for.
    public struct PastRequest: Codable, Equatable, Sendable {
        public var url: URL
        public var hours: [HeatNeed]
    }

    static let pastHourly = hourly + ["shortwave_radiation", "cloud_cover"]
    /// The forecast keeps about the last three months; what is older is in the archive, which lags some days behind.
    static let recentDays = 60
    /// Days close together at one place are asked for at once, a month at most.
    static let joinDays = 3, spanDays = 31

    /// The fewest addresses that answer `needs`, the newest days first.
    public static func past(_ needs: [HeatNeed], now: Int) -> [PastRequest] {
        func day(_ ts: Int) -> Int { Int((Double(ts) / 86_400).rounded(.down)) }
        struct Place: Hashable { var lat: Double, lon: Double }
        let valid = Set(needs).filter { $0.ts <= now && abs($0.lat) <= 90 && abs($0.lon) <= 180 }
        var out: [PastRequest] = []
        for (place, list) in Dictionary(grouping: valid, by: { Place(lat: rounded($0.lat), lon: rounded($0.lon)) }) {
            var open: [HeatNeed] = []
            func close() {
                guard let first = open.first, let last = open.last else { return }
                let from = day(first.ts), to = day(last.ts)
                let host = day(now) - from <= recentDays ? forecastHost : archiveHost
                if let url = address(host, lat: place.lat, lon: place.lon, hourly: pastHourly, timeZone: "GMT",
                                     from: StudioDay.add("1970-01-01", from), to: StudioDay.add("1970-01-01", to)) { out.append(PastRequest(url: url, hours: open)) }
                open = []
            }
            for n in list.sorted(by: { $0.ts < $1.ts }) {
                if let first = open.first, let last = open.last, day(n.ts) - day(last.ts) > joinDays || day(n.ts) - day(first.ts) >= spanDays { close() }
                open.append(n)
            }
            close()
        }
        return out.sorted { ($0.hours.last?.ts ?? 0, $0.url.absoluteString) > ($1.hours.last?.ts ?? 0, $1.url.absoluteString) }
    }

    /// The hours of an answer that were wanted, and no other.
    public static func pastHours(_ data: Data, for request: PastRequest) throws -> [HeatHour] {
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { throw Failure.unreadable }
        if r.error == true { throw Failure.refused(r.reason ?? "") }
        guard let h = r.hourly else { throw Failure.unreadable }
        let wanted = Dictionary(request.hours.map { ($0.ts, $0) }) { a, _ in a }
        return h.time.enumerated().compactMap { i, stamp in
            guard let t = value(h.temperature_2m, i), stamp.count >= 13, let hour = Int(stamp.dropFirst(11).prefix(2)), (0...23).contains(hour),
                  let days = StudioDay.days(from: "1970-01-01", to: String(stamp.prefix(10))),
                  let need = wanted[days * 86_400 + hour * 3_600 - (r.utc_offset_seconds ?? 0)] else { return nil }
            return HeatHour(lat: need.lat, lon: need.lon, ts: need.ts, conditions: RaceConditions(
                temperatureC: t, dewPointC: value(h.dew_point_2m, i) ?? t - 11, windMps: value(h.wind_speed_10m, i) ?? 0, windFromDeg: value(h.wind_direction_10m, i),
                rainMm: value(h.precipitation, i) ?? 0, radiationWm2: value(h.shortwave_radiation, i), cloud: value(h.cloud_cover, i).map { min(1, max(0, $0 / 100)) }))
        }
    }
}
