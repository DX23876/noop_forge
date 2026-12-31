// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining

// RouteRegionHost.swift: where the list of regions and their files lie, for both phones.
//
// Nothing is published yet: publishing is the owner's decision, each time. Until then there is no address, both phones say so,
// and neither asks anybody for anything. Setting `list` is all it takes; the pages follow.
//
// Analysis migration required: no.

public enum RouteRegionHost {
    /// The list `Tools/RouteRegions/scripts/region_list.py` writes, with the files beside it. nil while nothing is published.
    public static let list: URL? = nil

    /// A list is a few hundred bytes a region: more than this is not one.
    public static let mostListBytes = 2_000_000

    /// Where the file of a region lies.
    public static func file(_ entry: RouteRegions.Entry, list: URL) -> URL { list.deletingLastPathComponent().appendingPathComponent(entry.file) }

    /// Whether map data is so old that the page says so: more than a year. A day that cannot be read is not called old.
    public static func isOld(_ date: String?, today: String) -> Bool { date.flatMap { StudioDay.days(from: $0, to: today) }.map { $0 > 365 } ?? false }
}

/// The words around loading. The question before a file is `RouteRegionText.ask`.
public enum RouteRegionHostText {
    public static let notYet = CatalogPhrase("regions.notYet", "Forge has no map data to load yet. Until there is some, no new routes can be worked out here.")
    public static let notYetNext = CatalogPhrase("regions.notYet.next", "Your own routes need none. Those that fit stand in every planned run and ride. You can also set a route yourself, point by point.")
    /// Beside the question before the list and before a file.
    public static func servedBy(_ host: String) -> CatalogPhrase { CatalogPhrase("regions.servedBy", "It comes from %@.", [.text(host)]) }
    /// Before the list itself is loaded.
    public static let look = CatalogPhrase("regions.look", "Loading the list tells the server your internet address. It is not told where you are.")
    public static let old = CatalogPhrase("regions.old", "This map data is more than a year old. Ways may have changed since.")
    public static let noNetwork = CatalogPhrase("regions.noNetwork", "That did not load. Check your internet connection and try again.")
}
