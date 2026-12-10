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
    /// `[start, end, °C]` (absolute) or as baseline-and-delta records (`skinTempDeltas`), HRV `[ts, ms, kind]`
    /// (kind 0 SDNN, 1 RMSSD). Sleep stages carry their writer, and
    /// the window says which nights this read covers, so nights the platform no longer reports are replaced.
    public struct Input: Decodable, Sendable {
        public var hr: [[Double]] = []
        public var resp: [[Double]]? = nil
        public var skinTemp: [[Double]]? = nil
        /// Skin-temperature records as Health Connect stores them: a span, an optional baseline and deltas
        /// (`HealthStreamMapping.skinTemperatureSpans` turns them into absolute spans, or drops them).
        public var skinTempDeltas: [SkinTempRecord]? = nil
        public var hrv: [[Double]]? = nil
        public var sleep: [SleepStage]? = nil
        public var windowStart: Int
        public var windowEnd: Int
    }

    /// One `SkinTemperatureRecord`: `deltas` are `[ts, °C change]`, `baseline` is absent when the writer gave
    /// none, `location` is Health Connect's measurement location (0 when not stated).
    public struct SkinTempRecord: Decodable, Sendable {
        public var start: Double
        public var end: Double
        public var baseline: Double? = nil
        public var location: Int? = nil
        public var deltas: [[Double]] = []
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
        } + HealthStreamMapping.skinTemperatureSpans((input.skinTempDeltas ?? []).map { r in
            .init(start: Int(r.start), end: Int(r.end), baselineC: r.baseline,
                  location: r.location ?? HealthStreamMapping.SkinTemperatureDeltas.locationUnknown,
                  deltas: r.deltas.compactMap { $0.count >= 2 ? .init(ts: Int($0[0]), value: $0[1]) : nil })
        })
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

    /// Registers the watch once it has delivered something, and makes it the active device only where no real
    /// source is in use (`autoActivates`). A strap, a ring or any device the wearer chose stays active.
    public static func register(_ result: Result, deviceId: String, hasHrv: Bool, store: WhoopStore,
                                now: Date = Date()) async throws {
        guard result.heartRate > 0 || result.nights > 0 else { return }
        let registry = DeviceRegistryStore(dbQueue: store.registryWriter)
        let devices = try registry.all()
        let existing = devices.first { $0.id == deviceId }
        var caps: Set<Metric> = existing?.capabilities ?? []
        if result.heartRate > 0 { caps.insert(.hr) }
        if result.nights > 0 { caps.insert(.sleep) }
        if hasHrv { caps.insert(.hrv) }
        let ts = Int(now.timeIntervalSince1970)
        try registry.add(PairedDevice(id: deviceId, brand: "Health Connect", model: "Watch",
                                      nickname: existing?.nickname, peripheralId: nil,
                                      sourceKind: .healthConnectWatch, capabilities: caps,
                                      status: existing?.status ?? .paired,
                                      addedAt: existing?.addedAt ?? ts, lastSeenAt: ts))
        guard existing?.status != .active else { return }
        _ = try await activateIfAllowed(deviceId: deviceId, devices: devices, registry: registry, store: store, now: ts)
    }

    /// The wearer chose this watch in setup. Registers its row before any reading arrived, with heart rate as
    /// its one capability (every watch measures it; the first import adds or trims the rest), and makes it the
    /// active device where `autoActivates` allows. So a watch wearer who skips the import, or whose import
    /// brings nothing yet, is not left on the seeded strap row with strap pages and strap wording. Returns
    /// whether the watch is the active device afterwards.
    @discardableResult
    public static func chooseInSetup(deviceId: String, brand: String, model: String, sourceKind: SourceKind,
                                     store: WhoopStore, now: Date = Date()) async throws -> Bool {
        let registry = DeviceRegistryStore(dbQueue: store.registryWriter)
        let devices = try registry.all()
        let existing = devices.first { $0.id == deviceId }
        let ts = Int(now.timeIntervalSince1970)
        if existing == nil {
            try registry.add(PairedDevice(id: deviceId, brand: brand, model: model, nickname: nil, peripheralId: nil,
                                          sourceKind: sourceKind, capabilities: [.hr], status: .paired,
                                          addedAt: ts, lastSeenAt: ts))
        }
        if existing?.status == .active { return true }
        return try await activateIfAllowed(deviceId: deviceId, devices: devices, registry: registry, store: store,
                                           now: ts)
    }

    private static func activateIfAllowed(deviceId: String, devices: [PairedDevice], registry: DeviceRegistryStore,
                                          store: WhoopStore, now ts: Int) async throws -> Bool {
        let activeId = try registry.activeDeviceId()
        let current = devices.first { $0.id == activeId }
        var recent = false
        if let current {
            let since = ts - 14 * 86_400
            recent = !((try? await store.hrSamples(deviceId: current.id, from: since, to: ts, limit: 1)) ?? []).isEmpty
        }
        guard autoActivates(current: current, currentHasRecentData: recent) else { return false }
        try registry.setActive(deviceId)
        return true
    }

    /// A watch takes over only from the empty WHOOP row the first launch seeds: active, no strap ever bound
    /// to it, no recent data. Never from a real strap, a ring or another source the wearer chose. The Apple
    /// Watch follows the same rule (`AppleWatchDevice.shouldAutoActivate`).
    public static func autoActivates(current: PairedDevice?, currentHasRecentData: Bool) -> Bool {
        guard let current else { return true }
        return current.id == MetricResolver.whoopSource
            && current.status == .active
            && current.sourceKind == .liveBLE
            && current.brand.caseInsensitiveCompare("WHOOP") == .orderedSame
            && current.model.caseInsensitiveCompare("WHOOP") == .orderedSame
            && current.peripheralId == nil
            && !currentHasRecentData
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
