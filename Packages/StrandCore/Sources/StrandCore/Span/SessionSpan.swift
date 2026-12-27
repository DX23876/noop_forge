import Foundation
import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore

// SessionSpan.swift: shortens a workout, and brings it back.
//
// The wearer cuts the start or the end of a session. From then on everything about it follows the shorter span: heart rate,
// load, calories, distance, climb, best times, records. The strap's readings are never cut; what belonged to the workout is
// kept as it was in one document (`RaceRecordKind.workoutSpan`) and written back unchanged when the wearer wants it.
//
// - A new cut always starts from the original, so a session can be made longer again up to where it once was.
// - A session made of several copies (strap, watch, a file) becomes one row while it is shortened. The imported copies
//   are kept away as `removedImport` does it, or the next sync would bring the long one back, and are let in again after.
// - A copy that arrives while the session is shortened belongs to the wearer as well: it stays when the original comes
//   back, and the next cut takes it into the document.
// - What cannot be worked out for the shorter span is left empty and named (`Values.unknown`), never guessed.
// - What the wearer typed stays as typed (`Values.typed`).
//
// Analysis migration required: no. The wearer's input changes, and the days it touches are scored again by name, as after
// any edited workout (`Change.analyse`).

public enum SessionSpan {
    /// The shortest session that can be kept, as for one entered by hand.
    public static let minSeconds = WorkoutSource.minManualSpanSeconds
    /// Heart rate has to cover this share of the minutes to stand for the span. Assumption.
    static let minCoverage = 0.5
    /// When less than this was covered in the part cut away, its climb is taken to be none. Assumption.
    static let standingStillM = 100.0

    public enum Refusal: String, Error, Codable, CaseIterable, Sendable {
        case notFound
        /// Shorter than `minSeconds`.
        case tooShort
        /// Outside the span the workout was recorded with.
        case outside
        /// Its times belong to another app's log or export and would be written again from there.
        case elsewhere
        /// The original could not be read. Nothing was changed.
        case unreadable
    }

    public enum Field: String, Codable, CaseIterable, Sendable { case heartRate, load, energy, distance, climb, steps, route }

    /// What the session shows for a span.
    public struct Values: Codable, Equatable, Sendable {
        public var startTs: Int
        public var endTs: Int
        /// Seconds without the recorded pauses.
        public var activeSeconds: Double
        public var avgHr: Int?
        public var maxHr: Int?
        public var strain: Double?
        public var energyKcal: Double?
        public var distanceM: Double?
        public var climbM: Double?
        /// The session had these, and for this span they are not known.
        public var unknown: [Field] = []
        /// Entered by the wearer and left as they are.
        public var typed: [Field] = []
    }

    public struct State: Encodable, Equatable, Sendable {
        public var startTs: Int
        public var endTs: Int
        public var originalStartTs: Int
        public var originalEndTs: Int
        /// Why the span cannot be changed here.
        public var refusal: Refusal?
        /// The recorded session came from Apple Health or Health Connect and is still there: the shorter one is never written beside it.
        public var isFromHealth = false
        public var isShortened: Bool { startTs != originalStartTs || endTs != originalEndTs }

        enum CodingKeys: String, CodingKey { case startTs, endTs, originalStartTs, originalEndTs, refusal, isFromHealth, isShortened }
        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(startTs, forKey: .startTs); try c.encode(endTs, forKey: .endTs)
            try c.encode(originalStartTs, forKey: .originalStartTs); try c.encode(originalEndTs, forKey: .originalEndTs)
            try c.encodeIfPresent(refusal, forKey: .refusal); try c.encode(isShortened, forKey: .isShortened)
            try c.encode(isFromHealth, forKey: .isFromHealth)
        }
    }

    /// A finished change, and what the phone has to do after it.
    public struct Change: Encodable, Equatable, Sendable {
        public var state: State
        /// The row the session shows now.
        public var startTs: Int
        public var sport: String
        public var source: String
        /// The start the phone's own files are filed under, before and now. Move the files when they differ; never cut them.
        public var filesFromStartTs: Int
        /// "start:end" of every span whose days are to be scored again.
        public var analyse: [String]
    }

    /// The document. `copies` are the rows as they were before the first cut.
    struct Original: Codable {
        struct Native: Codable, Equatable { var id: UUID; var startTs: Int; var endTs: Int }
        var version = 1
        var startTs: Int
        var endTs: Int
        /// The span in force.
        var now: [Int]
        var sessionId: String
        var copies: [WorkoutCopy]
        /// Which of `copies` the shortened row was made from.
        var base: Int?
        var native: Native?
        var loads: [WorkoutCopy.Cells]
        /// Links that exist only because of the cut.
        var links: [String]
        /// The origin of links that were there before the cut. Absent in documents from before it was kept.
        var origins: [String: String]?
    }

    /// A session with what a cut needs to know about it.
    struct Subject {
        var session: UnifiedTrainingSession
        var stored: [(key: WorkoutKey, row: WorkoutRow)]
        var native: NativeWorkout?
        var original: Original?
        var recordId: String?
        var refusal: Refusal?

        /// The row the cut in force wrote, by the id of its document; its sport may have been corrected since. An import is
        /// never it: a cut makes the wearer's own row of one.
        func wroteIt(_ s: (key: WorkoutKey, row: WorkoutRow)) -> Bool {
            recordId == WhoopStore.spanId(deviceId: s.key.deviceId, startTs: s.key.startTs) && WorkoutSource.removableImport(s.row.source) == nil
        }
        /// Copies that arrived since the cut and stand in no document.
        var late: [(key: WorkoutKey, row: WorkoutRow)] { original == nil ? [] : stored.filter { !wroteIt($0) } }
        /// The row that carries what the wearer corrected.
        var current: WorkoutRow? { original == nil ? stored.first?.row : stored.first(where: wroteIt)?.row }
    }

    // MARK: Reading

    static func subject(startTs: Int, sport: String, source: String, reader: StoreReader, dismissed: [String]) async throws -> Subject {
        let store = reader.store
        let from = startTs - 86_400, to = startTs + 86_400
        let all = await TrainingSessionResolver.read(reader: reader, from: from, to: to, dismissedDetectedSpans: dismissed)
        guard let session = all.sessions.first(where: { s in
            s.components.contains { $0.row.startTs == startTs && $0.row.sport == sport && $0.row.source == source }
        }) else { throw Refusal.notFound }
        let rows = await SessionMeasures.rows(store: store, from: from, to: to)
        var stored: [(key: WorkoutKey, row: WorkoutRow)] = [], native: NativeWorkout?, refusal: Refusal?
        for c in session.components {
            if c.row.source.lowercased().hasPrefix("native-training") {
                native = try await store.nativeWorkouts(from: c.row.startTs, to: c.row.startTs).first { NativeTrainingProjection.workoutRow($0).source == c.row.source }
                continue
            }
            switch WorkoutSource.classify(c.row.source) {
            case .manual, .confirmed, .apple, .activityFile: break
            default: refusal = .elsewhere
            }
            stored += rows.filter { $0.row.startTs == c.row.startTs && $0.row.endTs == c.row.endTs && $0.row.sport == c.row.sport && $0.row.source == c.row.source }
                .map { ($0.key, $0.row) }
        }
        guard !stored.isEmpty || native != nil || refusal != nil else { throw Refusal.notFound }
        var original: Original?, recordId: String?
        for id in stored.map({ WhoopStore.spanId(deviceId: $0.key.deviceId, startTs: $0.key.startTs) }) + (native.map { [WhoopStore.spanId(native: $0.id)] } ?? []) {
            guard let r = try await store.raceRecord(.workoutSpan, id: id) else { continue }
            guard let o: Original = RaceLibrary.read(r) else { throw Refusal.unreadable }
            (original, recordId) = (o, id)
            break
        }
        return Subject(session: session, stored: stored, native: native, original: original, recordId: recordId, refusal: refusal)
    }

    /// The shortened sessions among `rows`. The documents are large, so only those whose row starts with one of them are read.
    static func shortened(in rows: [WorkoutRow], store: WhoopStore) async throws -> [TrainingSessionResolver.ShortenedSession] {
        let ids = try await store.raceRecordIds(.workoutSpan)
        guard !ids.isEmpty else { return [] }
        let starts = Set(rows.map { "row|\($0.startTs)|" })
        var out: [TrainingSessionResolver.ShortenedSession] = []
        for id in ids where id.hasPrefix("native|") || starts.contains(where: id.hasPrefix) {
            if let r = try await store.raceRecord(.workoutSpan, id: id), let s: TrainingSessionResolver.ShortenedSession = RaceLibrary.read(r) { out.append(s) }
        }
        return out
    }

    static func state(_ s: Subject) -> State {
        let row = s.session.row, now = s.original?.now ?? []
        return State(startTs: now.first ?? row.startTs, endTs: now.last ?? row.endTs, originalStartTs: s.original?.startTs ?? row.startTs,
                     originalEndTs: s.original?.endTs ?? row.endTs, refusal: s.refusal, isFromHealth: s.original.map(isFromHealth) ?? s.stored.contains { isHealth($0.row.source) })
    }

    private static func isHealth(_ source: String) -> Bool {
        [WorkoutSource.appleHealthSource, WorkoutSource.healthConnectSource].contains(WorkoutSource.removableImport(source) ?? "")
    }
    private static func isFromHealth(_ o: Original) -> Bool { o.copies.contains { isHealth($0.cell("source")?.text ?? "") } }

    /// The starts of those among `rows` that are the shorter part of a session from a health store. An export leaves them out: the full
    /// session is there already, and the wearer would have it twice.
    public static func shortenedFromHealth(_ rows: [WorkoutRow], store: WhoopStore) async throws -> Set<Int> {
        let ids = try await store.raceRecordIds(.workoutSpan)
        guard !ids.isEmpty else { return [] }
        var out: Set<Int> = []
        for start in Set(rows.map(\.startTs)) {
            for id in ids where id.hasPrefix("row|\(start)|") {
                if let r = try await store.raceRecord(.workoutSpan, id: id), let o: Original = RaceLibrary.read(r), isFromHealth(o) { out.insert(start) }
            }
        }
        return out
    }

    /// Whether a session is shortened, from when to when it once went, and whether its span can be changed here.
    public static func state(startTs: Int, sport: String, source: String, reader: StoreReader, dismissed: [String] = []) async throws -> State {
        state(try await subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed))
    }

    // MARK: Changing

    /// What the session would show. Writes nothing.
    public static func preview(startTs: Int, sport: String, source: String, from: Int, to: Int, profile: UserProfile, reader: StoreReader,
                               dismissed: [String] = []) async throws -> Values {
        let s = try await subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed)
        let o = try await original(s, from: from, to: to, store: reader.store)
        if from == o.startTs, to == o.endTs { return Self.originalValues(o, session: s.session) }
        return try await cut(o, s, from: from, to: to, profile: profile, reader: reader, now: 0).values
    }

    /// Shortens the session, or changes an earlier cut. The whole original span brings it back.
    @discardableResult
    public static func set(startTs: Int, sport: String, source: String, from: Int, to: Int, profile: UserProfile, reader: StoreReader,
                           dismissed: [String] = [], now: Int) async throws -> Change {
        let store = reader.store
        let s = try await subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed)
        var o = try await original(s, from: from, to: to, store: store)
        if from == o.startTs, to == o.endTs { return try await restore(s, store: store, now: now) }
        let made = try await cut(o, s, from: from, to: to, profile: profile, reader: reader, now: now)
        o.now = [from, to]

        var w = WorkoutSpanWrite()
        w.remove = s.stored.map(\.key)
        w.hide = (s.original == nil ? s.stored : s.late).filter { WorkoutSource.removableImport($0.row.source) != nil }.map(\.key)
        w.insert = made.copy.map { [$0] } ?? []
        w.native = s.native.map { (id: $0.id, startTs: from, endTs: to) }
        w.forgetLoads = [o.sessionId]
        // The rating, the name and the wearer's merge decisions hang on the session's id, so its new parts keep it.
        let before = Dictionary((try await store.trainingSessionLinks()).map { ($0.componentKey, $0.origin) }, uniquingKeysWith: { a, _ in a })
        let parts = (made.row.map { [$0] } ?? []) + (s.native.map { n in
            var moved = n; moved.startedAt = from; moved.endedAt = to
            return [NativeTrainingProjection.workoutRow(moved)]
        } ?? [])
        w.unlink = o.links
        // The link of a strength log to its own recording says more than ours and stays.
        let links = parts.map(componentKey).filter { before[$0] != "native-lifecycle" }
        w.link = links.map { TrainingSessionLinkRow(componentKey: $0, sessionId: o.sessionId, origin: TrainingSessionResolver.spanOrigin, updatedAtTs: now) }
        for key in links { if let old = before[key], old != TrainingSessionResolver.spanOrigin { o.origins = (o.origins ?? [:]).merging([key: old]) { a, _ in a } } }
        o.links = links.filter { before[$0] == nil || o.links.contains($0) }
        // What the wearer answered about this session goes along with its new start; the earlier keys keep it for the way back.
        if let row = made.row { w.carryDecisions += s.stored.map { (componentKey($0.row), componentKey(row)) } }
        if let n = s.native, let moved = parts.last { w.carryDecisions.append((componentKey(NativeTrainingProjection.workoutRow(n)), componentKey(moved))) }
        if let key = made.copy?.key { w.carryHeat = s.stored.reversed().map { ($0.key, key) } }
        let id = made.copy.map { WhoopStore.spanId(deviceId: $0.deviceId, startTs: $0.startTs) } ?? s.native.map { WhoopStore.spanId(native: $0.id) } ?? ""
        w.dropRecord = s.recordId == id ? nil : s.recordId
        w.record = RaceRecord(id: id, json: String(decoding: try JSONEncoder().encode(o), as: UTF8.self), updatedAt: now)
        try await store.writeWorkoutSpan(w)

        let shown = made.row ?? parts[0]
        return Change(state: State(startTs: from, endTs: to, originalStartTs: o.startTs, originalEndTs: o.endTs, isFromHealth: isFromHealth(o)), startTs: shown.startTs, sport: shown.sport,
                      source: shown.source, filesFromStartTs: s.session.row.startTs,
                      analyse: spans([(o.startTs, o.endTs), (s.session.row.startTs, s.session.row.endTs), (from, to)]))
    }

    /// Brings the session back as it was. A sport or a note the wearer corrected since stays corrected.
    @discardableResult
    public static func restore(startTs: Int, sport: String, source: String, reader: StoreReader, dismissed: [String] = [], now: Int) async throws -> Change {
        try await restore(try await subject(startTs: startTs, sport: sport, source: source, reader: reader, dismissed: dismissed), store: reader.store, now: now)
    }

    private static func restore(_ s: Subject, store: WhoopStore, now: Int) async throws -> Change {
        guard let o = s.original, let recordId = s.recordId else {
            let row = s.session.row
            return Change(state: state(s), startTs: row.startTs, sport: row.sport, source: row.source, filesFromStartTs: row.startTs, analyse: [])
        }
        var w = WorkoutSpanWrite()
        // Only what the cut wrote. Whatever came since is no part of the document and would be gone for good.
        w.remove = s.stored.filter(s.wroteIt).map(\.key)
        w.insert = o.copies
        if let base = o.base, o.copies.indices.contains(base), let current = s.current { w.insert[base] = corrected(o, base, by: current) }
        if let base = o.base, w.insert.indices.contains(base), let current = s.stored.first(where: s.wroteIt) {
            let r = current.row, copy = w.insert[base]
            let back = WorkoutRow(startTs: copy.startTs, endTs: r.endTs, sport: copy.sport, source: copy.cell("source")?.text ?? r.source, durationS: nil, energyKcal: nil, avgHr: nil,
                                  maxHr: nil, strain: nil, distanceM: nil, zonesJSON: nil, notes: nil, steps: nil)
            w.carryDecisions = [(componentKey(r), componentKey(back))]
            w.carryHeat = [(current.key, w.insert[base].key)]
        }
        w.show = o.copies.map(\.key)
        w.native = o.native.map { (id: $0.id, startTs: $0.startTs, endTs: $0.endTs) }
        w.unlink = o.links
        // Links that were there before the cut are ordinary ones again.
        let mine = try await store.trainingSessionLinks().filter { $0.sessionId == o.sessionId }
        w.link = mine.filter { $0.origin == TrainingSessionResolver.spanOrigin && !o.links.contains($0.componentKey) }
            .map { TrainingSessionLinkRow(componentKey: $0.componentKey, sessionId: $0.sessionId, origin: o.origins?[$0.componentKey] ?? "automatic", updatedAtTs: now) }
        // Copies that came during the cut are joined to the session, not to the row it had then: the row that comes back keeps them.
        if let base = o.base, w.insert.indices.contains(base) {
            let c = w.insert[base], key = "\(c.cell("source")?.text ?? "")|\(c.startTs)|\(WorkoutSource.sportKey(c.sport))"
            if !mine.contains(where: { $0.componentKey == key && !o.links.contains(key) }), mine.contains(where: { !o.links.contains($0.componentKey) && $0.componentKey != key }) {
                w.link.append(TrainingSessionLinkRow(componentKey: key, sessionId: o.sessionId, origin: "automatic", updatedAtTs: now))
            }
        }
        w.forgetLoads = [o.sessionId]
        // With another copy beside it the stored load is no longer the session's.
        w.loads = s.late.isEmpty ? o.loads : []
        w.dropRecord = recordId
        try await store.writeWorkoutSpan(w)
        let row = s.session.row, back = o.base.map { w.insert[$0] }
        return Change(state: State(startTs: o.startTs, endTs: o.endTs, originalStartTs: o.startTs, originalEndTs: o.endTs),
                      startTs: back?.startTs ?? o.startTs, sport: back?.sport ?? row.sport, source: back?.cell("source")?.text ?? row.source,
                      filesFromStartTs: row.startTs, analyse: spans([(row.startTs, row.endTs), (o.startTs, o.endTs)]))
    }

    private static func spans(_ all: [(Int, Int)]) -> [String] {
        all.reduce(into: []) { out, s in let t = "\(s.0):\(s.1)"; if !out.contains(t) { out.append(t) } }
    }

    static func componentKey(_ row: WorkoutRow) -> String { "\(row.source)|\(row.startTs)|\(WorkoutSource.sportKey(row.sport))" }

    /// The document of a session: the one there is, or a new one from what is stored now.
    private static func original(_ s: Subject, from: Int, to: Int, store: WhoopStore) async throws -> Original {
        if let r = s.refusal { throw r }
        guard to - from >= minSeconds else { throw Refusal.tooShort }
        if var o = s.original {
            guard from >= o.startTs, to <= o.endTs else { throw Refusal.outside }
            for (key, _) in s.late where !o.copies.contains(where: { $0.key == key }) { if let c = try await store.workoutCopy(key) { o.copies.append(c) } }
            if o.base == nil { o.base = o.copies.indices.first }
            return o
        }
        let row = s.session.row
        guard from >= row.startTs, to <= row.endTs else { throw Refusal.outside }
        var copies: [WorkoutCopy] = []
        for (key, _) in s.stored { if let c = try await store.workoutCopy(key) { copies.append(c) } }
        // The wearer's own recording first; else the copy the session shows, else the first.
        func own(_ c: WorkoutCopy) -> Bool { WorkoutSource.removableImport(c.cell("source")?.text ?? "") == nil }
        let base = copies.firstIndex(where: own) ?? copies.firstIndex { $0.startTs == row.startTs && $0.sport == row.sport } ?? copies.indices.first
        return Original(startTs: row.startTs, endTs: row.endTs, now: [row.startTs, row.endTs], sessionId: s.session.id, copies: copies, base: base,
                        native: s.native.map { .init(id: $0.id, startTs: $0.startedAt, endTs: $0.endedAt) },
                        loads: try await store.trainingSessionLoadCells([s.session.id]), links: [])
    }

    /// The original row with the sport and the note as they stand now.
    private static func corrected(_ o: Original, _ base: Int, by row: WorkoutRow) -> WorkoutCopy {
        var c = o.copies[base]
        // An imported row keeps its own name: the next sync would write it beside a renamed one.
        if WorkoutSource.removableImport(c.cell("source")?.text ?? "") == nil {
            c = c.moved(to: WorkoutKey(deviceId: c.deviceId, startTs: c.startTs, sport: row.sport))
        }
        // The cut showed the note of whichever copy had one; only another text is the wearer's.
        let shown = ([o.copies[base]] + o.copies).lazy.compactMap { $0.cell("notes")?.text }.first
        if row.notes != shown { c.set("notes", StoredCell(row.notes)) }
        return c
    }

    // MARK: The clock of a shortened session

    /// The span in force of a stored workout, nil when it is not shortened. For what the phones hand over later.
    static func inForce(_ key: WorkoutKey, store: WhoopStore) async throws -> ClosedRange<Int>? {
        guard let r = try await store.raceRecord(.workoutSpan, id: WhoopStore.spanId(deviceId: key.deviceId, startTs: key.startTs)),
              let o: Original = RaceLibrary.read(r), o.now.count == 2, o.now[0] <= o.now[1] else { return nil }
        return o.now[0]...o.now[1]
    }

    private static func originalValues(_ o: Original, session: UnifiedTrainingSession) -> Values {
        func first(_ name: String) -> StoredCell? {
            ((o.base.map { [o.copies[$0]] } ?? []) + o.copies).lazy.compactMap { $0.cell(name) }.first { $0 != .null }
        }
        return Values(startTs: o.startTs, endTs: o.endTs, activeSeconds: first("durationS")?.double ?? Double(o.endTs - o.startTs), avgHr: first("avgHr")?.int,
                      maxHr: first("maxHr")?.int, strain: first("strain")?.double, energyKcal: first("energyKcal")?.double, distanceM: first("distanceM")?.double,
                      climbM: o.copies.lazy.compactMap { $0.tables["workoutElevation"]?.first?["ascentM"]?.double }.first)
    }
}

extension WorkoutCopy {
    /// A value of the workout row itself.
    func cell(_ name: String) -> StoredCell? { tables["workout"]?.first?[name] }
    mutating func set(_ name: String, _ value: StoredCell) { if tables["workout"]?.isEmpty == false { tables["workout"]![0][name] = value } }
}
