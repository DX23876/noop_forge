#if os(iOS)
import Foundation
import StrandCore
import WhoopStore
import WidgetKit

/// The app's half of the Log widget and the log Shortcuts: publishes the tiles from the core's `QuickLog.board` and
/// stores a tap in the store that owns the entry (water in the day's water, coffee in the coffee log, everything else
/// in the journal), each under the tap's own token, so a tap delivered twice is one entry.
@MainActor
enum QuickLogWidgetBridge {
    private static weak var repository: Repository?

    /// Called once at launch, before iOS may run a widget's intent in a background-launched process.
    static func install(repo: Repository) {
        repository = repo
        QuickLogActions.log = { id, token, scale in await tap(id: id, token: token, scale: scale) }
    }

    /// Rebuilds the tiles from the store. Called when the app comes to the front or leaves it, so an entry made in the
    /// app shows on the widget too.
    static func refresh(repo: Repository) async { await publish(repo: repo, spent: nil) }

    private static func tap(id: String, token: String, scale: Int?) async {
        guard let repo = repository, let shown = QuickLogWidgetSnapshot.load(),
              let tile = shown.tiles.first(where: { $0.id == id }) ?? shown.morning.flatMap({ $0.id == id ? $0 : nil }) else { return }
        // Another face right after the first corrects the mood; it replaces, so it needs no pause.
        guard QuickLog.counts(token: token, current: tile.token,
                              loggedAt: scale == nil ? tile.loggedAt.map { Int($0.timeIntervalSince1970) } : nil) else {
            // An older drawing of the tile: show what is logged already instead of logging again.
            WidgetCenter.shared.reloadTimelines(ofKind: QuickLogWidgetSnapshot.widgetKind)
            return
        }
        // Not stored: the tile keeps its token and shows no tick, so the same tap can be made again.
        guard await store(repo: repo, id: id, token: token, amount: tile.amount, unit: tile.unit, scale: scale) != nil else { return }
        await publish(repo: repo, spent: token)
    }

    /// The Control Center button: the widget's water tile, tapped as it stands now, so two quick presses are one cup here
    /// as there. Nothing happens while water is switched off.
    static func tapWater() async {
        guard let repo = repository else { return }
        await refresh(repo: repo)
        guard let tile = QuickLogWidgetSnapshot.load()?.tiles.first(where: { $0.id == QuickLog.water }) else { return }
        await tap(id: QuickLog.water, token: tile.token, scale: nil)
    }

    /// One entry into the store that owns it. Nil when nothing could be stored; a token stored before answers with a
    /// receipt that says so.
    @discardableResult
    static func store(repo: Repository, id: String, token: String, amount: Double?, unit: String?, scale: Int?,
                      at now: Date = Date()) async -> QuickLog.Receipt? {
        if id == QuickLog.water {
            let day = HydrationRead.day(of: now)
            guard await repo.storeHydration(amountMl: Int((amount ?? 0).rounded()), day: day, at: now,
                                            entryId: UUID(uuidString: token)) else { return nil }
            return QuickLog.Receipt(logged: true, day: day, at: Int(now.timeIntervalSince1970), change: .init(added: [], replaced: []))
        }
        guard let store = await repo.storeHandle() else { return nil }
        // The journal first, awaited: a process iOS started for this tap may be put to sleep right after it.
        guard let receipt = try? await QuickLog.log(store: store, id: id, token: token, amount: amount, unit: unit,
                                                    scale: scale, at: now) else { return nil }
        if id == QuickLog.coffee, let intake = UUID(uuidString: token) {
            CaffeineLogStore.shared.log(at: now, mg: amount, id: intake)
        }
        repo.journalWritten(day: receipt.day, answersDay: id == QuickLog.mood)
        return receipt
    }

    /// Everything one tap can log now, for the widget and the Shortcuts' lists.
    static func board(repo: Repository) async -> QuickLog.Board? {
        guard let store = await repo.storeHandle() else { return nil }
        let drink = UserDefaults.standard.bool(forKey: HydrationStore.enabledKey)
            ? WaterText.quickLog() : nil
        return await QuickLog.board(reader: repo.storeReader(store), languageTag: JournalLanguage.tag, water: drink)
    }

    /// `spent` is the token just stored; its tile gets a new one.
    private static func publish(repo: Repository, spent: String?) async {
        guard let board = await board(repo: repo) else { return }
        let before = QuickLogWidgetSnapshot.load()
        let tokens = Dictionary(((before?.tiles ?? []) + [before?.morning].compactMap { $0 }).map { ($0.id, $0.token) }, uniquingKeysWith: { a, _ in a })
        let lastDrink = repo.hydrationEntries(day: board.day).map(\.loggedAt).max()
        func tile(_ item: QuickLog.Item, name: String? = nil) -> QuickLogWidgetSnapshot.Tile {
            let known = tokens[item.id]
            return .init(id: item.id, name: name ?? item.outsideName, detail: item.detail, symbol: item.symbol, amount: item.amount,
                         unit: item.unit, faces: item.steps.map { .init(value: $0.value, emoji: $0.emoji, word: $0.word) },
                         loggedAt: item.id == QuickLog.water ? lastDrink
                            : item.loggedAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                         logged: item.logged, tally: item.tally, scale: item.scale,
                         token: known == nil || known == spent ? UUID().uuidString : known ?? UUID().uuidString)
        }
        let snapshot = QuickLogWidgetSnapshot(tiles: board.items.map { tile($0) },
                                              validUntil: Date(timeIntervalSince1970: TimeInterval(board.validUntil)),
                                              morning: board.morning.map { tile($0, name: String(localized: "How did you sleep?")) },
                                              morningUntil: board.morningUntil.map { Date(timeIntervalSince1970: TimeInterval($0)) })
        if snapshot.save() {
            WidgetCenter.shared.reloadTimelines(ofKind: QuickLogWidgetSnapshot.widgetKind)
            QuickActionsBridge.reload(QuickControlState.waterKind)
        }
    }
}
#endif
