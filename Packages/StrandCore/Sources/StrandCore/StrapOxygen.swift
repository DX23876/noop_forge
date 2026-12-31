import Foundation
import WhoopStore

/// The blood oxygen a WHOOP 5.0 or MG measures during sleep, reading by reading, for the day's timeline on both phones.
/// The strap sends it in the records of the night; `spo2PctSample` keeps every one of them. A WHOOP 4.0 sends a byte that
/// may be the same thing (#2945). It is experimental and not confirmed, so it has readers of its own here.
///
/// Analysis migration required: no. Only drawn, no score reads it.
public enum StrapOxygen {
    public struct Point: Codable, Equatable, Sendable {
        public let ts: Int
        public let percent: Int
    }

    /// What is a percentage: below 70 the strap writes codes, above 100 marks. The night's mean counts the same ones
    /// (`AnalyticsEngine.nightlySpo2CandidateMean`).
    static let plausible = 70...100

    /// The readings of `deviceId` in [from, to], oldest first. The caller asks only for a 5.0 or MG: a 4.0 keeps words of
    /// unproven meaning in the same place.
    public static func points(store: WhoopStore, deviceId: String, from: Int, to: Int) async throws -> [Point] {
        try await store.spo2PctSamples(deviceId: deviceId, from: from, to: to)
            .compactMap { plausible.contains($0.pct) ? Point(ts: $0.ts, percent: $0.pct) : nil }
    }

    // MARK: A WHOOP 4.0's candidate

    /// What a WHOOP 4.0's byte counts as a percentage. Every status code of the strap has the 0x40 bit clear and every
    /// number from 77 to 100 has it set, so the two cannot be mixed up; what the few bytes from 70 to 76 say is unknown.
    public static let candidateRange = 77...100

    public static func candidatePercent(_ byte: Int?) -> Int? {
        byte.flatMap { candidateRange.contains($0) ? $0 : nil }
    }

    /// The candidate readings of a WHOOP 4.0 in [from, to], oldest first.
    public static func candidates(store: WhoopStore, deviceId: String, from: Int, to: Int) async throws -> [Point] {
        try await store.v18AuxSamples(deviceId: deviceId, from: from, to: to, limit: Int.max)
            .compactMap { row in candidatePercent(row.auxByte82).map { Point(ts: row.ts, percent: $0) } }
    }

    /// When a WHOOP 4.0 last had a candidate reading. Read newest first in pages, so a strap worn last night answers
    /// from the first page; a strap that has sent none in its newest 50,000 records has none worth pointing at.
    public static func latestCandidate(store: WhoopStore, deviceId: String, page: Int = 5_000, pages: Int = 10) async throws -> Int? {
        var before = Int(Int32.max)
        for _ in 0..<pages {
            let rows = try await store.newestV18AuxSamples(deviceId: deviceId, before: before, limit: page)
            if let found = rows.first(where: { candidatePercent($0.auxByte82) != nil }) { return found.ts }
            guard rows.count == page, let oldest = rows.last?.ts else { return nil }
            before = oldest
        }
        return nil
    }

    /// Whether a night's blood oxygen is a WHOOP 4.0's candidate and so may not be judged, compared or shown where its
    /// mark does not fit (a widget).
    public static func isUnconfirmed(_ origin: NightVitals.Origin, activeIsWhoop4: Bool) -> Bool {
        origin == .strapOxygen && activeIsWhoop4
    }

    /// Whether the strap has ever sent any; false only when that could be read.
    public static func ever(store: WhoopStore, deviceId: String) async throws -> Bool {
        try await !store.spo2PctSamples(deviceId: deviceId, from: 0, to: Int(Int32.max), limit: 1).isEmpty
    }
}
