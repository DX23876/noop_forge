import Foundation

// MARK: - A way at a time of day: light, weather and wind along it
//
// Rests on the time of `RoutePacing`, so breaks are not in it here either. The wind is only said when the forecast names its direction and it is
// strong enough to be felt.
//
// Analysis migration required: no. Computed when shown.

public enum RouteOutlook {

    // MARK: Light

    public enum Light: Equatable, Sendable {
        /// Light all the way; sunset comes this many minutes after the end.
        case light(sunset: Double, spare: Double)
        /// The sun sets on the way, this many minutes before the end.
        case setsOnTheWay(sunset: Double, dark: Double)
        /// It starts in the dark and the sun rises on the way.
        case risesOnTheWay(sunrise: Double)
        case dark
        /// The sun does not set that day.
        case alwaysLight
    }

    /// `startMinute` after local midnight. The sun's times are those of the starting day.
    public static func light(startMinute: Double, seconds: Double, sun: Daylight.Sun) -> Light {
        switch sun {
        case .alwaysUp: return .alwaysLight
        case .alwaysDown: return .dark
        case let .rises(sunrise, sunset):
            let end = startMinute + max(0, seconds) / 60
            if Daylight.isDark(minute: startMinute, sun: sun) {
                // The next sunrise after the start.
                let next = [sunrise - 1_440, sunrise, sunrise + 1_440].first { $0 > startMinute }
                return next.map { $0 < end ? .risesOnTheWay(sunrise: $0) : .dark } ?? .dark
            }
            let next = [sunset - 1_440, sunset, sunset + 1_440].first { $0 > startMinute } ?? sunset
            return next < end ? .setsOnTheWay(sunset: next, dark: end - next) : .light(sunset: next, spare: next - end)
        }
    }

    // MARK: Weather

    public enum Help: String, Codable, CaseIterable, Sendable { case against, behind, across }

    public struct Wind: Equatable, Sendable {
        /// Mean on the way, as weather services give it.
        public var mps: Double
        public var out: Help
        /// nil when the way does not come back.
        public var back: Help?
    }

    public struct Sky: Equatable, Sendable {
        public var lowC: Double, highC: Double
        public var rainMm: Double
        public var heat: HeatClass
        public var wind: Wind?
    }

    /// A gentle breeze (Beaufort 3) starts at 3.4 m/s; below it hardly anybody feels where the wind comes from.
    static let feltWind = 3.4
    /// Mean share of the wind along the way from which it counts as against or behind (assumption).
    static let along = 0.35

    /// `hours` begin at the full hour before the start, `lateS` seconds earlier. nil without an hour or a way.
    public static func sky(_ course: CourseRoute, pacing: RoutePacing, weather: RaceWeather, lateS: Double) -> Sky? {
        let s = course.samples
        guard s.count > 1, let total = pacing.seconds else { return nil }
        let scale = pacing.meters / max(1, course.lengthM)
        let turn = turn(course)
        var temperatures: [Double] = [], speeds = 0.0, directed = true, worst = HeatClass.cool, worstLoad = -Double.infinity
        var part: [(sum: Double, wind: Double)] = [(0, 0), (0, 0)]
        for (i, p) in s.enumerated() {
            guard let c = weather.at(seconds: lateS + (pacing.seconds(at: p.distanceM * scale) ?? 0)) else { return nil }
            temperatures.append(c.temperatureC); speeds += c.windMps
            if c.heatLoad > worstLoad { worstLoad = c.heatLoad; worst = HeatClass.of(c) }
            guard let from = c.windFromDeg else { directed = false; continue }
            let k = i <= (turn ?? s.count) ? 0 : 1
            part[k].sum += c.windMps * cos((from - p.bearingDeg) * .pi / 180); part[k].wind += c.windMps
        }
        guard let low = temperatures.min(), let high = temperatures.max() else { return nil }
        // Rain counts by the hour, as far as the way touches it.
        let firstHour = Int(lateS / 3_600), lastHour = Int((lateS + total) / 3_600)
        let rain = (firstHour...max(firstHour, lastHour)).reduce(0.0) { sum, h in sum + (h < weather.hours.count ? weather.hours[h].rainMm : 0) }
        let mean = speeds / Double(s.count)
        func help(_ k: Int) -> Help {
            let share = part[k].wind > 0 ? part[k].sum / part[k].wind : 0
            return share > along ? .against : (share < -along ? .behind : .across)
        }
        let wind = directed && mean >= feltWind ? Wind(mps: mean, out: help(0), back: turn == nil ? nil : help(1)) : nil
        return Sky(lowC: low, highC: high, rainMm: rain, heat: worst, wind: wind)
    }

    /// The sample furthest from the start when the way comes back from there; nil for one that ends somewhere else.
    static func turn(_ course: CourseRoute) -> Int? {
        let s = course.samples
        guard s.count > 2 else { return nil }
        let start = RouteFix(lat: s[0].lat, lon: s[0].lon)
        let away = s.map { RouteMatch.distance(start, RouteFix(lat: $0.lat, lon: $0.lon)) }
        guard let i = away.indices.max(by: { away[$0] < away[$1] }), i > 0, i < s.count - 1, away[s.count - 1] < away[i] / 2 else { return nil }
        return i
    }
}
