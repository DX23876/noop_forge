// i18n: data
import Foundation

/// The words of the medication reminder outside the app. They never contain the name of a medication, whatever the
/// privacy setting says, and do not say that it is about medication at all: a lock screen is read by others. The name
/// is not even a parameter here, so no caller can pass it in.
public enum MedicationText {
    public struct Outside: Equatable, Codable, Sendable {
        public let title: CatalogPhrase
        public let body: CatalogPhrase
    }

    /// The notification, the widget and the lock screen for a reminder with `count` doses.
    public static func reminder(count: Int) -> Outside {
        Outside(title: CatalogPhrase("medications.outside.title", "Your reminder"),
                body: count > 1
                    ? CatalogPhrase("medications.outside.several", "%lld entries on your list are due.", [.int(count)])
                    : CatalogPhrase("medications.outside.one", "One entry on your list is due."))
    }

    /// Stands on the medication page: what the list is and what it is not.
    public static let scope = CatalogPhrase(
        "medications.scope", "This is a reminder and a tick list. For questions about a dose or about taking things together, ask your doctor or pharmacist.")

    /// From here on an open dose is called late. ASSUMPTION: an hour; it only decides when the line below stands there.
    static let lateAfter = 3_600

    /// Beside doses of which one is late or was missed: who knows what to do then. The app says nothing about it itself.
    /// Nil while none is.
    public static func late(_ doses: [MedicationPlan.Dose], now: Int) -> CatalogPhrase? {
        doses.contains { $0.isDue && now - $0.at >= lateAfter }
            ? CatalogPhrase("medications.late", "Whether to still take a late dose or leave it out is in the leaflet. Your pharmacy knows too.") : nil
    }

    /// Why something was not saved, beside the field it is about.
    public static func refusal(_ r: MedicationPlan.Refusal) -> CatalogPhrase {
        let id = "medications.refusal.\(r.rawValue)"
        switch r {
        case .nameMissing: return CatalogPhrase(id, "Give it a name.")
        case .timesMissing: return CatalogPhrase(id, "Add at least one time.")
        case .weekdaysMissing: return CatalogPhrase(id, "Choose at least one day.")
        case .dates: return CatalogPhrase(id, "The last day lies before the first one.")
        case .notPlanned: return CatalogPhrase(id, "Nothing is planned at that time.")
        case .notFound: return CatalogPhrase(id, "This is not there anymore.")
        }
    }
}
