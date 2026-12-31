import Foundation

/// The memory search's own numbers for testing, one list for both phones: the iPhone and the Mac show it on the coach's
/// memory page while a Test Centre domain is on, Android through `coach.semantic.status`.
///
/// Analysis migration required: no. Presentation only.
extension CoachSemanticMemory {
    var testLines: [String] {
        var lines = [
            String(localized: "Model: Nomic Embed Text v2 (Q4_K_M, 256 dimensions)"),
            String(localized: "Indexed: \(status.indexedDocuments) · Pending: \(status.pendingDocuments)"),
            String(localized: "Index size: \(ByteCountFormatter.string(fromByteCount: max(0, status.byteSize), countStyle: .file))"),
        ]
        if let lastRun = status.lastRunAt {
            lines.append(String(localized: "Last local run: \(lastRun.formatted(date: .abbreviated, time: .shortened))"))
        }
        lines.append(status.isModelLoaded
                     ? String(localized: "Model is currently loaded and will unload after inactivity.")
                     : String(localized: "Model is not using memory right now."))
        switch lastRetrievalMode {
        case .semantic: lines.append(String(localized: "Last retrieval: semantic memory"))
        case .keywordFallback: lines.append(String(localized: "Last retrieval: keyword fallback"))
        case .unavailable: lines.append(String(localized: "Last retrieval: no matching memory used"))
        }
        // How often the model beats the 2.5-second budget on this device, and what the embedding and the cold load
        // cost. Kept for the session only, never stored, never sent (`CoachSemanticTelemetry`).
        if let summary = telemetry.summary { lines.append(String(localized: "This session: \(summary)")) }
        return lines
    }

    /// Why the last search answered with keywords instead of the model; nil when nothing went wrong.
    var testFallbackLine: String? {
        guard let error = status.lastError, !error.isEmpty else { return nil }
        return String(localized: "Fallback active: \(error)")
    }
}
