#if os(iOS)
import Observation
import StrandCore
import StrandTraining

/// The own routes that fit one planned session. Where the wearer is, once told, stays here as long as the sheet is open.
///
/// Analysis migration required: no. Computed when shown.
@MainActor
@Observable
final class RoutesThatFitModel {
    private(set) var result: OwnRoutes.Result?
    private(set) var failed = false
    private(set) var place: WhereIAm.Answer?
    private(set) var isAsking = false
    @ObservationIgnored private let finder = WhereIAm()
    @ObservationIgnored private var asked: StudioSession?

    /// Called from the row's body on every pass, reads once per session. The row draws nothing until it knows something, and SwiftUI
    /// never runs a `.task` on nothing.
    func request(_ session: StudioSession, repo: Repository) {
        guard session != asked else { return }
        asked = session
        Task { await read(session, repo: repo) }
    }

    func read(_ session: StudioSession, repo: Repository) async {
        do {
            guard let store = await repo.storeHandle() else { failed = true; return }
            var near: RouteFix?
            if case .here(let here) = place { near = here }
            let read = try await RouteSuggestions.read(.session(session), near: near, store: store, now: WaysClock.now, timeZone: .current)
            guard !Task.isCancelled, asked == nil || asked == session else { return }
            result = read
            failed = false
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    func askWhere(_ session: StudioSession, repo: Repository) async {
        guard !isAsking else { return }
        isAsking = true
        place = await finder.ask()
        await read(session, repo: repo)
        isAsking = false
    }

    /// There is something to say: no row for a session without a way, and none for somebody who never recorded one.
    var isShown: Bool { result.map { $0.missing != .noSession && $0.missing != .noRoutes } ?? failed }
}
#endif
