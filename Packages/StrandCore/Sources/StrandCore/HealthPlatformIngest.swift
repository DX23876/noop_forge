import Foundation
import WhoopProtocol
import WhoopStore
import StrandImport

/// Stores a health platform's single readings (Health Connect on Android) as streams and nights under a
/// health-platform device, through the same `HealthStreamMapping` the Apple Watch path uses, so a watch on
/// either platform scores alike. Android hands its readings over as JSON (`healthPlatform.ingest` in
/// NoopCoreJNI); no mapping lives in Kotlin.
public enum HealthPlatformIngest {
    /// One reading per array: heart rate `[ts, bpm]`, respiratory rate `[ts, breaths]`, skin temperature
    /// `[start, end, °C]`, HRV `[ts, ms, kind]` (kind 0 SDNN, 1 RMSSD). Sleep stages carry their writer, and
    /// the window says which nights this read covers, so nights the platform no longer reports are replaced.
    public struct Input: Decodable, Sendable {
        public var hr: [[Double]] = []
        public var resp: [[Double]]? = nil
        public var skinTemp: [[Double]]? = nil
        public var hrv: [[Double]]? = nil
        public var sleep: [SleepStage]? = nil
        public var windowStart: Int
        public var windowEnd: Int
    }

    public struct SleepStage: Decodable, Sendable {
        public var start: Double
        public var end: Double
        /// "light", "deep", "rem", "awake", "sleeping" (asleep without a stage), "inBed".
        public var stage: String
        public var source: String
    }

    public struct Result: Equatable, Sendable {
        public let heartRate: Int
        public let nights: Int
    }

    public static func ingest(_ input: Input, deviceId: String, store: WhoopStore) async throws -> Result {
        let hr = input.hr.compactMap { $0.count >= 2 ? HealthStreamMapping.Reading(ts: Int($0[0]), value: $0[1]) : nil }
        let resp = (input.resp ?? []).compactMap { $0.count >= 2 ? HealthStreamMapping.Reading(ts: Int($0[0]), value: $0[1]) : nil }
        let temp = (input.skinTemp ?? []).compactMap {
            $0.count >= 3 ? HealthStreamMapping.SpanReading(start: Int($0[0]), end: Int($0[1]), value: $0[2]) : nil
        }
        let hrv = (input.hrv ?? []).compactMap { r -> HealthStreamMapping.HRVReading? in
            guard r.count >= 3 else { return nil }
            return .init(ts: Int(r[0]), ms: r[1], kind: r[2] >= 1 ? .rmssd : .sdnn)
        }
        let samples = (input.sleep ?? []).compactMap { s -> HealthSleepResolver.Sample? in
            guard let stage = stage(s.stage), s.end > s.start else { return nil }
            return .init(start: Date(timeIntervalSince1970: s.start), end: Date(timeIntervalSince1970: s.end),
                         source: s.source, isWatch: true, stage: stage)
        }
        let nights = HealthSleepResolver.resolve(samples).filter {
            Int($0.end.timeIntervalSince1970) >= input.windowStart && Int($0.end.timeIntervalSince1970) < input.windowEnd
        }
        let streams = HealthStreamMapping.streams(heartRate: hr, respiratoryRate: resp, wristTemperatureC: temp)
        if !streams.hr.isEmpty || !streams.resp.isEmpty || !streams.skinTemp.isEmpty {
            _ = try await store.insert(streams, deviceId: deviceId)
        }
        let sessions = HealthStreamMapping.sessions(nights: nights, heartRate: hr, hrv: hrv)
        try await store.replaceHealthPlatformSleepSessions(sessions, deviceId: deviceId,
                                                           from: input.windowStart - 86_400, to: input.windowEnd)
        return Result(heartRate: streams.hr.count, nights: sessions.count)
    }

    static func stage(_ name: String) -> HealthSleepResolver.Stage? {
        switch name {
        case "light", "core": return .core
        case "deep": return .deep
        case "rem": return .rem
        case "awake", "outOfBed": return .awake
        case "sleeping", "unspecified": return .unspecified
        case "inBed": return .inBed
        default: return nil
        }
    }
}
