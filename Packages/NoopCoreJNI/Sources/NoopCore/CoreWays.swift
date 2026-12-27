import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The map of all ways and the private places on Android: every `ways.*` operation over the shared `WayBook`.
@MainActor
enum CoreWays {
    struct PageWire: Encodable {
        var page: WayBook.Page
        /// Where most of the ways lie: what the map opens on.
        var usualBounds: [Double]?
        /// `page.families` with their words.
        var families: [CoreOwnRoutes.FamilyWire]
        var emptyText: String?
        /// What the thinnest and the thickest line of the legend stand for.
        var onceText = CorePhrase.text(WayText.uses(1)), mostText: String
    }
    /// A place as the screen needs it; the hidden shift stays in the store.
    struct PlaceWire: Encodable {
        var id: String, name: String, lat: Double, lon: Double, radiusM: Double
        init(_ p: PrivacyPlace) { id = p.id; name = p.name; lat = p.lat; lon = p.lon; radiusM = p.radiusM }
    }
    struct PlacesWire: Encodable {
        var places: [PlaceWire]
        /// Places that cannot be read: nothing is shared until they are removed (`ways.deletePlace`) and marked again.
        var unreadableIds: [String], unreadableText: String?
        var minRadiusM = PrivacyPlace.radii.lowerBound, maxRadiusM = PrivacyPlace.radii.upperBound, usualRadiusM = PrivacyPlace.usualRadiusM
        var text = CorePhrase.text(WayText.privacy), limitText = CorePhrase.text(WayText.privacyLimit)
    }
    struct SharedWire: Encodable {
        var polylines: [String]
        /// The length of what is shown: the distance to print beside the line.
        var shownMeters: Double
        var emptyText: String?
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        let badArgs = #"{"error":"args"}"#
        do {
            switch op {
            case "ways.map":
                let families = (args["families"] as? [String]).map { Set($0.compactMap(PlannedDay.Family.init(rawValue:))) }
                let page = try await WayBook.page(store: store, families: families, year: (args["year"] as? NSNumber)?.intValue,
                                                  detailM: number("detailM") ?? 5, forSharing: args["forSharing"] as? Bool ?? false, now: clock.now, timeZone: clock.timeZone)
                let empty = page.map.lines.isEmpty ? (page.years.isEmpty ? WayText.empty : WayText.emptyFilter) : nil
                return CoreRead.json(PageWire(page: page, usualBounds: page.map.usualBounds, families: page.families.map(CoreOwnRoutes.FamilyWire.init), emptyText: empty.map(CorePhrase.text), mostText: CorePhrase.text(WayText.uses(page.map.maxUses))))
            case "ways.places":
                let unreadable = try await WayBook.unreadablePlaces(store: store)
                return CoreRead.json(PlacesWire(places: try await WayBook.readablePlaces(store: store).map(PlaceWire.init), unreadableIds: unreadable,
                                                unreadableText: unreadable.isEmpty ? nil : CorePhrase.text(WayText.refusal(.unreadable))))
            case "ways.savePlace":
                guard let lat = number("lat"), let lon = number("lon") else { return badArgs }
                return CoreRead.json(PlaceWire(try await WayBook.savePlace(id: args["id"] as? String, name: args["name"] as? String ?? "", lat: lat, lon: lon,
                                                                           radiusM: number("radiusM") ?? PrivacyPlace.usualRadiusM, store: store, now: clock.now)))
            case "ways.deletePlace":
                guard let id = args["id"] as? String else { return badArgs }
                try await WayBook.deletePlace(id, store: store, now: clock.now)
                return #"{"ok":true}"#
            case "ways.shareLine":
                guard let line = (args["polyline"] as? String).flatMap(RouteMatch.decode) else { return badArgs }
                let shown = try await WayBook.shared(line, showsEnds: args["showEnds"] as? Bool ?? false, store: store, now: clock.now, timeZone: clock.timeZone,
                                                       toleranceM: number("toleranceM") ?? 5)
                return CoreRead.json(SharedWire(polylines: shown.map(RouteMatch.encode), shownMeters: WayBook.shownMeters(shown), emptyText: shown.isEmpty ? CorePhrase.text(WayText.nothingToShare) : nil))
            default:
                return #"{"error":"unknownOp"}"#
            }
        } catch let r as WayBook.PlaceRefusal {
            return CoreRead.json(["error": r.rawValue, "text": CorePhrase.text(WayText.refusal(r))])
        } catch {
            return #"{"error":"read"}"#
        }
    }
}
