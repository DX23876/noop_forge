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

    var sport = LoopWish.Sport.running
    /// In whole kilometres or miles, as the wearer reads distances.
    var length = 8.0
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

    func find(for session: StudioSession?, longer: Bool = false, looser: Bool = false, repo: Repository) async {
        guard phase != .searching else { return }
        phase = .searching
        let at = await finder.ask()
        place = at
        guard case .here(let here) = at else { phase = .idle; return }
        do {
            guard let store = await repo.storeHandle() else { phase = .failed; return }
            let ask = session.map(LoopRoutes.Ask.session) ?? .own(sport, meters: length * RaceUnits.unitM, seconds: nil, ground, hills)
            result = try await LoopRoutes.read(ask, from: here, search: .init(longer: longer, looser: looser), folder: RegionShelf.folder, store: store, now: WaysClock.now, timeZone: .current)
            wasLonger = longer
            phase = .answered
        } catch {
            phase = .failed
        }
    }
}
#endif
