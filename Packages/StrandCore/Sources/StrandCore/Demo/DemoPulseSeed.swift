// i18n: data (demo rows only; no text a screen shows comes from here)
import Foundation
import WhoopProtocol
import WhoopStore

/// The heart rate of the last three days for a demo account, one reading a minute from the first of those nights to
/// now. Without it the night's heart rate was an empty chart, the day's stress said "too few readings" beside a score
/// and the full-day page opened on the one old day with a recorded run in it. Synthetic.
///
/// The daily pass never scores these days (`dayOwner`), so the demo's own days stay as they are written
/// (`DemoDatasetTests.testTheDailyPassLeavesTheDemosDaysAlone`).
/// Analysis migration required: no.
public enum DemoPulseSeed {
    static let nights = 3

    /// A stretch of raised heart rate: a session of the account, with its own mean where it has one.
    public struct Session: Equatable, Sendable {
        let start: Int, end: Int, bpm: Int
        public init(start: Int, end: Int, bpm: Int?) { self.start = start; self.end = end; self.bpm = bpm ?? 112 }
    }

    public static func samples(sleeps: [CachedSleepSession], sessions: [Session], now: Int) -> [HRSample] {
        let recent = sleeps.filter { $0.endTs <= now }.sorted { $0.endTs < $1.endTs }.suffix(nights)
        guard let first = recent.first else { return [] }
        return samples(from: first.startTs, sleeps: Array(recent), sessions: sessions.filter { $0.end > first.startTs && $0.end <= now },
                       now: now)
    }

    private static func samples(from: Int, sleeps recent: [CachedSleepSession], sessions: [Session], now: Int) -> [HRSample] {
        stride(from: from / 60 * 60, through: now, by: 60).map { ts in
            // Two slow waves and a little noise from the minute itself, so the same account comes out every time.
            let minute = Double(ts / 60)
            let wave = 3 * sin(minute / 23) + 2 * sin(minute / 7.3)
            let noise = Double((ts / 60 &* 2_654_435_761) >> 7 & 3) - 1.5
            if let night = recent.last(where: { $0.startTs <= ts && ts <= $0.endTs }) {
                let low = Double(night.restingHr ?? 54)
                let part = Double(ts - night.startTs) / Double(max(1, night.endTs - night.startTs))
                // Falls through the first half of the night and rises again towards waking.
                return HRSample(ts: ts, bpm: Int((low + 9 * pow(2 * part - 1.1, 2) + (wave + noise) * 0.5).rounded()))
            }
            if let session = sessions.first(where: { $0.start <= ts && ts <= $0.end }) {
                let ease = min(1, Double(min(ts - session.start, session.end - ts)) / 420)
                return HRSample(ts: ts, bpm: Int((84 + Double(session.bpm - 84) * ease + wave + noise).rounded()))
            }
            // A session's pulse comes down over the half hour after it.
            let after = sessions.map { ts - $0.end }.filter { $0 > 0 && $0 < 1_800 }.min()
            let settling = after.map { 22 * (1 - Double($0) / 1_800) } ?? 0
            return HRSample(ts: ts, bpm: Int((71 + 1.6 * wave + noise + settling).rounded()))
        }
    }

    /// The source the days with a pulse are counted from: one that holds no readings, so the daily pass has nothing to
    /// score and leaves the days as the account wrote them, while the charts still read the pulse. Without it the pass
    /// scored the last three days from their heart rate alone and dropped the account's own rows of the weeks before.
    static let dayOwner = "demo-days"

    public static func seed(store: WhoopStore, deviceId: String, sleeps: [CachedSleepSession], sessions: [Session],
                            now: Date) async throws {
        let hr = samples(sleeps: sleeps, sessions: sessions, now: Int(now.timeIntervalSince1970))
        guard !hr.isEmpty else { return }
        _ = try await store.insert(Streams(hr: hr), deviceId: deviceId)
        guard let first = hr.first?.ts else { return }
        try own(store: store, from: first, now: now)
    }

    /// The minutes since the account was written, up to now. It is written once, so an app opened again hours later had
    /// no pulse for them and Forgecore said the strap had measured too little. Calm minutes only: no session is invented.
    /// Does nothing in a store without the demo's own day owner, so it can never add a reading to a real account.
    @discardableResult
    public static func catchUp(store: WhoopStore, deviceId: String, now: Date) async throws -> Int {
        let end = Int(now.timeIntervalSince1970)
        guard let last = try await store.latestHRSampleTs(deviceId: deviceId), last + 60 <= end,
              try DeviceRegistryStore(dbQueue: store.registryWriter)
                  .dayOwner(StoreReader.localDayKey(Date(timeIntervalSince1970: Double(last))))?.deviceId == dayOwner
        else { return 0 }
        // Three days at most, as the first writing has.
        let from = max(last + 60, end - nights * 86_400)
        let nightsStored = try await store.sleepSessions(deviceId: deviceId, from: from - 86_400, to: end, limit: 10)
        let hr = samples(from: from, sleeps: nightsStored.filter { $0.endTs <= end }, sessions: [], now: end)
        guard !hr.isEmpty else { return 0 }
        _ = try await store.insert(Streams(hr: hr), deviceId: deviceId)
        try own(store: store, from: from, now: now)
        return hr.count
    }

    /// From the first day to two days past the last: a day's pass reads back over the 30 hours before it.
    private static func own(store: WhoopStore, from first: Int, now: Date) throws {
        let registry = DeviceRegistryStore(dbQueue: store.registryWriter)
        for ts in stride(from: first, through: Int(now.timeIntervalSince1970) + 2 * 86_400, by: 43_200) {
            try registry.setDayOwner(day: StoreReader.localDayKey(Date(timeIntervalSince1970: Double(ts))),
                                     deviceId: dayOwner, locked: true)
        }
    }
}
