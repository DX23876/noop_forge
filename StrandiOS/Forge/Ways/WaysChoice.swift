#if os(iOS)
import StrandTraining

/// What the map of all ways shows: one sport or all, one year or all.
struct WaysChoice: Hashable {
    var family: PlannedDay.Family?
    var year: Int?

    var families: Set<PlannedDay.Family>? { family.map { [$0] } }

    /// "Cycling, 2026", "All sports, all years".
    var words: String {
        [family.map(StudioKind.name) ?? String(localized: "All sports"), year.map(String.init) ?? String(localized: "all years")].joined(separator: ", ")
    }
}
#endif
