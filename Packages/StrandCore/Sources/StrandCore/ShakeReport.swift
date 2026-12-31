import Foundation

// ShakeReport.swift: when shaking the phone may offer a problem report, what counts as a shake where the system
// does not say so, and how the version rides along. One place for both platforms; the apps only ask and draw.

public enum ShakeReport {
    /// The wearer's switch on Apple. Android keeps its own preference and hands the value in.
    public static let enabledKey = "report.shake"
    public static let defaultOn = true

    public static func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? defaultOn
    }

    /// After an offer the phone is often still moving, and somebody who said no is not asked again at once.
    public static let quietSeconds = 8.0

    /// Whether a shake right now may offer the report. Never during a workout, where the phone is shaken all the
    /// time, and never over a text being typed, where a shake is the system's own undo.
    public static func offers(isOn: Bool, workoutRunning: Bool, reportOpen: Bool, isTyping: Bool,
                              secondsSinceLast: Double?) -> Bool {
        guard isOn, !workoutRunning, !reportOpen, !isTyping else { return false }
        guard let last = secondsSinceLast else { return true }
        // A clock set back makes the gap negative; that is no reason to stay silent.
        return last < 0 || last >= quietSeconds
    }

    // MARK: - Android's accelerometer (iOS reports a shake itself)

    /// A force from which a sample is worth keeping the last moments for, in g. At rest the sensor reads 1.
    public static let strokeForce = 2.0
    /// Between two strokes the force falls back to here.
    public static let restForce = 1.4
    public static let windowMillis = 1000
    /// Running with the phone in the hand reaches about three steps a second, a deliberate shake eight strokes.
    public static let strokes = 5
    static let strokeGapMillis = 60

    /// True when the last second of samples holds enough separate strokes. `millis` and `force` belong together,
    /// oldest first.
    public static func isShake(millis: [Int], force: [Double]) -> Bool {
        guard millis.count == force.count, let end = millis.last else { return false }
        var count = 0
        var lastStroke: Int?
        var rested = true
        for index in millis.indices {
            let at = millis[index]
            guard end - at <= windowMillis else { continue }
            let pull = force[index]
            if pull <= restForce { rested = true }
            guard rested, pull >= strokeForce else { continue }
            rested = false
            if let last = lastStroke, at - last < strokeGapMillis { continue }
            lastStroke = at
            count += 1
        }
        return count >= strokes
    }

    // MARK: - The version line

    /// The wearer's text with the version under it. The line gives way when both do not fit: nothing the wearer
    /// wrote is cut for it.
    public static func text(_ text: String, version: String?) -> String {
        guard let version, !version.isEmpty else { return text }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return version }
        let joined = trimmed + "\n\n" + version
        return joined.count <= ProjectService.maximumReport ? joined : text
    }
}
