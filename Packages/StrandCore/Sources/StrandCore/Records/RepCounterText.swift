// i18n: data (catalogue phrases; the translations travel with the package's text file until the catalogue has them)
import Foundation
import StrandTraining

/// The words of the quick counter, for both phones.
///
/// Analysis migration required: no. Words only.
public enum RepCounterText {
    public static let title = CatalogPhrase("counter.title", "Quick counter")
    public static let subtitle = CatalogPhrase("counter.subtitle", "20 push-ups in between, with one tap")
    public static let today = CatalogPhrase("counter.today", "Today")
    public static let undo = CatalogPhrase("counter.undo", "Undo")
    public static let target = CatalogPhrase("counter.target", "Daily target")
    public static let noTarget = CatalogPhrase("counter.noTarget", "No target")
    public static let perTap = CatalogPhrase("counter.perTap", "One tap adds")
    public static let first = CatalogPhrase("counter.first", "Show this one first")
    public static let met = CatalogPhrase("counter.met", "Target reached")
    public static let note = CatalogPhrase("counter.note", "Real sets count for your muscles. What you log in a workout is added here by itself, so do not tap it as well.")

    public static func name(_ m: RepMove) -> CatalogPhrase {
        switch m {
        case .pushUps: return CatalogPhrase("counter.pushUps", "Push-ups")
        case .squats: return CatalogPhrase("counter.squats", "Squats")
        case .pullUps: return CatalogPhrase("counter.pullUps", "Pull-ups")
        case .dips: return CatalogPhrase("counter.dips", "Dips")
        case .sitUps: return CatalogPhrase("counter.sitUps", "Sit-ups")
        case .lunges: return CatalogPhrase("counter.lunges", "Lunges")
        case .calfRaises: return CatalogPhrase("counter.calfRaises", "Calf raises")
        }
    }

    public static func ofTarget(_ total: Int, _ target: Int) -> CatalogPhrase { CatalogPhrase("counter.of", "%lld of %lld", [.int(total), .int(target)]) }
    public static func fromWorkouts(_ n: Int) -> CatalogPhrase { CatalogPhrase("counter.fromWorkouts", "%lld of them from workouts", [.int(n)]) }
    public static func streak(_ days: Int) -> CatalogPhrase? { days > 1 ? CatalogPhrase("counter.streak", "%lld days in a row", [.int(days)]) : nil }
    /// For VoiceOver and TalkBack: what a tap does.
    public static func tap(_ n: Int, _ name: String) -> CatalogPhrase { CatalogPhrase("counter.tap", "Add %lld: %@", [.int(n), .text(name)]) }

    /// An SF Symbol; Android has the same meanings by name.
    public static func symbol(_ m: RepMove) -> String {
        switch m {
        case .pushUps: return "figure.core.training"
        case .squats: return "figure.cross.training"
        case .pullUps: return "figure.climbing"
        case .dips: return "figure.strengthtraining.functional"
        case .sitUps: return "figure.pilates"
        case .lunges: return "figure.step.training"
        case .calfRaises: return "figure.stand"
        }
    }
}
