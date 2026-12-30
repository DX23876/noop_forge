import Foundation
import StrandCore
import StrandTraining
import WhoopStore

/// The quick counter on Android (`counter.*`): its page, the card in the plus sheet and the widget.
///
/// Ops, each answered with the page (`RepCounterPage`) and the words: `board` {demo?}; `tap` {move, reps, token} where the
/// same token counts once; `undo` {id}; `change` {move, amount?, target?, first?}, a target of 0 takes it away.
///
/// Analysis migration required: no. Taps and targets are the wearer's own input.
enum CoreRepCounter {
    private struct Wire: Encodable {
        var page: RepCounterPage
        var title = RepCounterText.title.words, subtitle = RepCounterText.subtitle.words, today = RepCounterText.today.words
        var undoText = RepCounterText.undo.words, target = RepCounterText.target.words, noTarget = RepCounterText.noTarget.words
        var perTap = RepCounterText.perTap.words, first = RepCounterText.first.words, note = RepCounterText.note.words
        var amounts = RepCounterPage.amounts, targets = RepCounterPage.targets
        /// False when this very tap was counted before.
        var logged: Bool?
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore) async -> String {
        let clock = CoreClock(args)
        let move = (args["move"] as? String).flatMap(RepMove.init(rawValue:))
        func int(_ key: String) -> Int? { (args[key] as? NSNumber)?.intValue }
        var logged: Bool?
        do {
            switch op {
            case "counter.board": break
            case "counter.tap":
                guard let move, let reps = int("reps"), let token = args["token"] as? String else { return #"{"error":"args"}"# }
                logged = try await RepCounterBook.log(move, reps: reps, token: token, store: store, now: clock.now, timeZone: clock.timeZone)
            case "counter.undo":
                guard let id = args["id"] as? String else { return #"{"error":"args"}"# }
                try await store.deleteQuickSet(id: id)
            case "counter.change":
                guard let move else { return #"{"error":"args"}"# }
                try await RepCounterBook.change(move: move, amount: int("amount"), target: int("target"), first: (args["first"] as? NSNumber)?.boolValue ?? false,
                                                store: store, now: clock.now)
            default: return #"{"error":"unknownOp"}"#
            }
        } catch { return #"{"error":"write"}"# }
        let board: RepCounterBook.Board
        let today = RepCounterBook.day(clock.now, timeZone: clock.timeZone)
        if let demo = RecordDemoStates.counter(args["demo"] as? String, today: today, now: clock.now, timeZone: clock.timeZone) { board = demo }
        else { board = await RepCounterBook.board(store, now: clock.now, timeZone: clock.timeZone) }
        return CoreRead.json(Wire(page: RepCounterPage.make(board), logged: logged))
    }
}
