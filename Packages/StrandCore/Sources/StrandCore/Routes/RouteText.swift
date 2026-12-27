// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-endurance-strings.md until the catalogue has them)
import Foundation
import StrandTraining

/// The words of best times and stretches, English as the key (`CatalogPhrase`).
public enum RouteText {
    public static func distance(_ meters: Double) -> CatalogPhrase {
        if abs(meters - 1_609.344) < 1 { return CatalogPhrase("routes.distance.mile", "1 mile") }
        if abs(meters - RunTime.halfM) < 1 { return CatalogPhrase("routes.distance.half", "Half marathon") }
        if abs(meters - RunTime.marathonM) < 1 { return CatalogPhrase("routes.distance.marathon", "Marathon") }
        return CatalogPhrase("routes.distance.km", "%lld km", [.int(Int((meters / 1_000).rounded()))])
    }

    /// The best time of all, on the page Endurance.
    public static func fastest(_ seconds: Double, distance: String) -> CatalogPhrase {
        CatalogPhrase("routes.headline.first", "%@ in %@, your fastest so far", [.text(distance), .text(RunningText.clock(seconds))])
    }

    /// On a workout's page. `distance` is `distance(_:)` in the app's language.
    public static func headline(_ b: RouteBook.SessionBest, distance: String) -> CatalogPhrase? {
        let time = CatalogPhrase.Argument.text(RunningText.clock(b.mark.seconds)), what = CatalogPhrase.Argument.text(distance)
        switch b.place {
        case 1: return fastest(b.mark.seconds, distance: distance)
        case 2: return CatalogPhrase("routes.headline.second", "%@ in %@, your second fastest", [what, time])
        case 3: return CatalogPhrase("routes.headline.third", "%@ in %@, your third fastest", [what, time])
        default: return nil
        }
    }

    /// Under the list of best times.
    public static let method = CatalogPhrase("routes.method", "Found inside your recorded routes. Pauses count, and jumps in the position are left out.")
    /// When some sessions have a route without times.
    public static func withoutTimes(_ n: Int) -> CatalogPhrase? {
        n > 0 ? CatalogPhrase("routes.withoutTimes", "%lld sessions have a route without times. They are only on the map.", [.int(n)]) : nil
    }
    public static let noBests = CatalogPhrase("routes.empty", "No best times yet. Record a session with a route.")
    public static let noStretches = CatalogPhrase("routes.stretches.empty", "No stretch yet. A way you use four times appears here, or mark one yourself on a session.")
    /// How often a stretch was used.
    public static func passes(_ n: Int) -> CatalogPhrase {
        switch n {
        case 0: return CatalogPhrase("routes.stretch.passes.none", "Not used yet. The next session over it counts.")
        case 1: return CatalogPhrase("routes.stretch.passes.one", "Used once")
        default: return CatalogPhrase("routes.stretch.passes", "Used %lld times", [.int(n)])
        }
    }
    /// The last time over a stretch against the one before; nil for a single one.
    public static func sincePrevious(_ seconds: Double?) -> CatalogPhrase? {
        guard let seconds else { return nil }
        let time = CatalogPhrase.Argument.text(RunningText.clock(abs(seconds)))
        if abs(seconds) < 1 { return CatalogPhrase("routes.stretch.same", "Last time as fast as the time before.") }
        return seconds < 0 ? CatalogPhrase("routes.stretch.faster", "Last time %@ faster than the time before.", [time])
            : CatalogPhrase("routes.stretch.slower", "Last time %@ slower than the time before.", [time])
    }
    public static let foundName = CatalogPhrase("routes.stretch.found", "A way you use often")

    public static func refusal(_ r: RouteBook.StretchRefusal) -> CatalogPhrase {
        switch r {
        case .noName: return CatalogPhrase("routes.refusal.noName", "Give the stretch a name.")
        case .length: return CatalogPhrase("routes.refusal.length", "A stretch is between 300 m and 60 km long.")
        case .noRoute: return CatalogPhrase("routes.refusal.noRoute", "This session has no route.")
        }
    }
}
