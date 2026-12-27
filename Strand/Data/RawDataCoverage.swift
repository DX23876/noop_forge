import Foundation

/// What a raw-data session holds of its 100 Hz motion and what can still arrive. Until 2026-12-27 the iPhone only
/// said "120/3600 s · 4 MB · incomplete"; Android already named the state and the way out of it.
///
/// Analysis migration required: no. Diagnostics only.
struct RawDataCoverage: Equatable {
    let coveredSeconds: Int
    let expectedSeconds: Int
    /// Seconds before the strap's first complete frame of a live capture, which count as nobody's gap.
    let startupSeconds: Int
    let bytes: Int64

    var missingSeconds: Int { max(0, expectedSeconds - coveredSeconds) }
    var isComplete: Bool { expectedSeconds > 0 && missingSeconds == 0 }

    /// Whether an ended session can be exported now, or what it waits for. `historyReaches`: the strap's history is
    /// here up to the end of the session, so nothing more can arrive. `end` is that end as a time.
    func state(historyReaches: Bool, end: String) -> String {
        if isComplete { return String(localized: "Ready to export · complete") }
        if coveredSeconds > 0 { return String(localized: "Ready with \(missingSeconds) s missing · history may repair it") }
        if !historyReaches { return String(localized: "Waiting for history through \(end)") }
        return String(localized: "Ready without IMU data")
    }

    /// "3540/3600 s · 98.3% · 60 s missing · 1 s startup · 4,2 MB"; nil while nothing is stored.
    var line: String? {
        guard coveredSeconds > 0, expectedSeconds > 0 else { return nil }
        let share = (100 * Double(coveredSeconds) / Double(expectedSeconds)).formatted(.number.precision(.fractionLength(1)))
        var parts = ["\(coveredSeconds)/\(expectedSeconds) s", "\(share)%"]
        if missingSeconds > 0 { parts.append(String(localized: "\(missingSeconds) s missing")) }
        if startupSeconds > 0 { parts.append(String(localized: "\(startupSeconds) s startup")) }
        parts.append(ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file))
        return parts.joined(separator: " · ")
    }
}
