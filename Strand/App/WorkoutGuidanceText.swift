import Foundation
import StrandAnalytics

enum WorkoutGuidanceText {
    static func title(_ kind: WorkoutGuidance.Phase.Kind) -> String {
        switch kind {
        case .warmup: String(localized: "Warm-up")
        case .work: String(localized: "Work interval")
        case .recovery: String(localized: "Recovery interval")
        case .cooldown: String(localized: "Cool-down")
        }
    }

    /// What the voice says at a phase's start: its name, and its zone when it has one.
    static func announcement(_ phase: WorkoutGuidance.Phase) -> String {
        guard let z = phase.targetZone else { return title(phase.kind) }
        return String(localized: "\(title(phase.kind)), zone \(z)")
    }
}
