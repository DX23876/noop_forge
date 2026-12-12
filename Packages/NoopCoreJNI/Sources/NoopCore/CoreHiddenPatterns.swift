import Foundation
import StrandCore
import WhoopStore

/// The owner's hidden pattern list for Android (memory coach plan 2026-12-12, package 5): the same stored finds
/// (`hiddenPattern`, written by `HiddenPatternsPass`) and the same words (`HiddenPatternsText`) the iPhone's memory page
/// shows, and the owner's answer to a find. Analysis migration required: no (reads what the pass stored).
enum CoreHiddenPatterns {
    static func run(_ op: String, args: [String: Any], store: WhoopStore) async -> String? {
        switch op {
        case "coach.patterns":
            let lang = args["lang"] as? String ?? "en"
            return CoreRead.json(await words(store: store, lang: lang))
        case "coach.patterns.react":
            guard let id = args["id"] as? String, let raw = args["reaction"] as? String else { return #"{"ok":false}"# }
            await HiddenPatternsPass.setReaction(raw == "knew" ? .knew : .new, id: id, store: store)
            return #"{"ok":true}"#
        default:
            return nil
        }
    }

    static func words(store: WhoopStore, lang: String) async -> HiddenPatternsText.Words {
        let rows = (try? await store.hiddenPatterns()) ?? []
        let reactions = await HiddenPatternsPass.reactions(store: store, ids: rows.map(\.id))
        let settings = Dictionary(((try? await store.journalBehaviourSettings()) ?? []).map { ($0.id, $0) },
                                  uniquingKeysWith: { _, b in b })
        return HiddenPatternsText.words(rows, reactions: reactions) {
            JournalAnswers.displayName($0, languageTag: lang, settings: settings)
        }
    }
}
