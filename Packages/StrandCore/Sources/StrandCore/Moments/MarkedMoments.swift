import Foundation
import WhoopStore

/// Moments the wearer marked with a double tap on the strap, Siri or a shortcut: when, a short note of their own and
/// the pulse around that second. One rule for both phones: the iPhone calls it directly, Android through `moments.*`.
/// The timeline, the full day and the list in the double tap's settings all show `lines`.
public enum MarkedMoments {
    /// A note is a few words; a longer one is cut here.
    public static let noteLimit = 200
    /// The pulse beside a moment is the mean of the readings this many seconds before and after it.
    static let pulseReachSeconds = 30

    /// One moment as every list shows it.
    public struct Line: Equatable, Codable, Sendable, Identifiable {
        public let ts: Int
        public let note: String?
        /// Beats per minute around the moment; nil where the strap has no reading (or none that reached the phone yet).
        public let pulse: Int?
        public var id: Int { ts }

        public init(ts: Int, note: String?, pulse: Int?) {
            self.ts = ts
            self.note = note
            self.pulse = pulse
        }
    }

    /// Moments from `from` through `to` (unix seconds), newest first, at most `limit`.
    public static func lines(reader: StoreReader, from: Int, to: Int, limit: Int = 100) async -> [Line] {
        let moments = (try? await reader.store.markedMoments(from: from, to: to, limit: limit)) ?? []
        var out: [Line] = []
        for moment in moments {
            let around = await reader.hrSamples(from: moment.ts - pulseReachSeconds, to: moment.ts + pulseReachSeconds)
            out.append(Line(ts: moment.ts, note: moment.note, pulse: pulse(around.map(\.bpm))))
        }
        return out
    }

    /// The mean of the readings around a moment; a zero is the strap without a pulse, not a reading.
    static func pulse(_ readings: [Int]) -> Int? {
        let real = readings.filter { $0 > 0 }
        guard !real.isEmpty else { return nil }
        return Int((Double(real.reduce(0, +)) / Double(real.count)).rounded())
    }

    /// Adds moments by their time in seconds. The phones keep a mark in their own list first (the store may be locked
    /// or closed at that moment) and hand the list over here, the marks from before 2026-12-27 with it. A mark that is
    /// here already stays as it is, so a list handed over twice adds nothing.
    public static func add(store: WhoopStore, seconds: [Double]) async throws {
        try await store.addMarkedMoments(at: seconds.filter { $0.isFinite && $0 > 0 && $0 < 1e11 }.map { Int($0) })
    }

    /// A note as it is kept: trimmed, one line, cut at `noteLimit`; nil when nothing is left.
    public static func cleaned(_ note: String?) -> String? {
        let words = (note ?? "").split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return words.isEmpty ? nil : String(words.prefix(noteLimit))
    }

    @discardableResult
    public static func setNote(store: WhoopStore, ts: Int, note: String?) async throws -> Bool {
        try await store.setMarkedMomentNote(ts: ts, note: cleaned(note))
    }

    /// Removes one moment. False when the write failed or there was none.
    @discardableResult
    public static func delete(store: WhoopStore, ts: Int) async -> Bool {
        (try? await store.deleteMarkedMoment(ts: ts)) ?? false
    }
}
