import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// Forecast, fitness, routes, the beat and the track on Android (`studio.running.*`) over the shared `RunningBook`.
///
/// Ops, each with `distanceUnit`? ("metric" or "imperial", kept once sent): `outlook` ; `fitness` {weather?, usedToHeat?} with `needs` for the weather
/// addresses as in `heat.read`; `answer`, the sentence on the page Endurance; `paces` {manualVO2max?, manualVO2maxDay?}; `cadence` {counted?, oneFoot?, aim?}; `beat` {target, running | role, paused, secondsInStep,
/// cadence?, voice?, everySecondStep?}; `follow.open` {line | session | courseId, reversed?}, `follow.fix` {token, fixes},
/// `follow.tick` {token, now}, `follow.race` {token, family}, `follow.back` {token, family, lat, lon, folder}, `follow.close`; `track.open` {lane, lapM?, start?}, `track.fix`, `track.tap` {ts},
/// `track.finish` {ts}, `track.undo`, `track.close`.
///
/// Analysis migration required: no.
@MainActor
enum CoreRunning {
    private static var followers: [String: RouteGuide] = [:]
    private static var tracks: [String: TrackLaps] = [:]

    static func run(_ op: String, _ args: [String: Any], studio: StudioController, host: CoreStudio.Host) async -> String? {
        let clock = CoreClock(args), store = host.reader.store, miles = miles(args)
        func double(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        func flag(_ k: String) -> Bool { args[k] as? Bool ?? false }
        let token = args["token"] as? String ?? ""
        switch op {
        case "studio.running.outlook":
            return outlook(await studio.runOutlook(store: store, stopped: host.limits.stop, now: clock.now, timeZone: clock.timeZone), miles: miles)
        case "studio.running.fitness":
            var weather: [HeatHour] = []
            if let raw = args["weather"] {
                guard let read: [HeatHour] = CoreMeasures.decode(raw) else { return CoreStudio.error("args") }
                weather = read
            }
            typealias T = RunningText.Fitness
            var out: [String: Any] = ["title": CorePhrase.text(T.title), "caveat": CorePhrase.text(T.caveat)]
            guard let f = try? await fitness(args, weather: weather, studio: studio, host: host, clock: clock) else { return CoreStudio.error("store") }
            out["state"] = f.shown.rawValue; out["text"] = CorePhrase.text(f.text); out["missing"] = f.missing?.rawValue
            out["needs"] = CoreStudio.encode(f.needs); out["askWeather"] = f.asksWeather
            guard let r = f.reading else { return CoreStudio.object(out) }
            out["what"] = CorePhrase.text(T.what(bpm: r.bpm))
            out["thin"] = T.thin(r.thin.count).map(CorePhrase.text); out["weatherText"] = T.weather(r.withoutWeather).map(CorePhrase.text)
            out["reading"] = CoreStudio.encode(r)
            out["points"] = r.points.map { ["month": $0.month, "runs": $0.runs, "pace": 1_000 / $0.speed, "slow": 1_000 / $0.low, "fast": 1_000 / $0.high, "paceText": RunningText.pace(1_000 / $0.speed, miles: miles)] as [String: Any] }
            return CoreStudio.object(out)
        case "studio.running.answer":
            // The one sentence on the page Endurance.
            guard let f = try? await fitness(args, weather: [], studio: studio, host: host, clock: clock) else { return CoreStudio.error("store") }
            let bests = try? await RouteBook.bests(.running, store: store, timeZone: clock.timeZone)
            return CoreStudio.object(["text": CorePhrase.text(SpeedBook.answer(f, bests: bests) { CorePhrase.text(RouteText.distance($0)) })])
        case "studio.running.paces":
            // The pace zones, and likely times for a wearer whose runs give no outlook; "null" with nothing to rest on.
            CoreFitness.sync(args)
            return await CoreFitness.runTimes(reader: host.reader, manualVO2: CoreCall.manualVO2(args), clock: clock).map { CoreRead.json($0) } ?? "null"
        case "studio.running.cadence":
            typealias T = RunningText.Beat
            var out: [String: Any] = ["title": CorePhrase.text(T.title), "method": CorePhrase.text(T.method), "promise": CorePhrase.text(T.promise), "count": CorePhrase.text(T.count)]
            let counted = (args["counted"] as? NSNumber).flatMap { StepBeat.counted($0.intValue, oneFoot: flag("oneFoot")) }
            let read = counted == nil ? await RunningBook.cadence(store: store, now: clock.now, timeZone: clock.timeZone) : counted
            out["state"] = read == nil ? "count" : "ready"
            if let u = read {
                let aim = (args["aim"] as? String).flatMap(StepBeat.Aim.init(rawValue:)) ?? .quicker, target = StepBeat.target(u, aim: aim)
                out["usual"] = u.cadence; out["runs"] = u.runs; out["target"] = target
                out["usualText"] = CorePhrase.text(T.usual(u)); out["targetText"] = CorePhrase.text(T.target(target, usual: u.cadence))
            }
            return CoreStudio.object(out)
        case "studio.running.beat":
            guard let target = (args["target"] as? NSNumber)?.intValue else { return CoreStudio.error("args") }
            let b = StepBeat.now(target: target, running: flag("running"), paused: flag("paused"), secondsInStep: (args["secondsInStep"] as? NSNumber)?.intValue ?? 0,
                                 cadence: double("cadence"), voice: flag("voice"), everySecondStep: flag("everySecondStep"))
            return CoreStudio.encode(b).flatMap { $0 as? [String: Any] }.map(CoreStudio.object) ?? CoreStudio.error("encode")

        case "studio.running.follow.open":
            var route: RouteToFollow?
            if let line = args["line"] as? String { route = RouteMatch.decode(line).flatMap(RouteToFollow.init) }
            else if let id = args["courseId"] as? String { route = await RunningBook.route(course: id, store: store) }
            else if let key = CoreMeasures.key(args) { route = await RunningBook.route(session: key, store: store, timeZone: clock.timeZone) }
            guard let r = route else { return CoreStudio.error("route") }
            let id = UUID().uuidString, used = flag("reversed") ? r.reversed : r
            followers[id] = RouteGuide(used)
            return follow(id, nil, miles: miles, extra: ["line": RouteMatch.encode(used.fixes), "meters": used.meters, "isLoop": used.isLoop, "safety": CorePhrase.text(RunningText.Follow.safety)])
        case "studio.running.follow.fix":
            guard var f = followers[token], let fixes: [TimedFix] = CoreMeasures.decode(args["fixes"]) else { return CoreStudio.error("token") }
            let events = fixes.flatMap { f.step($0) }
            followers[token] = f
            return follow(token, events, miles: miles)
        case "studio.running.follow.tick":
            guard var f = followers[token] else { return CoreStudio.error("token") }
            let e = f.tick(now: double("now") ?? Double(clock.now))
            followers[token] = f
            return follow(token, e, miles: miles)
        case "studio.running.follow.race":
            // Beside the opening, because it reads every recorded way of the sport.
            guard let route = followers[token]?.route, let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)) else { return CoreStudio.error("token") }
            let ghost = await RunningBook.ghost(on: route, family: family, store: store, timeZone: clock.timeZone)
            guard var f = followers[token] else { return CoreStudio.error("token") }
            if let ghost { f.begin(ghost) }
            followers[token] = f
            return follow(token, nil, miles: miles)
        case "studio.running.follow.back":
            guard let f = followers[token], let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)), let lat = double("lat"), let lon = double("lon"),
                  let folder = (args["folder"] as? String).map({ URL(fileURLWithPath: $0) }) else { return CoreStudio.error("token") }
            // Without a place on the route there is neither a way nor a sentence, and the page says that the position is missing.
            let answer = await RunningBook.waysBack(f, here: RouteFix(lat: lat, lon: lon), family: family, folder: folder)
            var out: [String: Any] = ["ways": (answer?.ways ?? []).map { ["kind": $0.kind.rawValue, "text": CorePhrase.text(RunningText.Follow.back($0.kind)), "meters": $0.meters, "line": RouteMatch.encode($0.line)] as [String: Any] }]
            if let nothing = answer?.nothing { out["text"] = CorePhrase.text(RunningText.Follow.noWayBack(nothing)) }
            return CoreStudio.object(out)
        case "studio.running.follow.close": followers[token] = nil; return CoreStudio.object(["closed": true])

        case "studio.running.track.open":
            var t = TrackLaps(TrackLane(lane: (args["lane"] as? NSNumber)?.intValue ?? 1, lapM: double("lapM") ?? 400))
            if let s = double("start") { t.begin(at: s) }
            let id = UUID().uuidString
            tracks[id] = t
            return track(id, [], miles: miles, extra: ["title": CorePhrase.text(RunningText.Track.title), "how": CorePhrase.text(RunningText.Track.how), "laneText": CorePhrase.text(RunningText.Track.lane(t.lane))])
        case "studio.running.track.fix":
            guard var t = tracks[token], let fixes: [TimedFix] = CoreMeasures.decode(args["fixes"]) else { return CoreStudio.error("token") }
            let events = fixes.compactMap { t.step($0) }
            tracks[token] = t
            return track(token, events, miles: miles)
        case "studio.running.track.tap":
            guard var t = tracks[token], let ts = double("ts") else { return CoreStudio.error("token") }
            let e = t.tap(at: ts)
            tracks[token] = t
            return track(token, e.map { [$0] } ?? [], miles: miles)
        case "studio.running.track.finish":
            guard var t = tracks[token], let ts = double("ts") else { return CoreStudio.error("token") }
            let e = t.finish(at: ts)
            tracks[token] = t
            return track(token, e.map { [$0] } ?? [], miles: miles)
        case "studio.running.track.undo":
            guard var t = tracks[token] else { return CoreStudio.error("token") }
            t.undo(); tracks[token] = t
            return track(token, [], miles: miles)
        case "studio.running.track.lane":
            guard var t = tracks[token], let lane = (args["lane"] as? NSNumber)?.intValue, let ts = double("ts") else { return CoreStudio.error("token") }
            t.change(to: TrackLane(lane: lane, lapM: t.lane.lapM), at: ts); tracks[token] = t
            return track(token, [], miles: miles, extra: ["laneText": CorePhrase.text(RunningText.Track.lane(t.lane))])
        case "studio.running.track.save":
            // The workout is stored: its laps go beside it, and the counting is over.
            guard var t = tracks[token], let key = CoreMeasures.key(args) else { return CoreStudio.error("token") }
            if let ts = double("ts") { _ = t.finish(at: ts) }
            tracks[token] = nil
            return CoreStudio.object(["saved": await IntervalLibrary.recordTrackLaps(t.laps, key: key, store: store), "laps": t.laps.count])
        case "studio.running.track.close": tracks[token] = nil; return CoreStudio.object(["closed": true])
        default: return nil
        }
    }

    private static func fitness(_ args: [String: Any], weather: [HeatHour], studio: StudioController, host: CoreStudio.Host, clock: CoreClock) async throws -> SpeedBook.Fitness {
        try await SpeedBook.fitness(store: host.reader.store, profile: studio.profile, onMedication: host.studioSafety.pulseMedication == true, weather: weather,
                                    usedToHeat: args["usedToHeat"] as? Bool, now: clock.now, timeZone: clock.timeZone)
    }

    /// Whether the wearer reads distances in miles. The phone's setting lives in Kotlin's preferences and comes as `distanceUnit`.
    static func miles(_ args: [String: Any]) -> Bool {
        if let raw = args["distanceUnit"] as? String { UserDefaults.standard.set(raw, forKey: UnitPrefs.distanceSystemKey) }
        return UnitPrefs.resolveDistance(system: UnitPrefs.bodySystem, override: UserDefaults.standard.string(forKey: UnitPrefs.distanceSystemKey) ?? "") == .imperial
    }

    /// A day as the app writes it.
    static func dayText(_ key: String) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.activeLocale; f.dateStyle = .medium; f.timeStyle = .none
        return StoreReader.localDay(fromKey: key).map(f.string(from:)) ?? key
    }

    static func outlook(_ r: RunOutlook.Reading, miles: Bool) -> String {
        typealias T = RunningText.Outlook
        var out: [String: Any] = ["title": CorePhrase.text(T.title), "conditions": CorePhrase.text(T.conditions)]
        switch r {
        case .stopped: out["state"] = "stopped"; out["text"] = CorePhrase.text(T.stopped)
        case .nothing: out["state"] = "nothing"; out["text"] = CorePhrase.text(T.nothing)
        case .rows(let rows, let basis, let longest):
            out["state"] = "rows"
            var day: String?
            if case .shown(_, let s) = basis {
                out["basisDay"] = s.day; out["basisSession"] = s.sessionId
                day = dayText(s.day)
            }
            out["basis"] = CorePhrase.text(T.basis(basis, day: day, miles: miles))
            out["rows"] = rows.map { row -> [String: Any] in
                var o: [String: Any] = ["distanceM": row.distanceM, "name": CorePhrase.text(RouteText.distance(row.distanceM))]
                if let t = row.time {
                    o["lowS"] = t.lowS; o["valueS"] = t.valueS; o["highS"] = t.highS; o["text"] = CorePhrase.text(T.time(t))
                } else if let needs = row.needsM { o["text"] = CorePhrase.text(T.tooFar(longestM: longest, needsM: needs, miles: miles)) }
                if let id = row.goalId { o["goalId"] = id; o["race"] = CorePhrase.text(T.race) }
                return o
            }
        }
        return CoreStudio.object(out)
    }

    private static func follow(_ token: String, _ events: [RouteGuide.News]?, miles: Bool, extra: [String: Any] = [:]) -> String {
        guard let f = followers[token] else { return CoreStudio.error("token") }
        var out = extra
        out["token"] = token
        out["reading"] = CoreStudio.encode(f.reading)
        out["text"] = CorePhrase.text(RunningText.Follow.state(f.state))
        if let next = f.next {
            out["next"] = ["kind": next.turn.kind.rawValue, "inM": next.inM, "text": CorePhrase.text(RunningText.Follow.turn(next.turn.kind)), "isNear": f.isTurnNear] as [String: Any]
        }
        if let ahead = f.race?.aheadS { out["raceText"] = CorePhrase.text(RunningText.Follow.race(aheadS: ahead)); out["aheadS"] = ahead }
        out["events"] = (events ?? []).map { ["key": RunningText.Follow.say($0, miles: miles).id, "say": CorePhrase.text(RunningText.Follow.say($0, miles: miles))] }
        return CoreStudio.object(out)
    }

    private static func track(_ token: String, _ events: [TrackLaps.Event], miles: Bool, extra: [String: Any] = [:]) -> String {
        guard let t = tracks[token] else { return CoreStudio.error("token") }
        var out = extra
        out["token"] = token; out["state"] = t.state.rawValue; out["meters"] = t.meters
        out["lapMeters"] = t.lane.meters
        out["pace"] = t.lastPace(); out["pace3"] = t.lastPace(3)
        out["paceText"] = t.lastPace().map { RunningText.pace($0, miles: miles) }; out["pace3Text"] = t.lastPace(3).map { RunningText.pace($0, miles: miles) }
        if t.state == .tapOnly { out["text"] = CorePhrase.text(RunningText.Track.tapOnly) }
        out["laps"] = t.laps.map { l -> [String: Any] in
            var o: [String: Any] = ["number": l.number, "seconds": l.seconds, "pace": l.secondsPerKm, "paceText": RunningText.pace(l.secondsPerKm, miles: miles), "how": l.how.rawValue, "text": CorePhrase.text(RunningText.Track.lap(l))]
            if l.how == .halved { o["note"] = CorePhrase.text(RunningText.Track.halved) }
            return o
        }
        out["events"] = events.map { e -> String in if case .lap = e { return "lap" } else { return "noLoop" } }
        return CoreStudio.object(out)
    }
}
