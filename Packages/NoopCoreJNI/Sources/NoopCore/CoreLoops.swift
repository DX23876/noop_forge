import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// Loops without network and the regions of map data on Android: `loops.*` over `LoopRoutes`, `regions.*` over `RouteRegions`.
///
/// `folder` is a private folder of the app that backups leave out (`noBackupFilesDir`). Nothing here goes online: the host loads the list and the file, and only after
/// the wearer said yes to `askText`.
@MainActor
enum CoreLoops {
    struct LoopWire: Encodable { var loop: LoopRoutes.Suggestion; var polyline: String; var climbText: String; var terrainText: String; var groundText: String; var noteTexts: [String], knownText: String? }
    struct TurnedWire: Encodable { var turned: OwnRoutes.Turned, polyline: String, usesText: String, family: String? }
    /// Own ways where there is no loop (`LoopRoutes.Own`).
    struct OwnWire: Encodable {
        var routes: [CoreRouteSuggestions.SuggestionWire], turned: [TurnedWire], missingText: String?
        var titleText = CorePhrase.text(LoopText.ownInstead), turnsAfterText = CorePhrase.text(LoopText.turnsAfter), whyTurnedText = CorePhrase.text(LoopText.turned)
        var shapeText = CorePhrase.text(RoutePlanText.shape(.outAndBack))
        init(_ o: LoopRoutes.Own, forToday: Bool) {
            routes = o.routes.map { CoreRouteSuggestions.SuggestionWire($0, nil) }
            turned = o.turned.map { t in
                var bare = t
                bare.line = []
                return TurnedWire(turned: bare, polyline: RouteMatch.encode(t.line), usesText: CorePhrase.text(WayText.uses(t.times)),
                                  family: t.sessionId.split(separator: "|", maxSplits: 2).last.map { SessionMeasures.family(sport: String($0)).rawValue })
            }
            missingText = o.missing.map { CorePhrase.text(LoopText.missingOwn($0, forToday: forToday)) }
        }
    }
    struct OfferWire: Encodable { var id: LoopRoutes.Offer; var text: String }
    struct Wire: Encodable {
        var wish: LoopWish?
        var loops: [LoopWire]
        var missing: LoopRoutes.Missing?, missingText: String?
        var own: OwnWire?
        var isUnfinished: Bool, unfinishedText: String?
        var offers: [OfferWire]
        var brokenTexts: [String]
        var shortestM: Double?, longestM: Double?
        var region: String?, date: String?
        /// Set when the map data is more than a year old.
        var oldText: String?
        var title = CorePhrase.text(LoopText.title), methodText = CorePhrase.text(LoopText.method), careText = CorePhrase.text(LoopText.care), climbMethodText = CorePhrase.text(LoopText.climbMethod)
        var creditText = CorePhrase.text(RouteCredits.line), creditUrl = RouteCredits.copyright
    }
    struct Choice: Encodable { var id: String, text: String }
    struct Range: Encodable { var shortestM: Double, longestM: Double }
    struct ChoicesWire: Encodable {
        /// The words above and below the choices, there before anything is searched.
        var title = CorePhrase.text(LoopText.title), methodText = CorePhrase.text(LoopText.method)
        /// The same while no map data is on the phone.
        var wishTitle = CorePhrase.text(LoopText.wishTitle), wishMethodText = CorePhrase.text(LoopText.wishMethod), wishFindText = CorePhrase.text(LoopText.wishFind)
        var ground = LoopWish.Ground.allCases.map { Choice(id: $0.rawValue, text: CorePhrase.text(LoopText.choice($0))) }
        var hills = LoopWish.Hills.allCases.map { Choice(id: $0.rawValue, text: CorePhrase.text(LoopText.choice($0))) }
        var ranges = Dictionary(uniqueKeysWithValues: LoopWish.Sport.allCases.map { s in (s.rawValue, Range(shortestM: LoopWish.range(s).lowerBound, longestM: LoopWish.range(s).upperBound)) })
    }
    /// `address`: where the file lies; none while nothing is published.
    struct RowWire: Encodable { var row: RouteRegions.Row; var name: String; var megabytes: Int; var stateText: String; var askText: String; var address: String? }
    struct RowsWire: Encodable { var title = CorePhrase.text(RouteRegionText.title), introText = CorePhrase.text(RouteRegionText.intro); var regions: [RowWire] }
    struct InstalledWire: Encodable { var region: RouteRegions.Installed; var problemText: String? }
    /// Where the list of regions lies. Without an `address` nothing is published yet, and the page says `notYetText`.
    struct HostWire: Encodable {
        var address = RouteRegionHost.list?.absoluteString, name = RouteRegionHost.list?.host, mostListBytes = RouteRegionHost.mostListBytes
        var notYetText = CorePhrase.text(RouteRegionHostText.notYet), nextText = CorePhrase.text(RouteRegionHostText.notYetNext), lookText = CorePhrase.text(RouteRegionHostText.look)
        var servedByText = RouteRegionHost.list?.host.map { CorePhrase.text(RouteRegionHostText.servedBy($0)) }, noNetworkText = CorePhrase.text(RouteRegionHostText.noNetwork)
    }
    struct CreditsWire: Encodable {
        var line = CorePhrase.text(RouteCredits.line), url = RouteCredits.copyright, sources = RouteCredits.sources, licenseText = CorePhrase.text(RouteCredits.license)
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let badArgs = #"{"error":"args"}"#
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        func path(_ key: String) -> URL? { (args[key] as? String).flatMap { $0.hasPrefix("/") ? URL(fileURLWithPath: $0) : nil } }
        let place: RouteFix? = CoreMeasures.decode(args["here"]), language = args["language"] as? String ?? "en"
        if args["here"] != nil, place == nil || !(abs(place!.lat) <= 90) || !(abs(place!.lon) <= 180) { return badArgs }
        switch op {
        case "loops.choices": return CoreRead.json(ChoicesWire())
        case "regions.credits": return CoreRead.json(CreditsWire())
        case "regions.host": return CoreRead.json(HostWire())
        default: break
        }
        guard let folder = path("folder") else { return ["loops.find", "regions.list", "regions.installed", "regions.install", "regions.remove"].contains(op) ? badArgs : #"{"error":"unknownOp"}"# }
        do {
            switch op {
            case "loops.find":
                guard let here = place, let ask = ask(args, number) else { return badArgs }
                let search = LoopRoutes.Search(longer: args["longer"] as? Bool ?? false, looser: args["looser"] as? Bool ?? false)
                // Only for the names of regions that cannot be read; without it their id has to do.
                let names = try list(args)?.regions ?? []
                let clock = CoreClock(args), r = try await LoopRoutes.read(ask, from: here, search: search, folder: folder, store: store, now: clock.now, timeZone: clock.timeZone)
                let sport = r.wish?.sport ?? .running
                let isOld = RouteRegionHost.isOld(r.date, today: WallClock.reading(clock.now, timeZone: clock.timeZone).day)
                return CoreRead.json(Wire(wish: r.wish, loops: r.loops.map { l in
                    var bare = l
                    bare.line = []
                    return LoopWire(loop: bare, polyline: RouteMatch.encode(l.line), climbText: CorePhrase.text(LoopText.climb(l)), terrainText: CorePhrase.text(LoopText.terrain(l.terrain)),
                                    groundText: CorePhrase.text(LoopText.ground(l.ground)), noteTexts: l.notes.map { CorePhrase.text(LoopText.note($0)) },
                                    knownText: l.knownShare.map { CorePhrase.text(LoopText.known($0)) })
                }, missing: r.missing, missingText: r.missing.map { CorePhrase.text(LoopText.missing($0, sport, longer: search.longer)) },
                                          own: r.own.map { OwnWire($0, forToday: args["session"] != nil) },
                                          isUnfinished: r.isUnfinished, unfinishedText: r.isUnfinished && !r.loops.isEmpty ? CorePhrase.text(LoopText.unfinished) : nil,
                                          offers: r.offers.map { OfferWire(id: $0, text: CorePhrase.text(LoopText.offer($0))) },
                                          brokenTexts: r.brokenRegions.map { id in CorePhrase.text(LoopText.broken(names.first { $0.id == id }?.name(language) ?? id)) }, shortestM: r.shortestM, longestM: r.longestM, region: r.region, date: r.date,
                                          oldText: isOld ? CorePhrase.text(RouteRegionHostText.old) : nil))
            case "regions.list":
                guard let list = try list(args) else { return badArgs }
                return CoreRead.json(RowsWire(regions: RouteRegions.rows(list, folder: folder, here: place, language: language).map {
                    RowWire(row: $0, name: $0.entry.name(language), megabytes: RouteRegionText.megabytes($0.entry.bytes), stateText: CorePhrase.text(RouteRegionText.state($0.state)),
                            askText: CorePhrase.text(RouteRegionText.ask($0.entry, language: language)),
                            address: rowAddress($0.entry))
                }))
            case "regions.installed":
                return CoreRead.json(RouteRegions.installed(in: folder).map { InstalledWire(region: $0, problemText: $0.problem.map { CorePhrase.text(RouteRegionText.refusal($0)) }) })
            case "regions.install":
                guard let file = path("file"), let id = args["id"] as? String, let entry = try list(args)?.regions.first(where: { $0.id == id }) else { return badArgs }
                let done = try await Task.detached(priority: .utility) { try RouteRegions.install(file, as: entry, folder: folder) }.value
                return CoreRead.json(InstalledWire(region: done))
            case "regions.remove":
                guard let id = args["id"] as? String else { return badArgs }
                try RouteRegions.remove(id, folder: folder)
                return #"{"ok":true}"#
            default: return #"{"error":"unknownOp"}"#
            }
        } catch let r as RouteRegions.Refusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(RouteRegionText.refusal(r))])
        } catch { return op == "loops.find" ? #"{"error":"read"}"# : #"{"error":"write"}"# }
    }

    private static func rowAddress(_ entry: RouteRegions.Entry) -> String? { RouteRegionHost.list.map { RouteRegionHost.file(entry, list: $0).absoluteString } }

    /// `list` is the text of the list of regions as it was loaded.
    private static func list(_ args: [String: Any]) throws -> RouteRegions.List? { try (args["list"] as? String).map { try RouteRegions.list(Data($0.utf8)) } }

    /// `session`; or `kind` and `family`; or the wearer's own choice with `sport`, `ground` and `hills`. The last two take `meters` or `minutes`.
    private static func ask(_ args: [String: Any], _ number: (String) -> Double?) -> LoopRoutes.Ask? {
        if let raw = args["session"] { return (CoreMeasures.decode(raw) as StudioSession?).map(LoopRoutes.Ask.session) }
        let meters = number("meters"), seconds = number("minutes").map { $0 * 60 }
        guard let length = meters ?? seconds, length.isFinite, length > 0 else { return nil }
        if let kind = args["kind"] {
            guard let k = (kind as? String).flatMap(SessionWay.Kind.init(rawValue:)), let f = (args["family"] as? String).flatMap(PlannedDay.Family.init(rawValue:)) else { return nil }
            return .kind(k, f, meters: meters, seconds: seconds)
        }
        guard let sport = (args["sport"] as? String).flatMap(LoopWish.Sport.init(rawValue:)), let ground = LoopWish.Ground(rawValue: args["ground"] as? String ?? "any"),
              let hills = LoopWish.Hills(rawValue: args["hills"] as? String ?? "any") else { return nil }
        return .own(sport, meters: meters, seconds: seconds, ground, hills)
    }
}
