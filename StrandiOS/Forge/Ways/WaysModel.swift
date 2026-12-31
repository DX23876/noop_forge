#if os(iOS)
import Observation
import StrandCore
import StrandTraining
import WhoopStore

/// What the page "Your ways" has read. What was read before stays while something else is read, also when that fails.
///
/// Analysis migration required: no. Reads only.
@MainActor
@Observable
final class WaysModel {
    var choice = WaysChoice()
    private(set) var page: WayBook.Page?
    private(set) var own: OwnRouteBook.Page?
    /// The routes as the list sorts them, and each as its row shows it.
    private(set) var items: [RouteShelf.Item] = []
    private(set) var shown: [String: ShownWay] = [:]
    private(set) var mapFailed = false
    private(set) var ownFailed = false

    /// Nothing was ever recorded with a route or planned, and no race has a course.
    var isEmpty: Bool { page?.years.isEmpty == true && own?.routes.isEmpty == true && own?.courses.isEmpty == true && own?.planned.isEmpty == true }

    /// One line in twenty metres is enough for a card; the large map asks for more as it is zoomed in.
    static let cardDetailM = 20.0

    func loadMap(_ repo: Repository) async {
        let asked = choice
        do {
            guard let store = await repo.storeHandle() else { mapFailed = true; return }
            let read = try await WayBook.page(store: store, families: asked.families, year: asked.year, detailM: Self.cardDetailM, now: WaysClock.now, timeZone: .current)
            // Another choice was made meanwhile: its own read follows.
            guard asked == choice, !Task.isCancelled else { return }
            page = read
            mapFailed = false
        } catch {
            if asked == choice, !Task.isCancelled { mapFailed = true }
        }
    }

    func loadOwn(_ repo: Repository) async {
        do {
            guard let store = await repo.storeHandle() else { ownFailed = true; return }
            let read = try await OwnRouteBook.page(store: store, now: WaysClock.now, timeZone: .current)
            let ways: [ShownWay] = read.planned.map { ShownWay($0) } + read.courses.map { ShownWay($0) } + read.routes.map { ShownWay($0) }
            items = RouteShelf.items(read) { StudioKind.name($0) }
            shown = Dictionary(ways.map { ($0.id, $0) }) { first, _ in first }
            own = read
            ownFailed = false
        } catch {
            if !Task.isCancelled { ownFailed = true }
        }
    }
}

#endif
