import Foundation
import StrandAnalytics
import StrandCore
import StrandImport
import StrandTraining
import WhoopStore

/// The route planner on Android: `wayplan.*` over `RoutePlan`, `RoutePaths` and `PlannedRouteBook`, and what files of a workout leave out.
///
/// The plan travels as it is: the host hands back the one it got, and keeps older ones for undo. `folder` is the folder of the regions (`CoreLoops`).
/// Nothing here goes online.
@MainActor
enum CoreWayPlan {
    struct Choice: Encodable { var id: String, text: String }
    struct Point: Encodable { var lat: Double, lon: Double }
    /// One stretch between two points; a straight one follows no path.
    struct Piece: Encodable { var polyline: String, isStraight: Bool }
    struct PlanWire: Encodable {
        var plan: RoutePlan
        var points: [Point], pieces: [Piece], polyline: String
        var shapes = RoutePlan.Shape.allCases.map { Choice(id: $0.rawValue, text: CorePhrase.text(RoutePlanText.shape($0))) }
        var shape: String, family: String
        var meters: Double
        /// Metres, rounded; nil when they are not known. `climbText` says the same in words for that case and for none at all.
        var climbAboutM: Int?, climbText: String
        /// At the wearer's own pace; nil when it is not known (`paceText`).
        var seconds: Double?, paceText: String
        var noteTexts: [String]
        var isReady: Bool, canBeFollowed: Bool, isFull: Bool, canReverse: Bool
        /// For every point whether the way can be cut in two there.
        var canSplit: [Bool]
        /// The wish to go around steep climbs; the words only where map data can follow it.
        var avoidsSteep: Bool, steepText: String?
        /// Beside a line out of map data.
        var creditText: String?, creditUrl = RouteCredits.copyright
        /// Map data on the phone holds the last point: ways can be found.
        var hasMapData: Bool
    }
    struct OpenWire: Encodable { var id: String, name: String, state: PlanWire }
    struct LookWire: Encodable {
        struct Section: Encodable { var section: RoutePacing.Section, secondsPerKm: Double?, metersPerSecond: Double?, kindText: String, slopeText: String?, walkText: String? }
        var meters: Double, seconds: Double?, reliefM: Double?, points: [RoutePacing.Point], sections: [Section]
        var titleText = CorePhrase.text(WayPaceText.title), allText = CorePhrase.text(WayPaceText.all), steepnessText = CorePhrase.text(WayPaceText.steepness)
        var climbsText: String?, noteText: String
        init(_ p: RoutePacing) {
            meters = p.meters; seconds = p.seconds; reliefM = p.reliefM; points = p.points
            sections = p.sections.map { s in
                let speed: Double? = s.seconds.flatMap { $0 > 0 ? s.lengthM / $0 : nil }
                return Section(section: s, secondsPerKm: s.secondsPerKm, metersPerSecond: speed, kindText: CorePhrase.text(WayPaceText.kind(s.kind)),
                               slopeText: WayPaceText.slope(s).map(CorePhrase.text), walkText: s.walk ? CorePhrase.text(WayPaceText.walk) : nil)
            }
            climbsText = WayPaceText.climbs(p).map(CorePhrase.text)
            noteText = CorePhrase.text(p.reliefM == nil ? WayPaceText.noHeights : (p.seconds == nil ? RoutePlanText.paceUnknown : WayPaceText.method))
        }
    }
    /// A way after it was taken. `follow` names it for the follower, `title` is empty for a way without a name of its own.
    struct AfterWire: Encodable {
        struct Section: Encodable { var kindText: String, startM: Double, endM: Double, changeM: Double, slopeText: String?, timeText: String, differenceText: String? }
        var follow: String, title: String, family: String, sections: [Section] = [], sumText: String?, findingTexts: [String] = []
        var titleText = CorePhrase.text(WayAfterText.title), allText = CorePhrase.text(WayPaceText.all)
        var methodText = CorePhrase.text(WayAfterText.method), againText = CorePhrase.text(WayAfterText.again)
        init(_ r: WayAfter.Read) {
            // The follower here opens a planned route by its line.
            follow = r.wayId.hasPrefix("session:") ? r.wayId : "line:" + RouteMatch.encode(r.line)
            title = r.name ?? ""; family = r.family.rawValue
            guard let review = r.review else { return }
            sumText = WayAfterText.sum(review).map(CorePhrase.text)
            findingTexts = WayAfterText.findings(review).map(CorePhrase.text)
            sections = review.sections.map { s in
                Section(kindText: CorePhrase.text(WayPaceText.kind(s.section.kind)), startM: s.section.startM, endM: s.section.endM, changeM: s.section.changeM,
                        slopeText: WayPaceText.slope(s.section).map(CorePhrase.text), timeText: RaceUnits.clock(s.seconds), differenceText: s.difference.map(RaceUnits.difference))
            }
        }
    }
    struct BestWire: Encodable { var seconds: Double, session: String, titleText = CorePhrase.text(WayAfterText.best), valueText: String }
    struct BeforeWire: Encodable {
        var startMinute: Int, startValue: String, tomorrowText: String?, lines: [WayOutlookLine], sourceText: String?
        var titleText = WayOutlookText.title, startText = WayOutlookText.start
        init(_ o: WayOutlook) {
            startMinute = o.startMinute; startValue = RaceUnits.timeOfDay(o.startMinute); tomorrowText = o.isTomorrow ? WayOutlookText.tomorrow : nil
            lines = WayOutlookText.lines(o); sourceText = WayOutlookText.source(o)
        }
    }
    struct FilesWire: Encodable { var hides: Bool, titleText = CorePhrase.text(RouteFiles.title), detailText = CorePhrase.text(RouteFiles.detail), noteText: String }
    struct BroughtWire: Encodable { var ids: [String], noteTexts: [String] }
    struct FileWire: Encodable { var path: String, ok = true }
    struct GroundWire: Encodable { var roads: [String], ways: [String], creditText = CorePhrase.text(RouteCredits.line) }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore, reader: StoreReader) async -> String {
        let badArgs = #"{"error":"args"}"#
        let clock = CoreClock(args)
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        func path(_ key: String) -> URL? { (args[key] as? String).flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil } }
        let folder = path("folder"), pace = number("metersPerSecond")
        // The host keeps the speed; the hills that belong to it are the core's.
        func pacer(_ family: PlannedDay.Family) async -> RoutePacer? {
            guard let pace else { return nil }
            return await WayPace.pacer(family, metersPerSecond: pace, store: store, now: clock.now)
        }
        do {
            switch op {
            case "wayplan.look":
                guard let way = (args["way"] as? String).flatMap(WayRef.init) else { return badArgs }
                let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:))
                guard let p = try await WayPace.pacing(way, family: family, store: store, now: clock.now, timeZone: clock.timeZone) else { return "{}" }
                return CoreRead.json(LookWire(p))
            case "wayplan.before":
                guard let way = (args["way"] as? String).flatMap(WayRef.init) else { return badArgs }
                let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:))
                // The words of `WayOutlookText` read the phone's units from here.
                for (key, stored) in [("bodyUnit", UnitPrefs.systemKey), ("distanceUnit", UnitPrefs.distanceSystemKey), ("temperatureUnit", UnitPrefs.temperatureKey),
                                      ("effortScale", UnitPrefs.effortScaleKey)] {
                    if let raw = args[key] as? String { UserDefaults.standard.set(raw, forKey: stored) }
                }
                let start = (args["startMinute"] as? NSNumber)?.intValue ?? WayOutlook.nextStart(now: clock.now, timeZone: clock.timeZone)
                let age = number("age").map { Int($0) }.flatMap { $0 > 0 ? $0 : nil }
                let wearer = WayOutlook.Wearer(weightKg: number("weightKg"), heightCm: number("heightCm"), maxHR: number("maxHR") ?? Double(StrainScorer.defaultMaxHR()), sex: args["sex"] as? String ?? "",
                                               safety: EnduranceSafety(TrainingSafety.Settings.decode(args["safety"] as? String), age: age),
                                               battery: try? await CoreEnergyBattery.reading(args, reader: reader).get())
                guard let read = try await WayPace.read(way, family: family, store: store, now: clock.now, timeZone: clock.timeZone),
                      let o = await WayOutlook.read(read, startMinute: start, wearer: wearer, reader: reader, now: clock.now, timeZone: clock.timeZone) else { return "{}" }
                return CoreRead.json(BeforeWire(o))
            case "wayplan.after":
                guard let key = CoreMeasures.key(args) else { return badArgs }
                guard let read = try await WayAfter.read(key, store: store, timeZone: clock.timeZone) else { return "{}" }
                return CoreRead.json(AfterWire(read))
            case "wayplan.best":
                guard let line = (args["polyline"] as? String).flatMap(RouteMatch.decode) else { return badArgs }
                let taken = (args["sport"] as? String).map { SessionMeasures.family(sport: $0) }
                let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)) ?? taken ?? .running
                guard let best = await WayAfter.best(line, family: family, store: store, timeZone: clock.timeZone) else { return "{}" }
                return CoreRead.json(BestWire(seconds: best.seconds, session: best.session, valueText: "\(RaceUnits.clock(best.seconds)), \(StudioDateText.dayOfMonth(best.day))"))
            case "wayplan.families":
                return CoreRead.json(RoutePlan.families.map(CoreOwnRoutes.FamilyWire.init))
            case "wayplan.pace":
                guard let family = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)) else { return badArgs }
                var out: [String: Double] = [:]
                out["metersPerSecond"] = try await RouteSuggestions.easySpeed(family, store: store, now: clock.now, timeZone: clock.timeZone)
                return CoreRead.json(out)
            case "wayplan.edit":
                var plan = RoutePlan()
                if let raw = args["plan"] {
                    guard let read: RoutePlan = CoreMeasures.decode(raw) else { return badArgs }
                    plan = read
                }
                if let action = args["action"] as? String {
                    guard let edit = edit(action, args, number) else { return badArgs }
                    plan = plan.applying(edit)
                }
                if let folder, args["straight"] as? Bool != true { plan = await RoutePaths.fill(plan, folder: folder) }
                plan.fillStraight()
                return CoreRead.json(wire(plan, pace: await pacer(plan.family), folder: folder))
            case "wayplan.open":
                guard let id = args["id"] as? String else { return badArgs }
                guard let r = try await PlannedRouteBook.route(id, store: store) else { throw PlannedRouteBook.Refusal.notFound }
                return CoreRead.json(OpenWire(id: r.id, name: r.name, state: wire(r.plan, pace: await pacer(r.plan.family), folder: folder)))
            case "wayplan.save":
                guard let plan: RoutePlan = CoreMeasures.decode(args["plan"]) else { return badArgs }
                let r = try await PlannedRouteBook.save(plan, name: args["name"] as? String ?? "", id: args["id"] as? String, store: store, now: clock.now)
                return CoreRead.json(["id": r.id])
            case "wayplan.delete":
                guard let id = args["id"] as? String else { return badArgs }
                try await PlannedRouteBook.delete(id, store: store)
                return #"{"ok":true}"#
            case "wayplan.bring":
                guard let file = path("file"), let family = PlannedDay.Family(rawValue: args["family"] as? String ?? "running") else { return badArgs }
                guard let data = try? Data(contentsOf: file) else { throw PlannedRouteBook.Refusal.file }
                let r = try await PlannedRouteBook.bring(data, fileName: args["name"] as? String ?? "", family: family, store: store, now: clock.now)
                return CoreRead.json(["id": r.id])
            case "wayplan.bringAll":
                guard let files = args["files"] as? [[String: Any]], let family = PlannedDay.Family(rawValue: args["family"] as? String ?? "running") else { return badArgs }
                var ids: [String] = [], failed = 0
                for f in files {
                    guard let place = f["file"] as? String, place.hasPrefix("/"), let data = try? Data(contentsOf: URL(fileURLWithPath: place)) else { failed += 1; continue }
                    do {
                        let r = try await PlannedRouteBook.bring(data, fileName: f["name"] as? String ?? "", family: family, store: store, now: clock.now)
                        if !ids.contains(r.id) { ids.append(r.id) }
                    } catch is PlannedRouteBook.Refusal { failed += 1 }
                }
                return CoreRead.json(BroughtWire(ids: ids, noteTexts: RoutePlanText.brought(ids.count, failed: failed).map(CorePhrase.text)))
            case "wayplan.split":
                guard let plan: RoutePlan = CoreMeasures.decode(args["plan"]), let index = (args["index"] as? NSNumber)?.intValue else { return badArgs }
                let parts = try await PlannedRouteBook.split(plan, at: index, name: args["name"] as? String ?? "", store: store, now: clock.now)
                return CoreRead.json(BroughtWire(ids: parts.map(\.id), noteTexts: []))
            case "wayplan.file":
                guard let id = args["id"] as? String else { return badArgs }
                let title = args["title"] as? String ?? ""
                guard let out = path("path") ?? path("directory")?.appendingPathComponent(PlannedRouteBook.fileName(title)) else { return badArgs }
                guard let data = try await PlannedRouteBook.gpx(id, whole: args["whole"] as? Bool ?? false, title: title, store: store, now: clock.now, timeZone: clock.timeZone) else {
                    return CoreRead.json(["error": "nothing", "text": CorePhrase.text(WayText.nothingToShare)])
                }
                try data.write(to: out)
                return CoreRead.json(FileWire(path: out.path))
            case "wayplan.ground":
                guard let folder, let lat = number("lat"), let lon = number("lon"), abs(lat) <= 90, abs(lon) <= 180 else { return badArgs }
                let g = await RoutePaths.ground(around: RouteFix(lat: lat, lon: lon), reach: number("reachM") ?? 2_000, folder: folder)
                return CoreRead.json(GroundWire(roads: g.roads.map(RouteMatch.encode), ways: g.ways.map(RouteMatch.encode)))
            case "wayplan.files":
                if let on = args["hides"] as? Bool { try await RouteFiles.setHides(on, store: store, now: clock.now) }
                return CoreRead.json(FilesWire(hides: try await RouteFiles.hides(store: store), noteText: CorePhrase.text(await RouteFiles.note(store: store))))
            default: return #"{"error":"unknownOp"}"#
            }
        } catch let r as PlannedRouteBook.Refusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(RoutePlanText.refusal(r))])
        } catch let r as WayBook.PlaceRefusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(WayText.refusal(r))])
        } catch {
            return ["wayplan.pace", "wayplan.open", "wayplan.look", "wayplan.before"].contains(op) ? #"{"error":"read"}"# : #"{"error":"write"}"#
        }
    }

    private static func wire(_ p: RoutePlan, pace: RoutePacer?, folder: URL?) -> PlanWire {
        let climb = RoutePlanText.climb(p.climb)
        let seconds = p.pacing(pace)?.seconds
        let hasMap = folder.map { f in p.points.last.map { RoutePaths.covers($0, folder: f) } ?? false } ?? false
        let pieces = p.legs.map { Piece(polyline: RouteMatch.encode($0.line), isStraight: $0.isStraight) }
        return PlanWire(plan: p, points: p.points.map { Point(lat: $0.lat, lon: $0.lon) }, pieces: pieces, polyline: RouteMatch.encode(p.line), shape: p.shape.rawValue, family: p.family.rawValue,
                        meters: p.meters, climbAboutM: RoutePlanText.climbAboutM(p.climb), climbText: CorePhrase.text(climb), seconds: seconds,
                        paceText: CorePhrase.text(pace == nil ? RoutePlanText.paceUnknown : RoutePlanText.paceMethod),
                        noteTexts: RoutePlanText.notes(p).map(CorePhrase.text), isReady: p.isReady, canBeFollowed: p.canBeFollowed, isFull: p.isFull, canReverse: p.canReverse,
                        canSplit: p.points.indices.map(p.canSplit), avoidsSteep: p.avoidsSteep, steepText: hasMap ? CorePhrase.text(RoutePlanText.avoidSteep) : nil,
                        creditText: p.usesMapData ? CorePhrase.text(RouteCredits.line) : nil, hasMapData: hasMap)
    }

    private static func edit(_ action: String, _ args: [String: Any], _ number: (String) -> Double?) -> RoutePlan.Edit? {
        let index = (args["index"] as? NSNumber)?.intValue
        var at: RouteFix?
        if let lat = number("lat"), let lon = number("lon") { at = RouteFix(lat: lat, lon: lon) }
        switch action {
        case "add": return at.map(RoutePlan.Edit.add)
        case "insert":
            guard let at, let index else { return nil }
            return .insert(at, after: index)
        case "move":
            guard let at, let index else { return nil }
            return .move(index, to: at)
        case "remove": return index.map(RoutePlan.Edit.remove)
        case "shape": return (args["shape"] as? String).flatMap(RoutePlan.Shape.init(rawValue:)).map(RoutePlan.Edit.shape)
        case "family": return (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)).map(RoutePlan.Edit.family)
        case "reopen": return .reopen
        case "reverse": return .reverse
        case "avoidSteep": return (args["on"] as? Bool).map(RoutePlan.Edit.avoidSteep)
        default: return nil
        }
    }
}
