import Foundation
import StrandCore

/// The words of the app icon gallery, once for both phones: the iPhone reads them here, Android through `about.icons`.
///
/// Analysis migration required: no. Presentation only.
enum AppIconText {
    static var title: String { String(localized: "App icon") }

    static func name(_ choice: AppIconCatalog.Choice) -> String {
        switch choice.id {
        case "forged": return String(localized: "Forged")
        case "chrome": return String(localized: "Chrome")
        case "titanium": return String(localized: "Titanium")
        case "lumen": return String(localized: "Lumen")
        case "copper": return String(localized: "Copper")
        case "black": return String(localized: "Black")
        case "navy": return String(localized: "Navy")
        default: return String(localized: "Default")
        }
    }

    // MARK: Android asks first, because the system may close the app while it changes the launcher entry.

    static var question: String { String(localized: "Change the app icon?") }
    static var whatHappens: String {
        String(localized: "Your phone may close Forge while it changes the icon and can take a moment to show the new one. Nothing is lost and your strap stays connected. If the icon is gone from your home screen, drag it there again from the app list.")
    }
    static var change: String { String(localized: "Change icon") }
    static var cancel: String { String(localized: "Cancel") }
    /// Instead of the question while a workout runs.
    static var workoutRunning: String {
        String(localized: "A workout is running. Finish it first, then change the icon.")
    }
}
