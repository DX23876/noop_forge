import Foundation
import StrandImport

/// What the button mode shows before it sends: per day, exactly the fields and values that would go. Built from the
/// records `IntervalsICUSync` sends, so the preview and the request cannot disagree.
///
/// `label` is English source text and `key` the wire name; a host words the label in the app language by the key.
/// Values are written without locale (a dot for decimals), the same on both phones, like `FastingTimer.durationText`.
public enum IntervalsICUWellnessPreview {
    public struct Item: Codable, Equatable, Sendable {
        public let key: String
        public let label: String
        public let value: String
    }

    public struct Day: Codable, Equatable, Sendable {
        public let day: String
        public let items: [Item]
    }

    /// One entry per record, oldest first; `pounds` writes the weight in lb (it is always sent in kg).
    public static func days(_ records: [IntervalsICUWellness], pounds: Bool = false) -> [Day] {
        records.sorted { $0.id < $1.id }.map { record in
            Day(day: record.id, items: record.presentFields.map { field in
                Item(key: field.rawValue, label: label(field),
                     value: text(field, record.value(of: field)!, pounds: pounds))
            })
        }
    }

    public static func label(_ field: IntervalsICUWellnessField) -> String {
        switch field {
        case .hrv: return "Heart rate variability"
        case .restingHR: return "Resting heart rate"
        case .sleepSecs: return "Time asleep"
        case .sleepScore: return "Sleep score"
        case .avgSleepingHR: return "Average heart rate asleep"
        case .spO2: return "Blood oxygen"
        case .respiration: return "Breathing rate"
        case .weight: return "Weight"
        case .steps: return "Steps"
        case .readiness: return "Recovery as readiness"
        case .kcalConsumed: return "Calories eaten"
        }
    }

    public static func text(_ field: IntervalsICUWellnessField, _ value: Double, pounds: Bool = false) -> String {
        // At most `decimals` places, trailing zeros dropped: 48.0 reads "48", 82.45 reads "82.45".
        func number(_ value: Double, decimals: Int) -> String {
            var text = String(format: "%.\(decimals)f", value)
            if text.contains(".") {
                while text.hasSuffix("0") { text.removeLast() }
                if text.hasSuffix(".") { text.removeLast() }
            }
            return text
        }
        switch field {
        case .hrv: return number(value, decimals: 1) + " ms"
        case .restingHR, .avgSleepingHR: return number(value, decimals: 0) + " bpm"
        case .sleepSecs:
            let minutes = Int(value) / 60
            return "\(minutes / 60) h " + String(format: "%02d", minutes % 60)
        case .sleepScore, .readiness: return number(value, decimals: 0)
        case .spO2: return number(value, decimals: 1) + " %"
        case .respiration: return number(value, decimals: 1) + " /min"
        case .weight:
            return pounds ? number(value * 2.204_622_621_8, decimals: 1) + " lb" : number(value, decimals: 2) + " kg"
        case .steps: return String(Int(value))
        case .kcalConsumed: return String(Int(value)) + " kcal"
        }
    }
}
