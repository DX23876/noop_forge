import Foundation

// MARK: - A way that was taken, section by section, against even effort
//
// The even effort is that of `RoutePacing`; what was needed comes from the times on the way itself (`RouteGhost`). Whoever was fast that day was
// fast everywhere, so the two findings compare parts of the way with each other and not with the clock.
//
// Analysis migration required: no. Computed when shown.

public struct RouteReview: Equatable, Sendable {
    public struct Section: Equatable, Sendable, Identifiable {
        /// As `RoutePacing` has it, its metres those of the way.
        public var section: RoutePacing.Section
        public var seconds: Double
        /// Below 0: quicker than even effort at the usual pace.
        public var difference: Double?
        public var id: Int { section.id }
    }

    /// How one part of the way went beside the other.
    public enum Compared: String, Codable, CaseIterable, Sendable { case harder, even, easier }

    public var meters: Double
    public var seconds: Double
    /// At even effort at the usual pace. nil without one.
    public var usualSeconds: Double?
    /// Empty without heights.
    public var sections: [Section]
    /// The climbs beside the rest. nil without climbs or a rest long enough to compare.
    public var climbs: Compared?
    /// The second half beside the first. nil without a usual pace or on a short way.
    public var secondHalf: Compared?

    /// Assumptions: a difference below this is within what heights and positions get wrong, and a part shorter than this says nothing.
    static let evenShare = 0.05, leastS = 120.0

    public init(_ ghost: RouteGhost, pacing: RoutePacing?) {
        meters = ghost.meters
        seconds = ghost.totalS
        let own = pacing?.sections ?? []
        let length = own.last?.endM ?? pacing?.meters ?? 0
        let scale = length > 0 ? ghost.meters / length : 1
        usualSeconds = own.last?.endS ?? pacing?.seconds
        sections = own.map { s in
            var here = s
            here.startM = s.startM * scale
            here.endM = s.endM * scale
            let took = ghost.seconds(at: here.endM) - ghost.seconds(at: here.startM)
            return Section(section: here, seconds: took, difference: s.seconds.map { took - $0 })
        }
        let up = sections.filter { $0.section.kind == .climb }, rest = sections.filter { $0.section.kind != .climb }
        climbs = Self.compared(Self.sums(up), with: Self.sums(rest))
        if let usual = usualSeconds, let pacing, let half = pacing.seconds(at: length / 2) {
            let took = ghost.seconds(at: ghost.meters / 2) - ghost.seconds(at: 0)
            secondHalf = Self.compared((seconds - took, usual - half), with: (took, half))
        }
    }

    private static func sums(_ parts: [Section]) -> (took: Double, usual: Double) {
        var took = 0.0, usual = 0.0
        for p in parts { took += p.seconds; usual += p.section.seconds ?? 0 }
        return (took, usual)
    }

    static func compared(_ a: (took: Double, usual: Double), with b: (took: Double, usual: Double)) -> Compared? {
        guard min(a.took, b.took) >= leastS, min(a.usual, b.usual) >= leastS else { return nil }
        let share = (a.took / a.usual) / (b.took / b.usual)
        if share <= 1 - evenShare { return .harder }
        return share >= 1 + evenShare ? .easier : .even
    }
}
