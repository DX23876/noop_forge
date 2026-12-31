import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// WayOutlook.swift: what waits on a way at the time somebody wants to go: when they are back, light, weather, wind, what it asks of them, and what
// to take. A part nothing is known about is nil and the page leaves its line out.
//
// Nothing is asked online for this. The weather is the answer the app keeps for today's training (`WeatherWish.trainingId`), used only when it is
// fresh and from the place the way starts at.
//
// Analysis migration required: no. Computed when shown.

public struct WayOutlook: Equatable, Sendable {
    /// What sessions of the sport and about this length came to.
    public struct Alike: Equatable, Sendable {
        public var sessions: Int
        /// Stored scale, 0 to 100.
        public var low: Double, high: Double
        /// Middle of their mean pulses; nil when fewer than three have one.
        public var pulse: Double?
    }
    public struct Battery: Equatable, Sendable { public var points: Double, now: Double }
    public struct Fuel: Equatable, Sendable {
        public var drinkMlPerHour: ClosedRange<Int>
        public var carbsPerHour: ClosedRange<Int>?
        /// Drink for the whole way at the middle of the range.
        public var drinkMl: Int
    }

    public var day: String
    public var isTomorrow: Bool
    /// Minutes after midnight of `day`; the end can lie past 1440.
    public var startMinute: Int, endMinute: Int
    public var comesBack: Bool
    public var light: RouteOutlook.Light?
    public var sky: RouteOutlook.Sky?
    public var alike: Alike?
    public var battery: Battery?
    public var fuel: Fuel?

    /// What the host knows about the wearer. `battery` is today's reading.
    public struct Wearer: Sendable {
        public var weightKg: Double?, heightCm: Double?
        public var maxHR: Double
        public var sex: String
        public var safety: EnduranceSafety
        public var battery: EnergyBattery.Reading?
        public init(weightKg: Double?, heightCm: Double?, maxHR: Double, sex: String, safety: EnduranceSafety, battery: EnergyBattery.Reading?) {
            self.weightKg = weightKg; self.heightCm = heightCm; self.maxHR = maxHR; self.sex = sex; self.safety = safety; self.battery = battery
        }
    }

    /// The next quarter of an hour, at least five minutes ahead.
    public static func nextStart(now: Int, timeZone: TimeZone) -> Int {
        let minute = WallClock.reading(now, timeZone: timeZone).minute + 5
        return ((minute + 14) / 15 * 15) % 1_440
    }

    /// The day a time of day stands for: today while it is still ahead, else tomorrow.
    static func day(_ startMinute: Int, now: Int, timeZone: TimeZone) -> (day: String, isTomorrow: Bool) {
        let clock = WallClock.reading(now, timeZone: timeZone)
        return startMinute >= clock.minute ? (clock.day, false) : (WallClock.shift(clock.day, by: 1), true)
    }

    // MARK: Limits

    static let alikeDays = 180, mostAlike = 12, leastAlike = 3
    /// How far from the way's own time a session may lie and still says something about it (assumption).
    static let alikeShare = 0.75...1.33
    /// A forecast older than this is not shown.
    static let freshS = 12 * 3_600
    /// The kept place is rounded to a tenth of a degree. Its square and what lies half a step around it count as there.
    static let placeReach = 0.1

    /// nil without a pace: then nobody can say when it ends.
    public static func read(_ way: WayPace.Read, startMinute: Int, wearer: Wearer, reader: StoreReader, now: Int, timeZone: TimeZone) async -> WayOutlook? {
        guard let seconds = way.pacing.seconds, let first = way.profile.first else { return nil }
        let start = min(1_439, max(0, startMinute)), when = day(start, now: now, timeZone: timeZone)
        let course = try? CourseRoute.build(way.profile)
        var out = WayOutlook(day: when.day, isTomorrow: when.isTomorrow, startMinute: start, endMinute: start + Int((seconds / 60).rounded()),
                             comesBack: way.profile.last.map { RouteMatch.distance(RouteFix(lat: first.lat, lon: first.lon), RouteFix(lat: $0.lat, lon: $0.lon)) < 300 } ?? false)
        let offset = Daylight.utcOffset(day: when.day, lon: first.lon, zone: nil, phone: timeZone)
        if let sun = Daylight.sun(lat: first.lat, lon: first.lon, day: when.day, utcOffsetSeconds: offset) {
            out.light = RouteOutlook.light(startMinute: Double(start), seconds: seconds, sun: sun)
        }
        if let course, let weather = await weather(lat: first.lat, lon: first.lon, day: when.day, startMinute: start, store: reader.store, now: now) {
            out.sky = RouteOutlook.sky(course, pacing: way.pacing, weather: weather, lateS: Double(start % 60) * 60)
        }
        let past = await SessionMeasures.rows(store: reader.store, from: now - alikeDays * 86_400, to: now)
        out.alike = alike(SessionMeasures.group(past), family: way.family, seconds: seconds)
        // Said for today only: tomorrow's battery is not known.
        if !when.isTomorrow, let battery = wearer.battery, let pulse = out.alike?.pulse {
            let rest = await restingHR(reader, day: when.day)
            if let points = EnergyBattery.cost(minutes: seconds / 60, meanPulse: pulse, restingHR: rest, maxHR: wearer.maxHR, sex: wearer.sex, after: battery), points >= 1 {
                out.battery = Battery(points: points, now: battery.now)
            }
        }
        if let weight = wearer.weightKg, seconds >= 3_600 {
            let sweat = await RaceLibrary.sweatTests(reader.store).first.flatMap { try? $0.test.result() }
            out.fuel = fuel(seconds: seconds, family: way.family, weightKg: weight, heightCm: wearer.heightCm, safety: wearer.safety, heat: out.sky?.heat,
                            sweatLitresPerHour: sweat?.litresPerHour)
        }
        return out
    }

    // MARK: Parts

    static func alike(_ groups: [[SessionMeasures.Stored]], family: PlannedDay.Family, seconds: Double) -> Alike? {
        let near = groups.compactMap { group -> (start: Int, strain: Double, pulse: Double?)? in
            guard let row = group.first?.row, SessionMeasures.family(row) == family, let strain = group.lazy.compactMap(\.row.strain).first else { return nil }
            let long = row.durationS.flatMap { $0 > 0 ? $0 : nil } ?? Double(row.endTs - row.startTs)
            guard alikeShare.contains(long / seconds) else { return nil }
            return (row.startTs, strain, group.lazy.compactMap(\.row.avgHr).first.map(Double.init))
        }.sorted { $0.start > $1.start }.prefix(mostAlike)
        guard near.count >= leastAlike else { return nil }
        let strains = near.map(\.strain).sorted(), pulses = near.compactMap(\.pulse).sorted()
        // The middle half of them once there are enough, so one odd day does not stretch the range.
        let cut = strains.count >= 6 ? strains.count / 4 : 0
        return Alike(sessions: near.count, low: strains[cut], high: strains[strains.count - 1 - cut], pulse: pulses.count >= leastAlike ? pulses[pulses.count / 2] : nil)
    }

    static func fuel(seconds: Double, family: PlannedDay.Family, weightKg: Double, heightCm: Double?, safety: EnduranceSafety, heat: HeatClass?, sweatLitresPerHour: Double?) -> Fuel? {
        // With a heart, metabolic or kidney disease a doctor says how much to drink.
        guard !safety.knownCondition else { return nil }
        let sport: CourseSport = family == .cycling ? .cycling : (family == .running ? .running : .trail)
        guard let plan = RaceFuel.plan(FuelInput(seconds: seconds, sport: sport, weightKg: weightKg, heightCm: heightCm, sweatLitresPerHour: sweatLitresPerHour,
                                                 heat: heat ?? .neutral, safety: safety)) else { return nil }
        // A walk burns mostly fat: food by the hour is meant for running and riding.
        let eats = plan.carbsPerHour.upperBound > 0 && (family == .running || family == .cycling)
        let middle = Double(plan.drinkMlPerHour.lowerBound + plan.drinkMlPerHour.upperBound) / 2
        return Fuel(drinkMlPerHour: plan.drinkMlPerHour, carbsPerHour: eats ? plan.carbsPerHour : nil, drinkMl: Int((middle * seconds / 3_600 / 100).rounded()) * 100)
    }

    static func weather(lat: Double, lon: Double, day: String, startMinute: Int, store: WhoopStore, now: Int) async -> RaceWeather? {
        guard let saved = await RaceWeatherKeeper.saved(WeatherWish.trainingId, store: store), saved.kind == .forecast, let at = saved.fetchedAt, now - at < freshS,
              abs(saved.wish.lat - lat) <= placeReach, abs(saved.wish.lon - lon) <= placeReach, let answer = saved.answers.first else { return nil }
        return RaceWeather.forecast(answer, raceDay: day, startMinute: startMinute)
    }

    private static func restingHR(_ reader: StoreReader, day: String) async -> Double {
        let from = WallClock.shift(day, by: -14)
        let rows = StoreReader.mergeDaily(imported: await reader.unionDailyMetrics(from: from, to: day), computed: await reader.unionComputedDailyMetrics(from: from, to: day),
                                          userEditedDays: [])
        return rows.sorted { $0.day < $1.day }.last { $0.restingHr != nil }?.restingHr.map(Double.init) ?? StrainScorer.defaultRestingHR
    }
}
