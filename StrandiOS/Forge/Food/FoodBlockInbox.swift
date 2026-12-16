#if os(iOS)
import Foundation

/// A food block handed over while the Food page was not on screen: by the shortcut "Log Food from Text" (plan "Topf
/// aus Zutaten", Q9). Kept in the app group's defaults, so the intent and the page share it; the Food page takes it
/// and opens the preview, which decides whether anything is logged.
enum FoodBlockInbox {
    static let key = "food.blockInbox"
    static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.suiteName) }

    static func put(_ text: String) { defaults?.set(text, forKey: key) }

    static var hasPending: Bool { !(defaults?.string(forKey: key) ?? "").isEmpty }
}
#endif
