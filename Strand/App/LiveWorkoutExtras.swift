import Combine
import Foundation
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// What a running workout can do beside its recording: follow a route, beat for the steps, count laps on a running track and
/// say what is left for hard riding. Every decision and every sentence comes from the core.
///
/// It only reads. The recording never waits for it and gets nothing from it: a route left, a beat that cannot play or a
/// lap that was missed changes neither time nor distance. The laps of the track are stored beside the finished workout.
///
/// What was chosen is kept with the start of the workout, so after a restart of the app the same positions are read again
/// and give the same answers, without a sound.
///
/// Analysis migration required: no.
@MainActor
final class LiveWorkoutExtras: ObservableObject {
    static let shared = LiveWorkoutExtras()

    /// A route as it is followed.
    struct Follow: Codable, Equatable {
        /// `session:…`, `course:…`, `plan:…` or `line:…`.
        var id: String
        var title: String
        /// The way as it was recorded or may be kept, encoded.
        var line: String
        var isReversed = false
        /// The way of a planned route with its line from Apple Maps. In memory only: after a restart it is asked for again.
        var found: String?

        private enum CodingKeys: String, CodingKey { case id, title, line, isReversed }
        static let planned = "plan:"

        var route: RouteToFollow? {
            RouteMatch.decode(found ?? line).flatMap { RouteToFollow($0) }.map { isReversed ? $0.reversed : $0 }
        }
    }

    /// What the start panel holds until the workout begins.
    struct Choice: Equatable {
        var follow: Follow?
        /// The lane on a running track, nil when not on one.
        var lane: Int?
        var isEmpty: Bool { follow == nil && lane == nil }
    }

    struct FollowShown: Equatable {
        var title: String
        var line: [RouteFix]
        var state: RouteFollower.State
        /// "On the route", "Off the route".
        var text: String
        var leftM: Double
        var offM: Double?
        /// Degrees clockwise from the direction of moving, nil until it is known.
        var turn: Double?
        var here: RouteFix?
        /// The last position was good to this many metres only.
        var isRough = false
        /// What comes next on the route, and how far away it is.
        var next: RouteTurnCaller.Call?
        /// Close enough to act on it.
        var isTurnNear = false
        /// Against the wearer's best time over this route.
        var race: String?
    }

    struct TrackShown: Equatable {
        var lane: TrackLane
        var state: TrackLaps.State
        var laps: [TrackLaps.Lap]
        var lastPace: Double?
        var threePace: Double?
    }

    /// The one line under the clock.
    struct Line: Equatable {
        var kind: LiveLine.Kind
        var text: String
        var detail: String?
        var isNews: Bool
        var turn: Double?
        /// The turn that is close ahead.
        var ahead: RouteTurn.Kind?
    }

    @Published var pending = Choice()
    @Published private(set) var follow: FollowShown?
    @Published private(set) var track: TrackShown?
    @Published private(set) var line: Line?

    private struct Mark: Codable {
        enum What: String, Codable { case tap, undo, lane }
        var ts: Double
        var what: What
        var lane: Int?
    }
    private struct Plan: Codable {
        var startTs: Int
        var follow: Follow?
        var followFrom: Double?
        var lane: Int?
        var trackFrom: Double?
        var marks: [Mark] = []
        /// The laps of the workout that has ended, until its recording is stored: a save can be tried again after a restart.
        var counted: [TrackLaps.Lap]?
    }
    private static let planKey = "workout.extras"
    /// A start may still ask for the location or end another workout first.
    private static let armSeconds = 120.0

    private var armed: (choice: Choice, sport: String, at: Date)?
    private var plan: Plan?
    private var follower: RouteGuide?
    private var sport: String?
    private var laps: TrackLaps?
    private var cursor = 0, markCursor = 0
    private var here: TimedFix?
    private var offSince: Double?
    private var resumedAt = Date.distantPast
    private var shownLine: LiveLine.Shown?
    private var reserve: EffortReserve?
    private var askedReserve = false
    private var course: EffortReserve.Course?
    private var usual: StepBeat.Usual?
    private var askedUsual = false
    private var beatNow: StepBeat.Beat?
    private var ticks = 0
    #if os(iOS)
    private let beatPlayer = StepBeatPlayer()
    #endif

    private init() {}

    var isFollowing: Bool { plan?.follow != nil }
    var followed: Follow? { plan?.follow }

    // MARK: Before the start

    /// The start button was pressed: the workout that begins next takes the choice along.
    func arm(_ choice: Choice? = nil, sport: String) {
        let chosen = choice ?? pending
        armed = chosen.isEmpty ? nil : (chosen, sport, .now)
        pending = Choice()
    }

    // MARK: While it runs

    /// Asked once a second for as long as a workout runs, also with the screen locked.
    func tick(_ app: AppModel, at date: Date) {
        guard let workout = app.activeWorkout else { return }
        let now = date.timeIntervalSince1970
        let startTs = Int(workout.start.timeIntervalSince1970)
        if plan?.startTs != startTs { begin(startTs: startTs, sport: workout.sport, usesGPS: app.activeWorkoutUsesGPS) }
        ticks += 1
        if workout.isPaused { resumedAt = date }
        read(app, now: now, isPaused: workout.isPaused, date: date)
        if !workout.isPaused, app.gpsRecorder.state == .recording, !app.gpsRecorder.isStationary, date.timeIntervalSince(resumedAt) > 25,
           let news = follower?.tick(now: now) {
            for n in news { tell(n, app: app, at: now, date: date) }
        }
        let family = SessionMeasures.family(sport: workout.sport)
        readReserve(app, isRide: family == .cycling, now: now)
        beat(app, workout: workout, isRun: family == .running, date: date)
        show(now: now)
    }

    private func begin(startTs: Int, sport: String, usesGPS: Bool) {
        reset()
        self.sport = sport
        if let kept = Self.kept(startTs) {
            plan = kept
        } else {
            var fresh = Plan(startTs: startTs)
            if let armed, armed.sport == sport, Date.now.timeIntervalSince(armed.at) < Self.armSeconds, Double(startTs) >= armed.at.timeIntervalSince1970 - 2 {
                if usesGPS, let follow = armed.choice.follow { fresh.follow = follow; fresh.followFrom = Double(startTs) }
                if let lane = armed.choice.lane { fresh.lane = lane; fresh.trackFrom = Double(startTs) }
            }
            plan = fresh
            keep()
        }
        armed = nil
        openFollower()
        openTrack()
        findFollowed()
    }

    private func reset() {
        plan = nil; follower = nil; laps = nil; cursor = 0; markCursor = 0; here = nil; offSince = nil
        resumedAt = .now; shownLine = nil; reserve = nil; askedReserve = false; course = nil; usual = nil; askedUsual = false; beatNow = nil; ticks = 0
        if follow != nil { follow = nil }
        if track != nil { track = nil }
        if line != nil { line = nil }
    }

    private static func kept(_ startTs: Int) -> Plan? {
        UserDefaults.standard.data(forKey: planKey).flatMap { try? JSONDecoder().decode(Plan.self, from: $0) }.flatMap { $0.startTs == startTs ? $0 : nil }
    }

    private func keep() {
        guard let plan, let data = try? JSONEncoder().encode(plan) else { return }
        UserDefaults.standard.set(data, forKey: Self.planKey)
    }

    private func openFollower() {
        follower = plan?.follow?.route.map { RouteGuide($0) }
        findBest()
    }

    /// The best time over this route is looked for beside the workout; until it is there nothing is raced.
    private func findBest() {
        guard let route = follower?.route, let sport, let start = plan?.startTs else { return }
        let family = SessionMeasures.family(sport: sport)
        Task { @MainActor [weak self] in
            guard let store = await AppModel.shared?.repo.storeHandle(),
                  let best = await RunningBook.ghost(on: route, family: family, store: store, timeZone: .current),
                  let self, self.plan?.startTs == start, self.follower?.route == route else { return }
            self.follower?.begin(best)
            self.showFollow()
        }
    }

    private func openTrack() {
        guard let plan, let lane = plan.lane, let from = plan.trackFrom else { laps = nil; return }
        var t = TrackLaps(TrackLane(lane: lane))
        t.begin(at: from)
        laps = t
        markCursor = 0
    }

    /// The positions the recording took since the last second. After a restart all of them, and the taps between them.
    private func read(_ app: AppModel, now: Double, isPaused: Bool, date: Date) {
        guard app.activeWorkoutUsesGPS else { applyMarks(until: now); return }
        let points = app.gpsRecorder.measuredPoints
        if points.count < cursor { cursor = points.count }
        while cursor < points.count {
            let fix = Self.fix(points[cursor])
            cursor += 1
            here = fix
            if let from = plan?.followFrom, fix.ts >= from, let news = follower?.step(fix) { for n in news { tell(n, app: app, at: fix.ts, date: date) } }
            if let from = plan?.trackFrom, fix.ts >= from {
                applyMarks(until: fix.ts)
                if let event = laps?.step(fix) { tell(event, app: app, at: fix.ts, date: date) }
            }
        }
        applyMarks(until: now)
    }

    private static func fix(_ p: WorkoutRoutePoint) -> TimedFix {
        TimedFix(lat: p.lat, lon: p.lon, ts: Double(p.tMs) / 1_000, accuracyM: p.accuracyM, segment: p.segment)
    }

    // MARK: A planned route whose line was not kept

    /// Asks for it once the workout runs. Until an answer comes the straight line between the points is followed.
    private func findFollowed() {
        #if os(iOS)
        guard let asked = plan?.follow, asked.found == nil, let start = plan?.startTs else { return }
        Task { @MainActor [weak self] in
            guard let line = await Self.found(asked), let self, self.plan?.startTs == start, self.plan?.follow?.id == asked.id, self.plan?.follow?.found == nil else { return }
            plan?.follow?.found = line
            openFollower()
            // What was walked so far belongs to it as well, in silence.
            if let from = plan?.followFrom, let points = AppModel.shared?.gpsRecorder.measuredPoints {
                for p in points.prefix(cursor) where Double(p.tMs) / 1_000 >= from { _ = follower?.step(Self.fix(p)) }
            }
            offSince = nil
            showFollow()
        }
        #endif
    }

    /// The same for a route chosen before the start, while there is a network more likely than on the way.
    func findChosen() {
        #if os(iOS)
        guard let asked = pending.follow, asked.found == nil else { return }
        Task { @MainActor [weak self] in
            guard let line = await Self.found(asked), let self, self.pending.follow?.id == asked.id else { return }
            pending.follow?.found = line
        }
        #endif
    }

    #if os(iOS)
    /// nil when nothing is missing, nothing was found or the route was changed meanwhile.
    private static func found(_ f: Follow) async -> String? {
        guard f.id.hasPrefix(Follow.planned), let store = await AppModel.shared?.repo.storeHandle(),
              var route = try? await PlannedRouteBook.route(String(f.id.dropFirst(Follow.planned.count)), store: store), route.plan.isBare,
              RouteMatch.encode(PlannedRouteBook.Entry(route).keptLine) == f.line else { return nil }
        let whole = await AppleWays.shared.completing(route.plan)
        guard whole != route.plan else { return nil }
        route.plan = whole
        return RouteMatch.encode(PlannedRouteBook.Entry(route).line)
    }
    #endif

    private func applyMarks(until ts: Double) {
        guard let marks = plan?.marks else { return }
        while markCursor < marks.count, marks[markCursor].ts <= ts {
            let m = marks[markCursor]
            markCursor += 1
            switch m.what {
            case .tap: _ = laps?.tap(at: m.ts)
            case .undo: laps?.undo()
            case .lane: if let lane = m.lane { laps?.change(to: TrackLane(lane: lane), at: m.ts) }
            }
        }
    }

    // MARK: Said and felt

    /// Only what has just happened. Positions that are read again after a restart, or that came late, pass in silence.
    private func isFresh(_ ts: Double, _ date: Date) -> Bool { date.timeIntervalSince1970 - ts < 20 }

    private func tell(_ news: RouteGuide.News, app: AppModel, at ts: Double, date: Date) {
        guard isFresh(ts, date) else { return }
        let text = RunningText.Follow.say(news, miles: RaceUnits.imperial).words
        app.voiceCoach.paceCue(text, at: date)
        guard case .follow(let event) = news else {
            // A turn is felt as well: one short tap, not to be mistaken for the two of a wrong way.
            if case .turn = news {
                StrandHaptic.selection.cue()
                app.buzz(loops: 1, gate: HapticPrefs.workout)
            }
            return
        }
        switch event {
        case .leftRoute, .wrongWay:
            StrandHaptic.warning.cue()
            app.buzz(loops: 2, gate: HapticPrefs.workout)
            let start = plan?.startTs
            Task { @MainActor [weak self] in
                await WorkoutWarningNotifier.post(text) { self?.plan?.startTs == start && (self?.follow?.state == .off || self?.follow?.state == .wrongWay) }
            }
        case .backOnRoute, .rightWay, .finished: StrandHaptic.success.cue()
        case .started, .signalLost, .signalBack: break
        }
    }

    private func tell(_ event: TrackLaps.Event, app: AppModel, at ts: Double, date: Date) {
        guard isFresh(ts, date) else { return }
        switch event {
        case .lap(let lap):
            app.voiceCoach.paceCue(RunningText.Track.lap(lap).words, at: date)
            StrandHaptic.success.cue()
            app.buzz(loops: 1, gate: HapticPrefs.workout)
        case .noLoop:
            app.voiceCoach.paceCue(RunningText.Track.tapOnly.words, at: date)
            StrandHaptic.warning.cue()
        }
    }

    // MARK: Following, changed on the way

    func startFollowing(_ choice: Follow) {
        guard plan != nil, choice.route != nil else { return }
        plan?.follow = choice
        // From where the wearer is now: the way so far was another one.
        plan?.followFrom = Date.now.timeIntervalSince1970 - 5
        keep()
        offSince = nil
        openFollower()
        showFollow()
        findFollowed()
    }

    /// The ways back to the start, the shortest first. nil while no place on the route is known yet.
    func waysBack() async -> [RouteReturn.Option]? {
        #if os(iOS)
        guard let follower, let here = here?.fix, follower.follower.done != nil, let sport else { return nil }
        return await RunningBook.waysBack(follower, here: here, family: SessionMeasures.family(sport: sport), folder: RegionShelf.folder)
        #else
        return nil
        #endif
    }

    /// Follows one of them instead of the route.
    func goBack(_ way: RouteReturn.Option) {
        startFollowing(Follow(id: "line:\(RouteMatch.encode(way.line))", title: String(localized: "Back to the start"), line: RouteMatch.encode(way.line)))
    }

    func stopFollowing() {
        plan?.follow = nil; plan?.followFrom = nil
        keep()
        follower = nil; offSince = nil
        if follow != nil { follow = nil }
        WorkoutWarningNotifier.clear()
        show(now: Date.now.timeIntervalSince1970)
    }

    // MARK: The track

    func stopTrack() {
        plan?.lane = nil; plan?.trackFrom = nil; plan?.marks = []
        keep()
        laps = nil
        if track != nil { track = nil }
    }

    func tapLap() {
        guard laps != nil else { return }
        let ts = Date.now.timeIntervalSince1970, had = laps?.laps.count ?? 0
        mark(.init(ts: ts, what: .tap))
        if (laps?.laps.count ?? 0) > had { StrandHaptic.success.cue() } else { StrandHaptic.edge.cue() }
    }

    func undoLap() { mark(.init(ts: Date.now.timeIntervalSince1970, what: .undo)) }

    /// Counting begins again with the length of the other lane; the laps before stay.
    func changeLane(_ lane: Int) {
        guard let laps, laps.lane.lane != lane else { return }
        mark(.init(ts: Date.now.timeIntervalSince1970, what: .lane, lane: lane))
    }

    private func mark(_ m: Mark) {
        plan?.marks.append(m)
        keep()
        applyMarks(until: m.ts)
        showTrack()
        show(now: m.ts)
    }

    /// The workout has ended: its last lap is closed and all of them wait for the save.
    func finishLaps(startTs: Int, endTs: Double) {
        guard plan?.startTs == startTs, var counted = laps else { return }
        _ = counted.finish(at: endTs)
        laps = counted
        plan?.counted = counted.laps
        keep()
        showTrack()
    }

    /// The laps of the finished workout, beside it in the store. A guided workout keeps its phases there. Saving the same ones
    /// again changes nothing, so a retry may call it too.
    func storeLaps(startTs: Int, key: WorkoutKey, store: WhoopStore) async {
        await IntervalLibrary.recordTrackLaps(laps(startTs: startTs), key: key, store: store)
    }

    /// What was counted in that workout, for its summary, also when the app was started again before it was saved.
    func laps(startTs: Int) -> [TrackLaps.Lap] {
        if plan?.startTs == startTs { return plan?.counted ?? laps?.laps ?? [] }
        return Self.kept(startTs)?.counted ?? []
    }

    // MARK: The reserve

    private func readReserve(_ app: AppModel, isRide: Bool, now: Double) {
        guard isRide, ticks % 3 == 0 else { return }
        guard let reserve else {
            guard !askedReserve, SensorRecording.shared.live(at: now).watts != nil else { return }
            askedReserve = true
            let start = plan?.startTs, maxHR = Double(app.profile.hrMax), repo = app.repo
            Task { @MainActor [weak self] in
                guard let store = await repo.storeHandle() else { return }
                let reader = repo.storeReader(store)
                // Without enough hard rides there is nothing to say during a ride; the page Endurance says what is missing.
                guard case .success(let r) = await ReserveBook.learn(reader: reader, maxHeartRate: maxHR, day: StoreReader.localDayKey(Date())) else { return }
                if self?.plan?.startTs == start { self?.reserve = r }
            }
            return
        }
        course = ReserveBook.live(reserve, at: now)
    }

    // MARK: The beat

    private func beat(_ app: AppModel, workout: AppModel.ActiveWorkout, isRun: Bool, date: Date) {
        guard isRun, StepBeatSettings.isOn else { stopBeat(); return }
        if !askedUsual {
            askedUsual = true
            let repo = app.repo
            Task { @MainActor [weak self] in
                guard let store = await repo.storeHandle() else { return }
                self?.usual = await RunningBook.cadence(store: store, now: Int(Date.now.timeIntervalSince1970), timeZone: .current)
            }
        }
        guard let usual = usual ?? StepBeatSettings.counted else { stopBeat(); return }
        let elapsed = workout.elapsed(at: date), guidance = app.workoutRecording.guidance
        let beat = StepBeat.now(target: StepBeat.target(usual, aim: StepBeatSettings.aim),
                                running: guidance.map { $0.current?.kind == .work } ?? true,
                                paused: workout.isPaused || app.gpsRecorder.isStationary,
                                secondsInStep: Int(max(0, elapsed - (guidance?.phaseStartedSeconds ?? 0))),
                                cadence: app.workoutVoiceSnapshot(at: date)?.cadence, voice: app.voiceCoach.isSpeaking,
                                everySecondStep: StepBeatSettings.everySecondStep)
        beatNow = beat
        #if os(iOS)
        if let interval = beat.interval, app.voiceCoach.mayBeHeard { beatPlayer.play(interval: interval) } else { beatPlayer.stop() }
        #endif
    }

    private func stopBeat() {
        guard beatNow != nil else { return }
        beatNow = nil
        #if os(iOS)
        beatPlayer.stop()
        #endif
    }

    // MARK: Shown

    private func show(now: Double) {
        showFollow(); showTrack()
        let isOff = follow.map { $0.state == .off || $0.state == .wrongWay } ?? false
        offSince = isOff ? offSince ?? now : nil
        let left = course?.left.last
        let input = LiveLine.Input(offRouteFor: offSince.map { now - $0 }, turn: follow?.isTurnNear ?? false, lapSince: laps.map { t in t.laps.last.map { now - $0.endTs } ?? .infinity },
                                   reserve: left, beat: beatNow?.isOn ?? false)
        shownLine = LiveLine.pick(input, before: shownLine, now: now)
        let next = shownLine.flatMap(words)
        if next != line { line = next }
    }

    private func words(_ s: LiveLine.Shown) -> Line? {
        switch s.kind {
        case .offRoute:
            guard let f = follow else { return nil }
            return Line(kind: s.kind, text: f.text, detail: LiveFollowText.where_(f), isNews: s.isNews, turn: f.turn)
        case .turn:
            guard let next = follow?.next else { return nil }
            return Line(kind: s.kind, text: RunningText.Follow.turn(next.turn.kind).words, detail: LiveFollowText.far(next), isNews: s.isNews, ahead: next.turn.kind)
        case .cue: return nil
        case .lap:
            guard let t = track else { return nil }
            guard let last = t.laps.last else { return Line(kind: s.kind, text: String(localized: "Lap \(1) is running"), detail: nil, isNews: false) }
            return Line(kind: s.kind, text: RunningText.Track.lap(last).words, detail: t.lastPace.map(RaceUnits.pace), isNews: s.isNews)
        case .reserve:
            guard let c = course, let left = c.left.last else { return nil }
            if c.tooLow { return Line(kind: s.kind, text: ReserveText.tooLow.words, detail: nil, isNews: s.isNews) }
            let lasts = c.watts.flatMap { reserve?.secondsLeft(c.tank, at: $0) }
            return Line(kind: s.kind, text: ReserveText.left(left).words,
                        detail: (c.watts == nil ? ReserveText.silent : ReserveText.lasts(lasts))?.words, isNews: s.isNews)
        case .beat: return beatNow.map { Line(kind: s.kind, text: String(localized: "Beat \($0.target) a minute"), detail: nil, isNews: false) }
        }
    }

    private func showFollow() {
        guard let follower, let chosen = plan?.follow else { if follow != nil { follow = nil }; return }
        let r = follower.reading
        let next = FollowShown(title: chosen.title, line: follower.route.fixes,
                               state: r.state, text: RunningText.Follow.state(r.state).words, leftM: r.leftM, offM: r.offM, turn: r.turn,
                               here: here?.fix, isRough: (here?.accuracyM ?? 0) > LiveFollowText.roughM,
                               next: follower.next, isTurnNear: follower.isTurnNear, race: follower.race?.aheadS.map { RunningText.Follow.race(aheadS: $0).words })
        if next != follow { follow = next }
    }

    private func showTrack() {
        guard let laps else { if track != nil { track = nil }; return }
        let next = TrackShown(lane: laps.lane, state: laps.state, laps: laps.laps, lastPace: laps.lastPace(), threePace: laps.laps.count >= 3 ? laps.lastPace(3) : nil)
        if next != track { track = next }
    }
}

/// What the card and the line say beside the sentences of the core.
enum LiveFollowText {
    /// From here on the arrow can point to the wrong side of a street.
    static let roughM = 25.0

    /// "80 m" to the next turn, in tens. From a kilometre on as every distance.
    static func far(_ c: RouteTurnCaller.Call) -> String {
        c.inM >= 1_000 ? RaceUnits.distance(c.inM) : RaceUnits.height((c.inM / 10).rounded() * 10)
    }

    static func symbol(_ k: RouteTurn.Kind) -> String {
        switch k {
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .sharpLeft: return "arrow.uturn.left"
        case .sharpRight: return "arrow.uturn.right"
        case .around: return "arrow.uturn.down"
        }
    }

    /// "60 m, to your right", or the metres alone while the direction is not known.
    static func where_(_ f: LiveWorkoutExtras.FollowShown) -> String? {
        guard let off = f.offM else { return nil }
        let far = RaceUnits.height((off / 5).rounded() * 5)
        guard let turn = f.turn else { return far }
        switch turn {
        case -45...45: return String(localized: "\(far) ahead of you")
        case 45...135: return String(localized: "\(far) to your right")
        case -135 ... -45: return String(localized: "\(far) to your left")
        default: return String(localized: "\(far) behind you")
        }
    }
}

/// The choices for the beat, remembered from one run to the next. Off until switched on.
enum StepBeatSettings {
    static let onKey = "workout.beat.enabled", aimKey = "workout.beat.aim", stepsKey = "workout.beat.counted"
    static let oneFootKey = "workout.beat.oneFoot", everySecondKey = "workout.beat.everySecond"
    private static var store: UserDefaults { .standard }

    static var isOn: Bool { store.bool(forKey: onKey) }
    static var aim: StepBeat.Aim { store.string(forKey: aimKey).flatMap(StepBeat.Aim.init) ?? .hold }
    static var everySecondStep: Bool { store.bool(forKey: everySecondKey) }
    /// From the steps the wearer counted over 30 seconds.
    static var counted: StepBeat.Usual? {
        let steps = store.integer(forKey: stepsKey)
        return steps > 0 ? StepBeat.counted(steps, oneFoot: store.bool(forKey: oneFootKey)) : nil
    }
}
