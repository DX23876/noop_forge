#if os(iOS)
import Foundation

/// Food blocks handed over while the Food page was not on screen: by the shortcut "Log Food from Text" (plan "Topf
/// aus Zutaten", Q9) and later the push inbox (plan 2), through `put(_:)`. They wait in a queue in the app group's
/// defaults, so the intent and the page share it, oldest first; the Food page takes them one after another
/// (`take()`) and opens each in the preview, which decides whether anything is logged.
enum FoodBlockInbox {
    /// The single text the first version kept; read once into the queue.
    static let key = "food.blockInbox"
    static let queueKey = "food.blockInbox.queue"
    /// Counts every `put`, so a page on screen sees a new text arrive.
    static let revisionKey = "food.blockInbox.revision"
    static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.suiteName) }

    /// Queues a text for the preview.
    static func put(_ text: String) {
        guard let d = defaults, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        d.set(pending(d) + [text], forKey: queueKey)
        d.removeObject(forKey: key)
        d.set(d.integer(forKey: revisionKey) &+ 1, forKey: revisionKey)
    }

    /// The oldest waiting text, taken off the queue; nil when none waits.
    static func take() -> String? {
        guard let d = defaults else { return nil }
        var queue = pending(d)
        guard !queue.isEmpty else { return nil }
        let next = queue.removeFirst()
        d.set(queue, forKey: queueKey)
        d.removeObject(forKey: key)
        return next
    }

    static var hasPending: Bool { defaults.map { !pending($0).isEmpty } ?? false }

    private static func pending(_ d: UserDefaults) -> [String] {
        var queue = d.stringArray(forKey: queueKey) ?? []
        if let legacy = d.string(forKey: key), !legacy.isEmpty { queue.insert(legacy, at: 0) }
        return queue
    }
}
#endif
