import Foundation
import WhoopStore

/// The blood oxygen a WHOOP 5.0 or MG measures during sleep, reading by reading, for the day's timeline on both phones.
/// The strap sends it in the records of the night; `spo2PctSample` keeps every one of them.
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

    /// Whether the strap has ever sent any; false only when that could be read.
    public static func ever(store: WhoopStore, deviceId: String) async throws -> Bool {
        try await !store.spo2PctSamples(deviceId: deviceId, from: 0, to: Int(Int32.max), limit: 1).isEmpty
    }
}
