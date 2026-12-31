import Foundation
import StrandAnalytics
import StrandTraining
import WhoopStore

// RunningBook.swift: what the running features read from the store, for both phones: the runs a forecast may rest on, the
// steady stretches a year is compared by, and the usual step rate.
//
// Analysis migration required: no. Computed when shown, stored nowhere.

public enum RunningBook {
    // MARK: What recent runs show

    public struct Shown: Equatable, Sendable {
        public var stretches: [RunShown]
        /// The longest run of the window, metres.
        public var longestM: Double
        public static let none = Shown(stretches: [], longestM: 0)
    }

    /// The fastest 5 km and longer inside each recent run, and the whole run where none is known: a shorter run, one on a
    /// treadmill, one whose way has no times.
    public static func shown(store: WhoopStore, maxHeartRate: Double?, now: Int, timeZone: TimeZone) async -> Shown {
        let from = now - RunOutlook.weeks * 7 * 86_400
        let routes = (try? await RouteDigests.sessions(store: store, tracks: false, families: [.running], from: from, timeZone: timeZone)) ?? []
        var marks: [WorkoutKey: RouteDigests.Session] = [:]
        for r in routes { for k in r.keys { marks[k] = r } }
        let recordings = await AthleteModelPass.recordingTimelines(store: store, from: from)
        var out = Shown.none
        for group in SessionMeasures.group(await SessionMeasures.rows(store: store, from: from, to: now)) where SessionMeasures.family(group[0].row) == .running {
            let row = group[0].row, id = RouteDigests.id(group[0].key), day = WallClock.reading(row.startTs, timeZone: timeZone).day
            let meters = group.lazy.compactMap(\.row.distanceM).first { $0 > 0 } ?? 0
            let seconds = row.durationS.flatMap { $0 > 0 ? $0 : nil } ?? Double(row.endTs - row.startTs)
            let mean = group.lazy.compactMap(\.row.avgHr).first.map(Double.init)
            let timeline = group.lazy.compactMap { recordings[$0.key.startTs] }.first
            func hard(_ from: Double, _ length: Double, whole: Bool) -> Bool? {
                guard let maxHeartRate, maxHeartRate > 0 else { return nil }
                let bpm = timeline.flatMap { pulse($0, from: from, seconds: length) } ?? (whole ? mean : nil)
                return bpm.map { $0 / maxHeartRate >= RunShown.hardPulse }
            }
            let own = group.lazy.compactMap { marks[$0.key] }.first?.marks.filter { $0.distanceM >= 5_000 } ?? []
            for m in own {
                out.stretches.append(RunShown(sessionId: id, day: day, distanceM: m.distanceM, seconds: m.seconds,
                                              hard: hard(m.startTs, m.seconds, whole: m.distanceM >= meters * 0.8)))
            }
            // A watch without a route may be off by a tenth, a mistyped run by more: only a believable speed counts.
            if own.isEmpty, meters >= 1_500, seconds > 0, (1.0...6.0).contains(meters / seconds) {
                out.stretches.append(RunShown(sessionId: id, day: day, distanceM: meters, seconds: seconds, hard: hard(Double(row.startTs), Double(row.endTs - row.startTs), whole: true)))
            }
            if (1.0...6.0).contains(meters / max(1, seconds)) { out.longestM = max(out.longestM, meters) }
        }
        return out
    }

    /// Mean pulse of a recording between two moments, nil when it covers less than half of them.
    static func pulse(_ t: WorkoutRecordingTimeline, from: Double, seconds: Double) -> Double? {
        guard let start = t.startUnixSeconds, seconds > 0 else { return nil }
        // Readings count active seconds: what was paused before a moment is taken off.
        func active(_ ts: Double) -> Double {
            (t.pauses ?? []).reduce(ts - start) { $0 - max(0, min($1.endUnixSeconds ?? ts, ts) - min($1.startUnixSeconds, ts)) }
        }
        let a = active(from), b = active(from + seconds)
        let v = t.readings.filter { $0.seconds >= a && $0.seconds <= b }
        guard let first = v.first, let last = v.last, last.seconds - first.seconds >= (b - a) / 2 else { return nil }
        return Double(v.reduce(0) { $0 + $1.bpm }) / Double(v.count)
    }

    /// "What you could run", for the page and for the race planner alike.
    public static func outlook(store: WhoopStore, profile: AthleteProfile, race: StudioGoal?, stopped: Bool, now: Int, timeZone: TimeZone) async -> RunOutlook.Reading {
        if stopped { return .stopped }
        let s = await shown(store: store, maxHeartRate: profile.maxHeartRate?.value, now: now, timeZone: timeZone)
        return RunOutlook.read(profile: profile, shown: s.stretches, longestM: s.longestM, race: race)
    }

    // MARK: Are you getting fitter

    /// Runs recorded with pulse and kilometres. `weather` is what the phone has kept; an hour that is missing leaves the run
    /// without a correction and is named in `needs`.
    public static func fitness(store: WhoopStore, profile: AthleteProfile, weather: [HeatHour], usedToHeat: Bool, now: Int, timeZone: TimeZone) async -> (reading: RunFitness.Reading?, needs: [HeatNeed], missing: RunFitness.Missing?) {
        guard let top = profile.maxHeartRate?.value, let rest = profile.restingHeartRate?.value else { return (nil, [], .noPulseRange) }
        let today = WallClock.reading(now, timeZone: timeZone).day, from = now - (RunFitness.months * 31 + 1) * 86_400
        let recordings = await AthleteModelPass.recordingTimelines(store: store, from: from)
        let routes = (try? await RouteDigests.sessions(store: store, tracks: true, families: [.running], from: from, timeZone: timeZone)) ?? []
        var tracks: [WorkoutKey: RouteTrack] = [:]
        for r in routes { for k in r.keys { tracks[k] = r.track } }
        var runs: [RunFitness.Run] = [], needs = Set<HeatNeed>(), anyRun = false
        for group in SessionMeasures.group(await SessionMeasures.rows(store: store, from: from, to: now)) where SessionMeasures.family(group[0].row) == .running {
            let row = group[0].row, day = WallClock.reading(row.startTs, timeZone: timeZone).day
            anyRun = true
            guard let t = group.lazy.compactMap({ recordings[$0.key.startTs] }).first else { continue }
            let pieces = pieces(t)
            guard !pieces.isEmpty else { continue }
            var load: Double?
            let spots = HeatBook.spots(group.lazy.compactMap { tracks[$0.key] }.first, startTs: row.startTs)
            switch HeatForm.session(day: day, startTs: row.startTs, endTs: row.endTs, spots: spots, weather: weather) {
            case .heat(let h): load = h.load
            case .needs(let n): needs.formUnion(n)
            case .askWearer: break
            }
            runs.append(RunFitness.Run(id: RouteDigests.id(group[0].key), day: day, pieces: pieces, heatLoad: load))
        }
        let reading = RunFitness.read(runs, today: today, maxHeartRate: top, restingHeartRate: rest, gradient: await RaceWork.ownGradient(store, now: now), usedToHeat: usedToHeat)
        return (reading, needs.sorted { ($1.ts, $0.lat, $0.lon) < ($0.ts, $1.lat, $1.lon) },
                reading == nil ? RunFitness.missing(runs, anyRun: anyRun, maxHeartRate: top) ?? .notSteady : nil)
    }

    /// The kilometres of a recording with their mean pulse. The pulse follows a change of pace by half a minute, so the first
    /// thirty seconds of each piece are left out of its mean.
    static func pieces(_ t: WorkoutRecordingTimeline) -> [RunFitness.Piece] {
        t.splits.compactMap { s in
            guard !s.interrupted, let m = s.distanceM, m > 0, s.duration > 0 else { return nil }
            let v = t.readings.filter { $0.seconds >= s.startSeconds + 30 && $0.seconds <= s.endSeconds }
            guard let a = v.first, let b = v.last, b.seconds - a.seconds >= (s.duration - 30) * 0.7 else { return nil }
            return RunFitness.Piece(from: s.startSeconds, seconds: s.duration, meters: m, up: s.ascentM, down: s.descentM,
                                    bpm: Double(v.reduce(0) { $0 + $1.bpm }) / Double(v.count))
        }
    }

    // MARK: Step rate

    /// Five minutes of running at least, or the run says nothing about its steps.
    static let leastRunning = 300

    /// The middle of the steps while running, nil with too little of it. Walking counts about as many steps a minute as one foot does while
    /// running, so only the speed can tell them apart: at 2 m/s nobody walks (`SensorRecorder` draws the same line). Without a speed only
    /// what is surely running counts, and a sensor that counts one foot stays unread.
    static func runningCadence(_ steps: SecondGrid, speed: SecondGrid?) -> Double? {
        func middle(_ v: [Double]) -> Double? { v.count >= leastRunning ? v.sorted()[v.count / 2] : nil }
        guard let speed else { return middle(steps.values.compactMap { $0 }.filter { $0 >= 140 }) }
        let running = steps.values.indices.compactMap { i -> Double? in
            guard let c = steps.values[i], c > 0, let v = speed.value(at: steps.firstTs + i), v >= 2 else { return nil }
            return c
        }
        return middle(running).map { $0 < 110 ? $0 * 2 : $0 }
    }

    /// The usual steps a minute of recent runs with a sensor. Some sensors count one foot only: a rate that could not be a run
    /// but is one when doubled is doubled.
    public static func cadence(store: WhoopStore, now: Int, timeZone: TimeZone) async -> StepBeat.Usual? {
        let today = WallClock.reading(now, timeZone: timeZone).day
        let sessions = await SessionMeasures.sessions(store: store, from: now - StepBeat.days * 86_400, to: now, families: [.running])
        return StepBeat.usual(sessions.compactMap { s in
            guard let steps = s.series[.cadence]?.grid else { return nil }
            return runningCadence(steps, speed: s.series[.speed]?.grid).map { StepBeat.Run(day: s.day, cadence: $0) }
        }, today: today)
    }

    // MARK: A route to follow

    /// The way of a past session or of a stored course.
    public static func route(session key: WorkoutKey, store: WhoopStore, timeZone: TimeZone) async -> RouteToFollow? {
        for k in await copies(of: key, store: store) {
            if let row = try? await store.routeDigest(k), let track = RouteDigests.packed(row), let route = RouteToFollow(track.fixes) { return route }
        }
        return nil
    }

    /// The session's own key first, then those of copies of it: no need to unpack the ways of three years.
    static func copies(of key: WorkoutKey, store: WhoopStore) async -> [WorkoutKey] {
        let near = SessionMeasures.group(await SessionMeasures.rows(store: store, from: key.startTs - 86_400, to: key.startTs + 86_400))
        return [key] + (near.first { $0.contains { $0.key == key } } ?? []).map(\.key).filter { $0 != key }
    }

    /// The wearer's best time over a route in this direction, to race against. nil when they have not taken all of it before.
    public static func ghost(on route: RouteToFollow, family: PlannedDay.Family, store: WhoopStore, timeZone: TimeZone) async -> RouteGhost? {
        guard let past = try? await RouteDigests.sessions(store: store, tracks: true, families: [family], timeZone: timeZone) else { return nil }
        let tracks = past.compactMap { s in s.track.map { (id: s.id, day: s.day, track: $0) } }
        return await Task.detached(priority: .utility) { RouteGhost.best(on: route, of: tracks) }.value
    }

    /// The ways back to the start from the middle of a route. Only map data on the phone is asked, nobody else. nil while no place on the route is known.
    public static func waysBack(_ guide: RouteGuide, here: RouteFix, family: PlannedDay.Family, folder: URL) async -> RouteReturn.Answer? {
        guard let done = guide.follower.done, let start = guide.route.fixes.first else { return nil }
        var plan = [here, start].reduce(RoutePlan(family: family)) { $0.applying(.add($1)) }
        plan = await RoutePaths.fill(plan, folder: folder)
        return RouteReturn.options(guide.route, doneM: done, here: here, path: plan.usesMapData && plan.gaps.isEmpty ? plan.line : nil)
    }

    public static func route(course id: String, store: WhoopStore) async -> RouteToFollow? {
        await RaceLibrary.course(id, store: store)?.route.flatMap { RouteToFollow($0.samples.map { RouteFix(lat: $0.lat, lon: $0.lon) }) }
    }
}
