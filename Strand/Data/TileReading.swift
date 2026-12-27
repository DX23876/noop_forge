import Foundation
import StrandAnalytics
import StrandCore

/// What a measure's tile stands on: one value, the day it was measured, and whether that day is today.
///
/// One rule for the figure, the words under it and the page the tap opens, on both phones and in the tile test. Every
/// one of them used to pick "the latest value" by itself, so a tile could stand on an older day than its page, or
/// say "No data yet" beside a page with today's value (2026-12-27).
///
/// Pure data. Analysis migration required: no.
struct TileReading: Equatable, Sendable {
    enum State: String, Codable, Sendable {
        /// Measured today, which for a night's measure is last night.
        case today
        /// An older reading that still stands, always shown with its date.
        case earlier
        /// Something is stored, but too old to stand as the current reading: the tile has no figure, only the date.
        case stale
        /// A day's total with nothing recorded today; what is stored belongs to an earlier day.
        case nothingToday
        /// Nothing stored at all.
        case none
    }

    let state: State
    /// The figure the tile writes. Nil in every state but `today` and `earlier`.
    let value: Double?
    /// The newest stored day, whatever the state; nil when nothing is stored.
    let day: String?
    /// The newest stored value, for "Last 55 ms · 28 Nov" under a tile without a figure.
    let lastValue: Double?

    static let nothing = TileReading(state: .none, value: nil, day: nil, lastValue: nil)

    /// `points` oldest first; `todayKey` is the logical day (`LogicalDay.key`).
    static func of(key: String, points: [(day: String, value: Double)], todayKey: String) -> TileReading {
        guard let last = points.last else { return .nothing }
        func made(_ state: State) -> TileReading {
            TileReading(state: state, value: state == .today || state == .earlier ? last.value : nil,
                        day: last.day, lastValue: last.value)
        }
        // A row keyed after the logical day (the small hours) is as current as one of the day itself.
        if last.day >= todayKey { return made(.today) }
        switch TileMeasures.standing(forKey: key) {
        case .dayTotal: return made(.nothingToday)
        case .night: return made(last.day >= Baselines.cutoffKey(todayKey: todayKey) ? .earlier : .stale)
        case .lasting: return made(.earlier)
        }
    }
}

extension TileHistory {
    func reading(key: String, todayKey: String) -> TileReading {
        TileReading.of(key: key, points: zip(days, values).map { (day: $0, value: $1) }, todayKey: todayKey)
    }
}

// MARK: - Words

extension TileReading {
    /// What the tile says about the day of its figure, or why it has none: nil only under a figure of today's. The
    /// core hands the same line to Android, so the two phones cannot explain one empty tile differently.
    func line(key: String, todayKey: String) -> String? {
        switch state {
        case .today: return nil
        case .earlier:
            return day.flatMap { Self.dayText($0, todayKey: todayKey) }.map { String(localized: "from \($0)") }
        case .stale:
            return day.flatMap { Self.dayText($0, todayKey: todayKey) }.map { String(localized: "Last reading \($0)") }
        case .nothingToday: return String(localized: "Nothing yet today")
        case .none: return Self.emptyReason(key: key)
        }
    }

    /// Why a measure that was never recorded has nothing to show, as what would fill it.
    static func emptyReason(key: String) -> String {
        switch key {
        case "weight": return String(localized: "No weigh-ins yet")
        case "vo2max", "vo2max_est", "body_fat", "lean_mass": return String(localized: "No measurement yet")
        case "calories_in", "protein_g", "mood": return String(localized: "Nothing logged yet")
        case "strain", "steps", "active_kcal", "energy_kcal", "hr_zones13_min", "hr_zones45_min", "stress":
            return String(localized: "Nothing yet today")
        default: return String(localized: "Comes after your next night.")
        }
    }

    /// A day key as a short date in the reader's language: day and month, the year only when it is not this one.
    static func dayText(_ day: String, todayKey: String,
                        month: Date.FormatStyle.Symbol.Month = .abbreviated) -> String? {
        guard let date = WeightSeries.date(forDay: day) else { return nil }
        let locale = AppLanguage.activeLocale
        return day.prefix(4) == todayKey.prefix(4)
            ? date.formatted(.dateTime.day().month(month).locale(locale))
            : date.formatted(.dateTime.day().month(month).year().locale(locale))
    }
}
