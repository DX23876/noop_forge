// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-endurance-strings.md until the catalogue has them)
import Foundation
import StrandTraining
import WhoopStore

// HeatBook.swift: the heat form out of the stored sessions, for both phones.
//
// Fetches nothing. The caller passes the weather it has; what is missing comes back as rounded places and hours, and
// whether it may be asked for is the caller's question to the wearer.
//
// Analysis migration required: no. Computed when shown; the answers are the wearer's input (`raceRecord`, heatAnswer).

public enum HeatBook {
    /// Further back nothing counts any more: a full form has fallen below a quarter.
    public static let days = 56
    /// Sessions the wearer is asked about are at most this old, and long enough to make a heat day.
    static let askDays = 14
    /// Asked about at once, newest first; the next one comes up when one is answered.
    static let askAtOnce = 2
    /// Below this load outside, no question: the mark from which a session's pulse is read against the heat, too.
    static let warmLoad = 18.0
    /// Sports done long enough at a steady effort to get used to heat by. A lifting session is never asked about: rests
    /// between sets, mostly indoors, and one question per gym day would bury the page.
    static let asked: Set<PlannedDay.Family> = [.running, .cycling, .rowing, .hiking, .walking]

    public struct Row: Codable, Equatable, Sendable {
        /// `RouteDigests.id` of the workout.
        public var id: String
        public var deviceId: String
        public var startTs: Int
        public var sport: String
        public var heat: SessionHeat
        public var heatClass: HeatClass?
    }

    public struct Question: Codable, Equatable, Sendable {
        public var deviceId: String
        public var startTs: Int
        public var sport: String
        public var day: String
    }

    public struct Page: Codable, Equatable, Sendable {
        public var state: HeatForm.State
        /// The sessions that could be read, newest first.
        public var sessions: [Row]
        /// Weather still missing, each place and hour once, newest first. The form counts these sessions as without heat.
        public var needs: [HeatNeed]
        /// Sessions without a place, newest first, at most `askAtOnce`: "Was it hot?"
        public var questions: [Question]
        public var pulse: [HeatForm.PulseChange]
    }

    struct Answer: Codable { var hot: Bool }

    /// The wearer's word for a session; nil takes it back.
    public static func answer(_ hot: Bool?, for key: WorkoutKey, store: WhoopStore, now: Int) async throws {
        let id = RouteDigests.id(key)
        // An answer given before the sport was corrected is this one's.
        for r in try await store.raceRecords(.heatAnswer) where r.id != id && session(r.id) == session(id) { try await store.deleteRaceRecord(.heatAnswer, id: r.id) }
        if let hot { try await RaceLibrary.write(.heatAnswer, id: id, Answer(hot: hot), store: store, now: now) }
        else { try await store.deleteRaceRecord(.heatAnswer, id: id) }
    }

    /// The device and the start of a workout's id, without its sport: that is the wearer's to correct, and it stays the
    /// session they answered for.
    private static func session(_ id: String) -> String { id.lastIndex(of: "|").map { String(id[..<$0]) } ?? id }

    public static func page(store: WhoopStore, weather: [HeatHour], now: Int, timeZone: TimeZone) async throws -> Page {
        let today = WallClock.reading(now, timeZone: timeZone).day, from = now - (days + 1) * 86_400
        var answers: [String: Bool] = [:]
        for r in try await store.raceRecords(.heatAnswer) { if let a: Answer = RaceLibrary.read(r) { answers[session(r.id)] = a.hot } }
        let routes = try await RouteDigests.sessions(store: store, tracks: true, from: from, timeZone: timeZone)
        var byKey: [WorkoutKey: RouteDigests.Session] = [:]
        for r in routes { for k in r.keys { byKey[k] = r } }

        let places = routes.compactMap { r in r.track?.fixes.first.map { (ts: r.startTs, lat: $0.lat, lon: $0.lon) } }
        let trainingPlace = places.isEmpty ? await RaceWeatherKeeper.saved(WeatherWish.trainingId, store: store)?.wish : nil

        var rows: [Row] = [], needs = Set<HeatNeed>(), questions: [Question] = [], efforts: [HeatForm.Effort] = []
        for group in SessionMeasures.group(await SessionMeasures.rows(store: store, from: from, to: now)) {
            let key = group[0].key, row = group[0].row, day = WallClock.reading(row.startTs, timeZone: timeZone).day
            let answer = group.lazy.compactMap { answers[session(RouteDigests.id($0.key))] }.first
            let route = group.lazy.compactMap { byKey[$0.key]?.track }.first
            switch HeatForm.session(day: day, startTs: row.startTs, endTs: row.endTs, spots: spots(route, startTs: row.startTs), weather: weather, answer: answer) {
            case .heat(let h):
                rows.append(Row(id: RouteDigests.id(key), deviceId: key.deviceId, startTs: key.startTs, sport: key.sport, heat: h, heatClass: h.heatClass))
                if let load = h.load, load > warmLoad, let e = await effort(group, load: load, day: day, store: store) { efforts.append(e) }
            case .needs(let n): needs.formUnion(n)
            case .askWearer:
                let old = StudioDay.days(from: day, to: today) ?? 0
                if old < askDays, asked.contains(SessionMeasures.family(row)), Double(row.endTs - row.startTs) / 60 >= HeatForm.dayMinutes {
                    // Without a way of its own the session was most likely where the wearer trained around that time.
                    let near = places.min { abs($0.ts - row.startTs) < abs($1.ts - row.startTs) }
                    let place = near.map { HeatForm.Spot(ts: Double(row.startTs), lat: $0.lat, lon: $0.lon) }
                        ?? trainingPlace.map { HeatForm.Spot(ts: Double(row.startTs), lat: $0.lat, lon: $0.lon) }
                    switch place.map({ HeatForm.session(day: day, startTs: row.startTs, endTs: row.endTs, spots: [$0], weather: weather) }) {
                    case .heat(let h)? where (h.peak ?? 0) < warmLoad: continue
                    case .needs(let n)?:
                        if coldSeason(day, lat: place?.lat, timeZone: timeZone) { continue }
                        needs.formUnion(n)
                    case nil: if coldSeason(day, lat: nil, timeZone: timeZone) { continue }
                    default: break
                    }
                    questions.append(Question(deviceId: key.deviceId, startTs: key.startTs, sport: key.sport, day: day))
                }
            }
        }
        return Page(state: HeatForm.state(rows.map(\.heat), today: today, days: days), sessions: rows.sorted { $0.startTs > $1.startTs },
                    needs: needs.sorted { ($1.ts, $0.lat, $0.lon) < ($0.ts, $1.lat, $1.lon) }, questions: Array(questions.sorted { $0.startTs > $1.startTs }.prefix(askAtOnce)),
                    pulse: [PlannedDay.Family.running, .cycling].compactMap { HeatForm.pulse(efforts, family: $0, today: today) })
    }

    /// Whether it is the cold half of the year there: nobody is asked whether a run in January was hot. November to March north of
    /// the subtropics, May to September south of them (assumption). Without a place the clock says it: where summer time exists, the
    /// half of the year without it is the cold one. False where neither tells.
    static func coldSeason(_ day: String, lat: Double?, timeZone: TimeZone) -> Bool {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return false }
        let north: Bool
        if let lat {
            guard abs(lat) >= 30 else { return false }
            north = lat > 0
        } else {
            let calendar = Calendar(identifier: .gregorian)
            guard let january = calendar.date(from: DateComponents(timeZone: timeZone, year: parts[0], month: 1, day: 15)),
                  let july = calendar.date(from: DateComponents(timeZone: timeZone, year: parts[0], month: 7, day: 15)) else { return false }
            let winter = timeZone.secondsFromGMT(for: january), summer = timeZone.secondsFromGMT(for: july)
            guard winter != summer else { return false }
            north = summer > winter
        }
        return north ? !(4...10).contains(parts[1]) : (5...9).contains(parts[1])
    }

    /// The places of a session, one for each stretch of the way in which the rounded place stays the same.
    static func spots(_ track: RouteTrack?, startTs: Int) -> [HeatForm.Spot] {
        guard let track, let first = track.fixes.first else { return [] }
        guard track.isTimed else { return [HeatForm.Spot(ts: Double(startTs), lat: first.lat, lon: first.lon)] }
        var out: [HeatForm.Spot] = []
        for (f, t) in zip(track.fixes, track.times)
        where out.last.map({ OpenMeteo.rounded($0.lat) != OpenMeteo.rounded(f.lat) || OpenMeteo.rounded($0.lon) != OpenMeteo.rounded(f.lon) }) ?? true {
            out.append(HeatForm.Spot(ts: t, lat: f.lat, lon: f.lon))
        }
        return out
    }

    /// Pace on foot from the row, power on the bike from the meter; speed on the bike says too little.
    private static func effort(_ group: [SessionMeasures.Stored], load: Double, day: String, store: WhoopStore) async -> HeatForm.Effort? {
        let family = SessionMeasures.family(group[0].row)
        guard let hr = group.lazy.compactMap(\.row.avgHr).first, group[0].row.endTs - group[0].row.startTs >= 1_200 else { return nil }
        var output: Double?
        if family == .running {
            output = group.lazy.compactMap { c -> Double? in
                guard let m = c.row.distanceM, m > 0 else { return nil }
                return m / (c.row.durationS.flatMap { $0 > 0 ? $0 : nil } ?? Double(c.row.endTs - c.row.startTs))
            }.first
        } else if family == .cycling {
            for c in group where output == nil {
                let power = ((try? await store.sessionSeries(for: c.key, kinds: [.power])) ?? []).max { $0.grid.measuredSeconds < $1.grid.measuredSeconds }
                output = power.flatMap { p in
                    let v = p.grid.values.compactMap { $0 }
                    return v.count >= 1_200 ? v.reduce(0, +) / Double(v.count) : nil
                }
            }
        }
        return output.map { HeatForm.Effort(id: RouteDigests.id(group[0].key), day: day, family: family, load: load, output: $0, heartRate: Double(hr)) }
    }

    /// The advice for this hour where the wearer trains, from the forecast the app already has for today's session; nil without one.
    public static func now(_ state: HeatForm.State, store: WhoopStore, now: Int, timeZone: TimeZone) async -> HeatForm.Advice? {
        let clock = WallClock.reading(now, timeZone: timeZone)
        guard let saved = await RaceWeatherKeeper.saved(WeatherWish.trainingId, store: store), saved.kind == .forecast, saved.wish.day == clock.day,
              let hour = saved.answers.first?.hours.first(where: { $0.day == clock.day && $0.hour == clock.minute / 60 }) else { return nil }
        return advice(hour.conditions, lat: saved.wish.lat, lon: saved.wish.lon, now: now, usedToHeat: state.usedToHeat)?.advice
    }

    /// Whether the wearer is used to heat today, for readings that take heat out (`RunningBook.fitness`).
    public static func usedToHeat(store: WhoopStore, weather: [HeatHour], now: Int, timeZone: TimeZone) async -> Bool {
        guard !weather.isEmpty else { return false }
        return (try? await page(store: store, weather: weather, now: now, timeZone: timeZone))?.state.usedToHeat ?? false
    }

    /// The advice for training now at a place.
    public static func advice(_ c: RaceConditions, lat: Double, lon: Double, now: Int, usedToHeat: Bool) -> (load: Double, advice: HeatForm.Advice)? {
        HeatLoad.outdoor(c, sunHeightDeg: Daylight.sunHeightDeg(lat: lat, lon: lon, ts: Double(now)))
            .map { ($0, HeatForm.advice(load: $0, usedToHeat: usedToHeat)) }
    }
}

extension RaceSources {
    /// Fills "I have trained in the heat" from the heat form, unless the wearer has answered. Everything that reads the
    /// goal afterwards, the switch on the page and the pacing, sees one value.
    public mutating func suggestHeat(_ state: HeatForm.State) {
        var setup = goal.race ?? RaceSetup()
        setup.suggestHeat(state.usedToHeat)
        goal.race = setup
    }
}

/// The words of the heat form.
public enum HeatText {
    public static func title(_ p: HeatForm.Phase) -> CatalogPhrase {
        switch p {
        case .none: return CatalogPhrase("heat.phase.none", "Not used to heat")
        case .building: return CatalogPhrase("heat.phase.building", "Getting used to heat")
        case .used: return CatalogPhrase("heat.phase.used", "Used to heat")
        case .fading: return CatalogPhrase("heat.phase.fading", "Used to heat, fading")
        }
    }
    /// `advice` is the one for this hour. While it says not to train outside, nothing counts the days still wanted: a figure to
    /// reach would read as an invitation.
    public static func line(_ s: HeatForm.State, advice: HeatForm.Advice = .none) -> CatalogPhrase? {
        switch s.phase {
        case .none: return CatalogPhrase("heat.line.none", "No hot sessions in the last weeks.")
        case .building:
            if advice == .against { return nil }
            return s.daysToGo == 1 ? CatalogPhrase("heat.toGo.one", "About one more day with an hour in the heat.")
                : CatalogPhrase("heat.toGo", "About %lld more days with an hour in the heat, one after the other.", [.int(s.daysToGo)])
        case .used: return CatalogPhrase("heat.line.used", "You have trained in the heat often enough lately.")
        case .fading: return CatalogPhrase("heat.line.fading", "Your last day in the heat was %lld days ago. Without heat it fades within a few weeks.", [.int(s.daysSinceHeat ?? 0)])
        }
    }
    public static func days(_ n: Int) -> CatalogPhrase {
        n == 1 ? CatalogPhrase("heat.days.one", "1 heat day in the last 14 days") : CatalogPhrase("heat.days", "%lld heat days in the last 14 days", [.int(n)])
    }
    public static let method = CatalogPhrase("heat.method", "Counted from your sessions and the weather, not measured in your body. A heat day has about an hour in the heat.")
    /// Takes the wearer's answer in the race form back, in favour of the sessions.
    public static let takeSuggestion = CatalogPhrase("heat.takeSuggestion", "Take it from my sessions")
    /// Always under the state: this counts, it does not ask for anything.
    public static let safety = CatalogPhrase("heat.safety", "This counts what you did. It is no reason to look for heat. On very hot days go early, go shorter or leave it out.")
    public static let sunEstimated = CatalogPhrase("heat.sunEstimated", "The sun is estimated for a clear sky.")
    public static let ask = CatalogPhrase("heat.ask", "Was it hot during this session?")
    public static func missing(_ n: Int) -> CatalogPhrase? {
        n > 0 ? CatalogPhrase("heat.missing", "The weather of %lld hours is missing. These sessions do not count yet.", [.int(n)]) : nil
    }
    public static let suggestion = CatalogPhrase("heat.suggestion", "Suggested from your sessions. You can change it.")

    public static func advice(_ a: HeatForm.Advice) -> CatalogPhrase? {
        switch a {
        case .none: return nil
        case .care: return CatalogPhrase("heat.advice.care", "Warm enough to slow you down. Go easier or shorter, drink, and stay in the shade where you can.")
        case .against: return CatalogPhrase("heat.advice.against", "Extreme heat. Do not train outside now, even if you are used to heat. Heat stroke can kill.")
        }
    }
    public static func pulse(_ p: HeatForm.PulseChange) -> CatalogPhrase {
        let n = CatalogPhrase.Argument.int(Int(abs(p.beats).rounded())), bike = p.family == .cycling
        switch p.direction {
        case .lower:
            return bike ? CatalogPhrase("heat.pulse.lower.ride", "At the same power and warmth your heart beats %lld times a minute less than before.", [n])
                : CatalogPhrase("heat.pulse.lower.run", "At the same pace and warmth your heart beats %lld times a minute less than before.", [n])
        case .higher:
            return bike ? CatalogPhrase("heat.pulse.higher.ride", "At the same power and warmth your heart beats %lld times a minute more than before.", [n])
                : CatalogPhrase("heat.pulse.higher.run", "At the same pace and warmth your heart beats %lld times a minute more than before.", [n])
        case .same:
            return bike ? CatalogPhrase("heat.pulse.same.ride", "At the same power and warmth your heart rate is as before.")
                : CatalogPhrase("heat.pulse.same.run", "At the same pace and warmth your heart rate is as before.")
        }
    }
    /// Always beside a changed pulse.
    public static func pulseReason(_ d: HeatForm.PulseChange.Direction) -> CatalogPhrase? {
        switch d {
        case .lower: return CatalogPhrase("heat.pulse.reason.lower", "That can come from getting used to heat, and just as well from better fitness.")
        case .higher: return CatalogPhrase("heat.pulse.reason.higher", "That can come from tiredness, little sleep or too little to drink.")
        case .same: return nil
        }
    }
}
