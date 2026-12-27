import Foundation

/// Whether a reminder of the likely fertile days may be set (round B, 2026-12-26). The estimate is rough and no
/// contraception, so the reminder waits until the wearer has confirmed that they do not use it as one. The ONE gate for
/// both phones, asked before every scheduling and not only when the switch is turned on.
public enum FertileReminderRule {
    public enum Verdict: String, Equatable, Sendable, Codable, CaseIterable {
        /// The switch is off.
        case off
        /// The cycle readings do not apply (`CycleAudience`, `CycleContext`).
        case notApplicable
        /// The wearer has not confirmed yet that the reminder is not for contraception: show the question.
        case needsConfirmation
        /// The last cycles differ too much; the reminder rests with the prediction and comes back with it.
        case paused
        case allowed
    }

    public static func verdict(enabled: Bool, applies: Bool, confirmedNotForContraception: Bool,
                               forecast: CyclePhaseEngine.Forecast) -> Verdict {
        guard applies else { return .notApplicable }
        guard enabled else { return .off }
        guard confirmedNotForContraception else { return .needsConfirmation }
        if case .paused = forecast { return .paused }
        return .allowed
    }
}
