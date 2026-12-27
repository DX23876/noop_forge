import Foundation
import StrandCore

/// Settings › Appearance › App icon for Android (`about.icons`): the list the iPhone's gallery draws
/// (`AppIconCatalog`), named in the loaded language, and the words of the question before a change. Needs no store.
///
/// Analysis migration required: no.
enum CoreAppIcons {
    struct Wire: Encodable {
        struct Icon: Encodable { let id, name, alias: String }
        let title, question, whatHappens, change, cancel, workoutRunning: String
        let icons: [Icon]
    }

    static func run(_ op: String) -> String? {
        guard op == "about.icons" else { return nil }
        return CoreRead.json(Wire(
            title: AppIconText.title, question: AppIconText.question, whatHappens: AppIconText.whatHappens,
            change: AppIconText.change, cancel: AppIconText.cancel, workoutRunning: AppIconText.workoutRunning,
            icons: AppIconCatalog.all.map { .init(id: $0.id, name: AppIconText.name($0), alias: $0.androidAlias) }))
    }
}
