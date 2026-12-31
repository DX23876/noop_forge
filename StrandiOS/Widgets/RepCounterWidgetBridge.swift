#if os(iOS)
import Foundation
import StrandCore
import StrandTraining
import WhoopStore
import WidgetKit

/// The app's half of the quick counter's widget: publishes the counts and stores a tap under the tap's own token.
@MainActor
enum RepCounterWidgetBridge {
    private static weak var repository: Repository?

    /// Called once at launch, before iOS may run the widget's intent in a process it started for it.
    static func install(repo: Repository) {
        repository = repo
        RepCounterActions.tap = { move, token in await tap(move: move, token: token) }
    }

    static func refresh(repo: Repository) async { await publish(repo: repo, spent: nil) }

    private static func tap(move id: String, token: String) async {
        guard let repo = repository, let store = await repo.storeHandle(), let move = RepMove(rawValue: id),
              let row = RepCounterWidgetSnapshot.load()?.rows.first(where: { $0.id == id }), row.token == token else {
            // An older drawing: show what is counted instead of counting again.
            WidgetCenter.shared.reloadTimelines(ofKind: RepCounterWidgetSnapshot.widgetKind)
            return
        }
        // Not stored: the row keeps its token, so the same tap can be made again.
        guard (try? await RepCounterBook.log(move, reps: row.amount, token: token, store: store, now: Int(Date().timeIntervalSince1970), timeZone: .current)) != nil
        else { return }
        await publish(repo: repo, spent: token)
    }

    private static func publish(repo: Repository, spent: String?) async {
        guard let store = await repo.storeHandle() else { return }
        let page = RepCounterPage.make(await RepCounterBook.board(store, now: Int(Date().timeIntervalSince1970), timeZone: .current))
        RepCounterModel.shared.take(page)
        let tokens = Dictionary((RepCounterWidgetSnapshot.load()?.rows ?? []).map { ($0.id, $0.token) }, uniquingKeysWith: { a, _ in a })
        let rows = page.rows.map { r -> RepCounterWidgetSnapshot.Row in
            var token = tokens[r.id] ?? UUID().uuidString
            if token == spent { token = UUID().uuidString }
            return .init(id: r.id, name: r.name, symbol: r.symbol, total: r.total, target: r.target, amount: r.amount, line: r.line, spoken: r.spoken, used: r.used, token: token)
        }
        let snapshot = RepCounterWidgetSnapshot(rows: rows, validUntil: Date(timeIntervalSince1970: TimeInterval(page.validUntil)))
        if snapshot.save() { WidgetCenter.shared.reloadTimelines(ofKind: RepCounterWidgetSnapshot.widgetKind) }
    }
}
#endif
