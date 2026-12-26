// i18n: data
import Foundation

/// The words around a shortened workout.
public enum SpanText {
    public static let title = CatalogPhrase("span.title", "Shorten workout")
    public static let explain = CatalogPhrase("span.explain", "Choose where the workout really began and ended. You can bring the full one back at any time.")
    public static let restore = CatalogPhrase("span.restore", "Bring back the full workout")
    public static let restored = CatalogPhrase("span.restored", "The full workout is back.")

    /// Under a shortened workout. Both times already formatted by the phone.
    public static func shortened(from: String, to: String) -> CatalogPhrase {
        CatalogPhrase("span.shortened", "Shortened. Recorded from %1$@ to %2$@.", [.text(from), .text(to)])
    }

    public static func unknown(_ f: SessionSpan.Field) -> CatalogPhrase {
        switch f {
        case .heartRate: return CatalogPhrase("span.unknown.heartRate", "No heart rate for the shorter workout.")
        case .load: return CatalogPhrase("span.unknown.load", "The load of the shorter workout is not known, because too much heart rate is missing.")
        case .energy: return CatalogPhrase("span.unknown.energy", "The calories of the shorter workout are not known, because too much heart rate is missing.")
        case .distance: return CatalogPhrase("span.unknown.distance", "Only the whole distance was saved, not how far you were at which time. So the shorter workout has none.")
        case .climb: return CatalogPhrase("span.unknown.climb", "Only the whole climb was saved. So the shorter workout has none.")
        case .steps: return CatalogPhrase("span.unknown.steps", "Only the steps of the whole workout were saved. So the shorter workout has none.")
        case .route: return CatalogPhrase("span.unknown.route", "The map still shows the whole way, because it was saved without times.")
        }
    }

    /// nil for what a wearer cannot type.
    public static func typed(_ f: SessionSpan.Field) -> CatalogPhrase? {
        switch f {
        case .heartRate: return CatalogPhrase("span.typed.heartRate", "You entered the average heart rate yourself. It stays as it is.")
        case .energy: return CatalogPhrase("span.typed.energy", "You entered the calories yourself. They stay as they are.")
        case .distance: return CatalogPhrase("span.typed.distance", "You entered the distance yourself. It stays as it is.")
        case .load, .climb, .steps, .route: return nil
        }
    }

    public static func refusal(_ r: SessionSpan.Refusal) -> CatalogPhrase {
        switch r {
        case .notFound: return CatalogPhrase("span.refusal.notFound", "This workout is no longer there.")
        case .tooShort: return CatalogPhrase("span.refusal.tooShort", "A workout has to last at least one minute.")
        case .outside: return CatalogPhrase("span.refusal.outside", "Choose times within the recorded workout.")
        case .elsewhere: return CatalogPhrase("span.refusal.elsewhere", "The times of this workout cannot be changed here.")
        case .unreadable: return CatalogPhrase("span.refusal.unreadable", "The full workout could not be read. Nothing was changed.")
        }
    }
}
