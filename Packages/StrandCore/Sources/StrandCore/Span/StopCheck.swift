// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore

// StopCheck.swift: "Did you forget to stop?" for one stored workout.
//
// Reads what was measured and asks `ForgottenStop`. The wearer says yes, then the page calls `SessionSpan.set` with the end they
// chose, or no, then `keep` remembers it. Nothing is cut here.
//
// Analysis migration required: no.

public enum StopCheck {
    struct Answer: Codable { var keptEndTs: Int }

    /// nil: nothing to ask. Also when the wearer has answered, has shortened the workout already, or cannot change it here.
    /// `lastActionTs` is the last set ticked off or lap pressed, when the phone knows it: the store keeps no time for a set.
    public static func read(startTs: Int, sport: String, source: String, lastActionTs: Int? = nil, reader: StoreReader, dismissed: [String] = []) async throws -> ForgottenStop.Suggestion? {
        let s = try await SessionSpan.subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed)
        guard s.refusal == nil, s.original == nil else { return nil }
        let row = s.session.row, store = reader.store
        for id in ids(s) { if let r = try await store.raceRecord(.stopAnswer, id: id), let a: Answer = RaceLibrary.read(r), a.keptEndTs == row.endTs { return nil } }
        guard case .suggest(let found) = ForgottenStop.check(try await input(s, lastActionTs: lastActionTs, reader: reader)) else { return nil }
        // The workout has to last a minute, as after any cut.
        return found.endTs - row.startTs >= SessionSpan.minSeconds ? found : nil
    }

    static func input(_ s: SessionSpan.Subject, lastActionTs: Int?, reader: StoreReader) async throws -> ForgottenStop.Input {
        let row = s.session.row, store = reader.store
        var copies: [WorkoutCopy] = []
        for (key, _) in s.stored { if let c = try await store.workoutCopy(key) { copies.append(c) } }
        let evidence = SessionSpan.Evidence(copies)
        var ids = reader.rawPhysiologyReadIds
        for id in s.stored.map(\.key.deviceId) where !ids.contains(id) { ids.append(id) }
        var hr = await StoreReader.beatSupportedHRSamples(store: store, ids: ids, from: row.startTs, to: row.endTs, limit: SecondGrid.maxSeconds)
        if hr.isEmpty { hr = (evidence.timeline?.timedReadings ?? []).map { HRSample(ts: Int($0.ts), bpm: $0.bpm) } }
        var motion: [GravitySample] = []
        for id in ids {
            let found = try await store.gravitySamples(deviceId: id, from: row.startTs, to: row.endTs, limit: SecondGrid.maxSeconds)
            if found.count > motion.count { motion = found }
        }
        // The night of the day itself, else the last one within two weeks.
        let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(row.startTs)))
        let nights = await reader.restingHrByDay(fromDay: StudioDay.add(day, -14), toDay: day)
        let resting = nights.max { $0.key < $1.key }?.value
        let moving = evidence.lastMoving(end: row.endTs)
        let strength = s.native != nil || CardioModality.of(sport: row.sport) == .strength
        return .init(startTs: row.startTs, endTs: row.endTs, restingHR: resting, hr: hr, motion: motion, isStrength: strength, lastMovingTs: moving?.ts,
                     movingKnownToEnd: moving?.toEnd ?? false, lastActionTs: lastActionTs)
    }

    /// The wearer says the end is right. Asked again only when the end changes.
    public static func keep(startTs: Int, sport: String, source: String, reader: StoreReader, dismissed: [String] = [], now: Int) async throws {
        let s = try await SessionSpan.subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed)
        guard let id = ids(s).first else { throw SessionSpan.Refusal.notFound }
        try await RaceLibrary.write(.stopAnswer, id: id, Answer(keptEndTs: s.session.row.endTs), store: reader.store, now: now)
    }

    private static func ids(_ s: SessionSpan.Subject) -> [String] {
        s.stored.map { WhoopStore.spanId(deviceId: $0.key.deviceId, startTs: $0.key.startTs) } + (s.native.map { [WhoopStore.spanId(native: $0.id)] } ?? [])
    }
}

/// The words of the question.
public enum StopText {
    public static let title = CatalogPhrase("stop.title", "Did you forget to stop?")
    public static func line(_ s: ForgottenStop.Suggestion) -> CatalogPhrase { CatalogPhrase("stop.line", "The last %lld minutes look like rest.", [.int(s.restMinutes)]) }
    /// Before the time of `endTs`.
    public static let end = CatalogPhrase("stop.end", "Probable end")
    /// Under it, when only the pulse tells it.
    public static let unsure = CatalogPhrase("stop.unsure", "This comes from your heart rate alone, because your strap stored too little movement for this time. Check the time before you shorten the workout.")
    public static let shorten = CatalogPhrase("stop.shorten", "Shorten to this time")
    public static let choose = CatalogPhrase("stop.choose", "Choose another time")
    public static let keep = CatalogPhrase("stop.keep", "The end is right")
}
