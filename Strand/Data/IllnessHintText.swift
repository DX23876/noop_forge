import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of Today's illness hint (Forge round 2026-12-17, item 10), one text for both phones: the iPhone's Today
/// card reads `hint`, Android's banner asks the core op `today.illnessHint`, which reads the same function. Which
/// signals moved is the core's (`TodayIllnessHint.movedSignals`); the figures come from the same reading's deltas.
///
/// Worded as an observation: what moved and what it often goes together with, never what the wearer has.
enum IllnessHintText {
    /// The hint as a card shows it.
    struct Hint: Encodable, Equatable {
        let title: String
        /// One line per moved signal, in the core's fixed order.
        let signals: [String]
        let note: String
        let notDiagnosis: String
        let doesntFit: String
    }

    /// The hint for `days` (oldest first, the newest is today's) under the reading's `message`: `raised`, or
    /// `alreadyUnwell` / `alreadyUnwellAgree` when the wearer logged feeling unwell.
    static func hint(days: [DailyMetric], message: String?) -> Hint {
        let moved = TodayIllnessHint.movedSignals(days: days)
        let deltas = IllnessSignalReading.prepare(days)?.deltas
        let lines = moved.map { signal($0, deltas: deltas) }
        let unwell = message == IllnessSignalEngine.Message.alreadyUnwell.rawValue
            || message == IllnessSignalEngine.Message.alreadyUnwellAgree.rawValue
        let title = unwell ? String(localized: "You logged feeling unwell") : String(localized: "Your night looks different")
        let note: String
        if unwell {
            note = lines.isEmpty ? String(localized: "Take it easy today.")
                : String(localized: "Your night values moved too. Take it easy today.")
        } else {
            note = String(localized: "This often goes together with your body fighting something off. Stress, alcohol, a late workout or travel can do the same.")
        }
        return Hint(title: title, signals: lines, note: note, notDiagnosis: notDiagnosis, doesntFit: doesntFit)
    }

    /// One moved signal in everyday words, with its figure when the reading has one.
    static func signal(_ s: TodayIllnessHint.Signal, deltas: IllnessSignalReading.Deltas?) -> String {
        switch s {
        case .skinTemperature:
            return String(localized: "Skin temperature above your usual")
        case .restingHeartRate:
            guard let up = deltas?.restingHRUp, up > 0 else { return String(localized: "Resting heart rate above your usual") }
            return String(localized: "Resting heart rate \(up) beats above your usual")
        case .heartRateVariability:
            guard let down = deltas?.hrvDownPercent, down > 0 else {
                return String(localized: "Heart rate variability below your usual")
            }
            return String(localized: "Heart rate variability \(down) % below your usual")
        case .respiratoryRate:
            return String(localized: "Breathing rate above your usual")
        }
    }

    /// The words of the signals that fired, by the engine's signal key, each with the figure it moved by.
    static func labels(_ deltas: IllnessSignalReading.Deltas, fahrenheit: Bool) -> [String: String] {
        var labels: [String: String] = [:]
        if let delta = deltas.restingHRUp { labels["restingHR"] = String(localized: "RHR +\(delta)") }
        if let percent = deltas.hrvDownPercent { labels["hrv"] = String(localized: "HRV −\(percent)%") }
        if let r = deltas.skinTempUp {
            // #111/#622: the value is STORED in °C but SHOWN in the reader's unit, through the one formatter the
            // Today and Health tiles use, with the decimals of the app's language.
            let temperature = UnitFormatter.skinTempSignalPhrase(r, fahrenheit: fahrenheit, locale: AppLanguage.activeLocale)
            labels["skinTemp"] = String(localized: "Skin temperature \(temperature)")
        }
        if deltas.respirationUp { labels["respiration"] = String(localized: "Respiration up") }
        return labels
    }

    /// What a raised or already-unwell reading says in a banner, a Momentum row and a notification. The engine's own
    /// `Result.copy` is English and stays off every screen.
    static func alert(message: IllnessSignalEngine.Message?, signals: [String]) -> String {
        switch message {
        case .raised:
            // Commas only: the Android core has no ListFormatter.
            let list = signals.joined(separator: ", ")
            return String(localized: "Your body looks strained. Signals up: \(list). No alcohol or travel was logged, so consider taking it easy. On-device estimate, not a diagnosis.")
        case .alreadyUnwellAgree:
            return String(localized: "You logged feeling unwell, and your signals agree. Take it easy today. On-device estimate, not a diagnosis.")
        case .alreadyUnwell:
            return String(localized: "You logged feeling unwell. Take it easy today. On-device estimate, not a diagnosis.")
        default:
            // Both apps ask only for the levels above; a calmer one still reads as what it is.
            return String(localized: "Nothing notable. Your signals look like their normal range.")
        }
    }

    /// The note beside a reading the cycle explains, on the card and in the notification.
    static var probablyCycle: String {
        String(localized: "Probably your cycle. Your own rise in the second half of the cycle goes with part of these signals.")
    }

    static var notDiagnosis: String { String(localized: "On-device estimate, not a diagnosis.") }
    static var doesntFit: String { String(localized: "Doesn't fit") }
}
