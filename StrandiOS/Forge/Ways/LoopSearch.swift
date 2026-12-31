#if os(iOS)
import Observation
import StrandCore
import StrandTraining

/// One search for new loops: the wish, the answer and how it is going. Where the wearer is goes into the answer and nowhere else.
///
/// Analysis migration required: no. Computed when asked for.
@MainActor
@Observable
final class LoopSearch {
    enum Phase: Equatable { case idle, searching, failed, answered }

    /// What the wish is given as.
    enum Measure: String, CaseIterable { case distance, time }

    var sport = LoopWish.Sport.running
    /// In whole kilometres or miles, as the wearer reads distances.
    var length = 8.0
    var measure = Measure.distance
    var minutes = 45.0
    static let times = 20.0...240.0
    var ground = LoopWish.Ground.any
    var hills = LoopWish.Hills.any
    private(set) var phase = Phase.idle
    private(set) var result: LoopRoutes.Result?
    private(set) var place: WhereIAm.Answer?
    /// The last search already had the longer time.
    private(set) var wasLonger = false
    @ObservationIgnored private let finder = WhereIAm()

    /// The lengths there are loops for.
    var lengths: ClosedRange<Double> {
        let range = LoopWish.range(sport), unit = RaceUnits.unitM
        return (range.lowerBound / unit).rounded(.up)...(range.upperBound / unit).rounded(.down)
    }

    func keepLengthPossible() { length = min(max(length, lengths.lowerBound), lengths.upperBound) }

    private var wish: LoopRoutes.Ask {
        measure == .distance ? .own(sport, meters: length * RaceUnits.unitM, seconds: nil, ground, hills) : .own(sport, meters: nil, seconds: minutes * 60, ground, hills)
    }

    func find(for session: StudioSession?, longer: Bool = false, looser: Bool = false, repo: Repository) async {
        guard phase != .searching else { return }
        phase = .searching
        let at = await finder.ask()
        place = at
        guard case .here(let here) = at else { phase = .idle; return }
        do {
            guard let store = await repo.storeHandle() else { phase = .failed; return }
            let ask = session.map(LoopRoutes.Ask.session) ?? wish
            result = try await LoopRoutes.read(ask, from: here, search: .init(longer: longer, looser: looser), folder: RegionShelf.folder, store: store, now: WaysClock.now, timeZone: .current)
            wasLonger = longer
            phase = .answered
        } catch {
            phase = .failed
        }
    }
}
#endif
