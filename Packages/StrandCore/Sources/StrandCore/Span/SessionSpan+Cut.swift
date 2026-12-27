import Foundation
import StrandAnalytics
import StrandTraining
import WhoopProtocol
import WhoopStore

// SessionSpan+Cut.swift: the shorter row out of the original, and everything about it.
//
// Shares, not second sums: distance and climb of a part are the share of the way (or of the height) that lies in it, times
// what the session showed. So a part never disagrees with its whole.
//
// Analysis migration required: no.

extension SessionSpan {
    struct Cut {
        var values: Values
        /// The one stored row, nil for a strength log without a recording beside it.
        var copy: WorkoutCopy?
        var row: WorkoutRow?
    }

    static func cut(_ o: Original, _ s: Subject, from: Int, to: Int, profile: UserProfile, reader: StoreReader, now: Int) async throws -> Cut {
        var v = Values(startTs: from, endTs: to, activeSeconds: Double(to - from))
        guard let base = o.base else { return Cut(values: v) }
        let store = reader.store
        var copy = o.copies[base]
        func first(_ name: String) -> StoredCell? { ([copy] + o.copies).lazy.compactMap { $0.cell(name) }.first { $0 != .null } }
        let evidence = Evidence(o)

        // Time without the pauses: the recorded ones, else the share the whole session had.
        let whole = Double(o.endTs - o.startTs), active = first("durationS")?.double ?? whole
        if let t = evidence.timeline, let a = t.activeSeconds(atUnixSeconds: Double(from)), let b = t.activeSeconds(atUnixSeconds: Double(to)), b > a {
            v.activeSeconds = b - a
        } else if whole > 0, active < whole { v.activeSeconds = Double(to - from) * active / whole }

        // Distance.
        let distance = first("distanceM")?.double ?? evidence.track?.meters
        let share = evidence.share(from: from, to: to)
        if let distance, distance > 0 {
            if let share { v.distanceM = distance * share }
            else if evidence.isMeasured { v.unknown.append(.distance) }
            else { v.distanceM = distance; v.typed.append(.distance) }
        }

        // Heart rate, load and calories.
        let hr = await heartRate(o, evidence, from: from, to: to, reader: reader)
        let typedHr = first("maxHr") == nil && first("strain") == nil ? first("avgHr")?.int : nil
        let entered = copy.tables["workoutEnergySource"]?.first?["kind"]?.text == WorkoutEnergySource.entered.rawValue
        let sport = s.current?.sport ?? copy.sport
        let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(from)))
        let resting = await reader.restingHrByDay(fromDay: day, toDay: day)[day]
        let effortResting = await reader.storedEffortRestingHRByDay(fromDay: day, toDay: day)[day]
        let peaks = await EnergyCorrections.peakMETByDay(store: store, deviceId: reader.activeDeviceId, fromDay: day, toDay: day)
        let hrMax = profile.maxHR ?? MaxHeartRate.resolve(override: nil, age: profile.age).bpm ?? Double(StrainScorer.defaultMaxHR())
        let scored = ManualWorkoutRescore.scored(windowSamples: hr, profile: profile, hrMax: hrMax, restingHR: resting, effortRestingHR: effortResting,
                                                 sport: sport, distanceM: v.distanceM, peakMET: EnergyModelRefresh.peakMET(on: day, in: peaks))
        v.avgHr = typedHr ?? scored?.avgHr; v.maxHr = scored?.maxHr; v.strain = scored?.strain; v.energyKcal = scored?.kcal
        if typedHr != nil { v.typed.append(.heartRate) }
        if v.avgHr == nil, first("avgHr") != nil { v.unknown.append(.heartRate) }
        if v.strain == nil, first("strain") != nil { v.unknown.append(.load) }
        if entered, let kcal = copy.cell("energyKcal")?.double { v.energyKcal = kcal; v.typed.append(.energy) }
        else if v.energyKcal == nil, (first("energyKcal")?.double ?? 0) > 0 { v.unknown.append(.energy) }
        if (first("steps")?.int ?? 0) > 0 { v.unknown.append(.steps) }

        // Climb.
        let heights = ([copy] + o.copies).lazy.compactMap { $0.tables["workoutElevation"]?.first }.first
        var elevation: WorkoutCopy.Cells?
        if let heights, let up = heights["ascentM"]?.double {
            let down = heights["descentM"]?.double
            if let distance, let share, distance * (1 - share) < standingStillM { elevation = heights; v.climbM = up }
            else if let part = evidence.climbShare(from: from, to: to) {
                elevation = heights
                elevation?["ascentM"] = .double(up * part.up)
                elevation?["descentM"] = StoredCell(down.map { $0 * part.down })
                v.climbM = up * part.up
            } else { v.unknown.append(.climb) }
        }

        // The rows. An import becomes the wearer's own row under the strap.
        let imported = WorkoutSource.removableImport(copy.cell("source")?.text ?? "") != nil
        let key = WorkoutKey(deviceId: imported ? reader.activeDeviceId : copy.deviceId, startTs: from, sport: sport)
        var tables: [String: [WorkoutCopy.Cells]] = ["workout": copy.tables["workout"] ?? []]
        if let elevation { tables["workoutElevation"] = [elevation] }
        tables["workoutLap"] = laps(copy.tables["workoutLap"] ?? [], start: copy.startTs, from: from, to: to)
        tables["sessionSeries"] = evidence.series.compactMap { cells(part(of: $0, from: from, to: to), now: now) }
        tables["sessionPoolLength"] = lengths(o, from: from, to: to)
        tables["workoutRecording"] = recordings(copy, values: v, descentM: elevation?["descentM"]?.double)
        tables["workoutEnergySource"] = v.energyKcal == nil ? [] : (copy.tables["workoutEnergySource"] ?? [["kind": .text(WorkoutEnergySource.computed.rawValue), "updatedAtTs": .int(Int64(now))]])
        let line = first("routePolyline")?.text
        if let track = evidence.track, track.isTimed {
            if let cutTrack = part(of: track, from: from, to: to),
               let d = RouteDigests.row(key, evidence.trackSource, cutTrack, asked: true, now: now) {
                tables["routeDigest"] = [["source": .text(d.source), "version": .int(Int64(d.version)), "pointsAsked": .int(1), "track": .text(d.track),
                                          "marks": .text(d.marks), "updatedTs": .int(Int64(now))]]
                if line != nil { copy.set("routePolyline", .text(RouteMatch.encode(cutTrack.fixes))) }
            } else if line != nil { copy.set("routePolyline", .null) }
        } else if line != nil || evidence.track != nil { v.unknown.append(.route) }
        copy.set("endTs", .int(Int64(to)))
        copy.set("durationS", .double(v.activeSeconds))
        copy.set("avgHr", StoredCell(v.avgHr)); copy.set("maxHr", StoredCell(v.maxHr)); copy.set("strain", StoredCell(v.strain))
        copy.set("energyKcal", StoredCell(v.energyKcal)); copy.set("distanceM", StoredCell(v.distanceM))
        copy.set("zonesJSON", .null); copy.set("steps", .null)
        copy.set("notes", s.original == nil ? first("notes") ?? .null : s.current.map { StoredCell($0.notes) } ?? first("notes") ?? .null)
        if imported { copy.set("source", .text("manual")) }
        tables["workout"] = copy.tables["workout"]
        let made = WorkoutCopy(key: key, tables: tables.filter { !$0.value.isEmpty }).moved(to: key)
        return Cut(values: v, copy: made, row: WorkoutRow(startTs: from, endTs: to, sport: sport, source: made.cell("source")?.text ?? "manual", durationS: v.activeSeconds,
                                                          energyKcal: v.energyKcal, avgHr: v.avgHr, maxHr: v.maxHr, strain: v.strain, distanceM: v.distanceM, zonesJSON: nil,
                                                          notes: made.cell("notes")?.text, steps: nil))
    }

    // MARK: Evidence

    /// What the copies of a session measured, second by second.
    struct Evidence {
        var timeline: WorkoutRecordingTimeline?
        var track: RouteTrack?
        var trackSource = RouteDigests.Source.line
        /// One series of each kind and source.
        var series: [SessionSeries] = []
        var pool: [(ts: Int, meters: Double)] = []
        /// Something recorded this session, so its distance was measured and not typed.
        var isMeasured: Bool

        init(_ o: Original) { self.init((o.base.map { [o.copies[$0]] } ?? []) + o.copies.enumerated().filter { $0.offset != o.base }.map(\.element)) }

        /// The copy to be believed first comes first.
        init(_ ordered: [WorkoutCopy]) {
            timeline = ordered.lazy.compactMap { c in c.tables["workoutRecording"]?.first?["payloadJSON"]?.text }.compactMap(SessionSpan.timelines).first?.first
            var best: (RouteDigests.Source, RouteTrack)?
            for d in ordered.compactMap({ $0.tables["routeDigest"]?.first }) {
                guard let source = d["source"]?.text.flatMap(RouteDigests.Source.init(rawValue:)), let json = d["track"]?.text,
                      let t = (try? JSONDecoder().decode(RouteDigests.Packed.self, from: Data(json.utf8)))?.track else { continue }
                if best.map({ source.rank < $0.0.rank }) ?? true { best = (source, t) }
            }
            if let best { trackSource = best.0; track = best.1 }
            var found: [String: SessionSeries] = [:]
            for row in ordered.flatMap({ $0.tables["sessionSeries"] ?? [] }) {
                guard let kind = row["kind"]?.text.flatMap(MeasuredKind.init(rawValue:)), let source = row["source"]?.text.flatMap(MeasureSource.init(rawValue:)),
                      let first = row["firstTs"]?.int, let blob = row["samples"]?.blob,
                      let s = SessionSeries(kind: kind, source: source, firstTs: first, packed: blob) else { continue }
                let id = kind.rawValue + "|" + source.rawValue
                found[id] = found[id].map { $0.joined(with: s) ?? $0 } ?? s
            }
            series = found.sorted { $0.key < $1.key }.map(\.value)
            for c in ordered where pool.isEmpty {
                pool = (c.tables["sessionPoolLength"] ?? []).compactMap { r in
                    guard let ts = r["lengthStartTs"]?.double, let m = r["meters"]?.double else { return nil }
                    return (Int(ts), m)
                }
            }
            // A clock that saw no way, as on a treadmill, does not make the typed distance a measured one.
            isMeasured = (timeline?.distanceM ?? 0) > 0 || track != nil || !series.isEmpty || !pool.isEmpty
                || ordered.contains { WorkoutSource.removableImport($0.cell("source")?.text ?? "") != nil || !($0.cell("routePolyline")?.text ?? "").isEmpty }
        }

        private func best(_ kind: MeasuredKind) -> SecondGrid? {
            var best: SessionSeries?
            for s in series where s.kind == kind { best = best.map { SessionSeries.better($0, s) } ?? s }
            return best?.grid
        }

        /// The last second something measured the wearer going, and whether it was still measuring at `end`: the position, a
        /// speed, a cadence, a power. nil when nothing did. The last 60 m of a way are the drift of a phone lying still.
        func lastMoving(end: Int) -> (ts: Int, toEnd: Bool)? {
            var found: [(ts: Int, toEnd: Bool)] = []
            if let t = track, t.isTimed, let last = t.times.last, let there = t.along.firstIndex(where: { $0 >= t.meters - 60 }) {
                found.append((Int(t.times[there].rounded(.up)), last >= Double(end - 120)))
            }
            for (kind, least) in [(MeasuredKind.speed, 0.8), (.cadence, 20), (.power, 20), (.runningPower, 20)] {
                guard let g = best(kind), let i = g.values.lastIndex(where: { ($0 ?? 0) >= least }) else { continue }
                found.append((g.firstTs + i + 1, (g.values.lastIndex { $0 != nil } ?? 0) + g.firstTs >= end - 120))
            }
            guard let latest = found.map(\.ts).max() else { return nil }
            return (latest, found.contains(where: \.toEnd))
        }

        /// The share of the way that lies in a span; nil when nothing timed measured it.
        func share(from: Int, to: Int) -> Double? {
            if let t = track, t.isTimed, t.meters > 0 {
                func at(_ ts: Double) -> Double {
                    guard let j = t.times.firstIndex(where: { $0 >= ts }) else { return t.meters }
                    guard j > 0 else { return 0 }
                    let span = t.times[j] - t.times[j - 1]
                    return t.along[j - 1] + (t.along[j] - t.along[j - 1]) * (span > 0 ? (ts - t.times[j - 1]) / span : 1)
                }
                return min(1, max(0, (at(Double(to)) - at(Double(from))) / t.meters))
            }
            if let g = best(.speed) {
                let all = g.values.reduce(0.0) { $0 + ($1 ?? 0) }
                if all > 0 { return min(1, g.measured(from: from, to: to).reduce(0, +) / all) }
            }
            let all = pool.reduce(0.0) { $0 + $1.meters }
            return all > 0 ? pool.filter { $0.ts >= from && $0.ts < to }.reduce(0) { $0 + $1.meters } / all : nil
        }

        /// The share of the height gained and lost in a span, from the measured height. Steps of 3 m, as the phones count.
        func climbShare(from: Int, to: Int) -> (up: Double, down: Double)? {
            guard let g = best(.altitude) else { return nil }
            func sums(_ values: [Double]) -> (up: Double, down: Double) {
                guard var anchor = values.first else { return (0, 0) }
                var up = 0.0, down = 0.0
                for v in values where abs(v - anchor) >= 3 { if v > anchor { up += v - anchor } else { down += anchor - v }; anchor = v }
                return (up, down)
            }
            let all = sums(g.values.compactMap { $0 }), part = sums(g.measured(from: from, to: to))
            guard all.up > 0 || all.down > 0 else { return nil }
            return (all.up > 0 ? min(1, part.up / all.up) : 1, all.down > 0 ? min(1, part.down / all.down) : 1)
        }
    }

    /// The heart rate of a span from whichever source covers it best: the strap, the recording, the minutes a health store
    /// keeps. Empty when none covers half of its minutes.
    private static func heartRate(_ o: Original, _ e: Evidence, from: Int, to: Int, reader: StoreReader) async -> [HRSample] {
        var ids = reader.rawPhysiologyReadIds
        for id in o.copies.map(\.deviceId) where !ids.contains(id) { ids.append(id) }
        var all = [await StoreReader.beatSupportedHRSamples(store: reader.store, ids: ids, from: from, to: to, limit: SecondGrid.maxSeconds)]
        all.append((e.timeline?.timedReadings ?? []).filter { $0.ts >= Double(from) && $0.ts <= Double(to) }.map { HRSample(ts: Int($0.ts), bpm: $0.bpm) })
        let metadata = (try? await reader.store.workoutSourceMetadata(from: o.startTs - 600, to: o.endTs)) ?? []
        for c in o.copies {
            guard let source = c.cell("source")?.text, WorkoutSource.removableImport(source) != nil else { continue }
            let known = metadata.first { $0.source == source && $0.startTs == c.startTs && $0.sport == c.sport }?.componentKey
            for key in [known, WorkoutHeartRateFills.healthConnectBucketKey(startTs: c.startTs, sport: c.sport)].compactMap({ $0 }) {
                let minutes = (try? await reader.store.workoutHeartRateBuckets(componentKey: key)) ?? []
                // One mean stands for its minute.
                all.append(minutes.filter { $0.bucketStart >= from - 30 && $0.bucketStart < to }.flatMap { m in
                    [HRSample(ts: max(from, m.bucketStart), bpm: Int(m.bpm.rounded())), HRSample(ts: min(to, m.bucketStart + 59), bpm: Int(m.bpm.rounded()))]
                })
            }
        }
        func minutes(_ h: [HRSample]) -> Int { Set(h.map { ($0.ts - from) / 60 }).count }
        let best = all.dropFirst().reduce(all[0]) { minutes($1) > minutes($0) ? $1 : $0 }
        return Double(minutes(best)) >= minCoverage * Double(to - from) / 60 ? best : []
    }

    // MARK: Parts

    static func part(of track: RouteTrack, from: Int, to: Int) -> RouteTrack? {
        let inside = track.times.indices.filter { track.times[$0] >= Double(from) && track.times[$0] <= Double(to) }
        guard let a = inside.first, let b = inside.last, b > a else { return nil }
        return RouteTrack(fixes: Array(track.fixes[a...b]), times: Array(track.times[a...b]), breaks: track.breaks.filter { $0 > a && $0 <= b }.map { $0 - a })
    }

    private static func part(of s: SessionSeries, from: Int, to: Int) -> SessionSeries? {
        let a = max(s.grid.firstTs, from), b = min(s.grid.endTs, to)
        guard b > a else { return nil }
        return SessionSeries(kind: s.kind, source: s.source, grid: SecondGrid(firstTs: a, values: Array(s.grid.values[(a - s.grid.firstTs)..<(b - s.grid.firstTs)])))
    }

    private static func cells(_ s: SessionSeries?, now: Int) -> WorkoutCopy.Cells? {
        guard let s, s.grid.measuredSeconds > 0 else { return nil }
        return ["kind": .text(s.kind.rawValue), "source": .text(s.source.rawValue), "firstTs": .int(Int64(s.grid.firstTs)),
                "measuredSeconds": .int(Int64(s.grid.measuredSeconds)), "updatedAtTs": .int(Int64(now)), "samples": .blob(s.packed)]
    }

    /// The laps follow each other from the start of the workout. One the cut goes through is shortened; a lap of a running track is
    /// left out then, since a part of it is no lap.
    private static func laps(_ rows: [WorkoutCopy.Cells], start: Int, from: Int, to: Int) -> [WorkoutCopy.Cells] {
        var t = Double(start), out: [WorkoutCopy.Cells] = []
        for row in rows.sorted(by: { ($0["idx"]?.int ?? 0) < ($1["idx"]?.int ?? 0) }) {
            let seconds = row["seconds"]?.double ?? 0, a = max(t, Double(from)), b = min(t + seconds, Double(to))
            t += seconds
            guard b - a >= 1, seconds > 0, row["kind"]?.text != IntervalLibrary.trackLap || seconds - (b - a) < 1 else { continue }
            var kept = row
            kept["idx"] = .int(Int64(out.count))
            kept["seconds"] = .double(b - a)
            kept["meters"] = .double((row["meters"]?.double ?? 0) * (b - a) / seconds)
            out.append(kept)
        }
        return out
    }

    private static func lengths(_ o: Original, from: Int, to: Int) -> [WorkoutCopy.Cells] {
        var bySource: [String: [WorkoutCopy.Cells]] = [:]
        for c in o.copies {
            for (source, rows) in Dictionary(grouping: c.tables["sessionPoolLength"] ?? [], by: { $0["source"]?.text ?? "" }) where bySource[source] == nil {
                bySource[source] = rows.filter { ($0["lengthStartTs"]?.double).map { $0 >= Double(from) && $0 < Double(to) } ?? false }
                    .sorted { ($0["idx"]?.int ?? 0) < ($1["idx"]?.int ?? 0) }.enumerated().map { i, r in r.merging(["idx": .int(Int64(i))]) { $1 } }
            }
        }
        return bySource.sorted { $0.key < $1.key }.flatMap(\.value)
    }

    /// The recordings in a stored payload. Only the timeline is known here; the rest belongs to the phone.
    static func timelines(_ payload: String) -> [WorkoutRecordingTimeline]? {
        struct Item: Decodable { var timeline: WorkoutRecordingTimeline }
        let all = try? JSONDecoder().decode([Item].self, from: Data(payload.utf8)).map(\.timeline)
        // Two recordings merged into one session have two clocks: no single one tells the time.
        return all?.count == 1 ? all : nil
    }

    /// The recording with its timeline cut and its row changed; the phone's own part of the document stays as it is. None
    /// when it cannot be cut, so that nothing goes on telling the old splits.
    private static func recordings(_ copy: WorkoutCopy, values v: Values, descentM: Double?) -> [WorkoutCopy.Cells] {
        guard let payload = copy.tables["workoutRecording"]?.first?["payloadJSON"]?.text, let timeline = timelines(payload)?.first,
              let part = timeline.part(from: Double(v.startTs), to: Double(v.endTs), distanceM: v.distanceM, ascentM: v.climbM, descentM: descentM),
              var items = (try? JSONSerialization.jsonObject(with: Data(payload.utf8))) as? [[String: Any]],
              let encoded = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(part)) else { return [] }
        items[0]["timeline"] = encoded
        if var row = items[0]["row"] as? [String: Any] {
            row["startTs"] = v.startTs; row["endTs"] = v.endTs; row["durationS"] = v.activeSeconds
            row["avgHr"] = v.avgHr; row["maxHr"] = v.maxHr; row["strain"] = v.strain; row["energyKcal"] = v.energyKcal; row["distanceM"] = v.distanceM
            row["zonesJSON"] = nil; row["steps"] = nil
            items[0]["row"] = row
        }
        guard let data = try? JSONSerialization.data(withJSONObject: items, options: .sortedKeys) else { return [] }
        return [["payloadJSON": .text(String(decoding: data, as: UTF8.self))]]
    }
}
