import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The day page for Android (`day.page`, `day.week`): the line, its rows and the entries along it, built by the same
/// functions as on the iPhone (`DayTrail`, `DayPage`). The host hands in what its pages already read (nights, naps,
/// sessions, drinks, coffees, weigh-ins, ECGs, moments, bedtime) and the zone edges; the core reads the pulse, the food
/// log, the ended fasts and the training plan.
enum CoreDayPage {
    struct Row: Encodable { var id: String, kind: String, entry: String?, from: Int, to: Int, ahead: Bool, minHeight: Double, quiet: Bool }
    struct Around: Encodable { var before: Int?, during: Int?, after: Int? }
    struct Out: Encodable {
        var from: Int, to: Int, now: Int
        /// One level per `step` seconds from `from`; nil where nothing was measured or the time has not come.
        var step: Int, levels: [Double?], states: [String]
        var rows: [Row], entries: [DayPage.Entry], around: [String: Around]
    }
    struct Week: Encodable { var days: [[Double?]] }

    private static func number(_ any: Any?) -> Double? { (any as? NSNumber)?.doubleValue }
    private static func int(_ any: Any?) -> Int? { (any as? NSNumber)?.intValue }

    static func anchors(_ args: [String: Any]) -> [Double] {
        let edges = (args["zoneLowerBpm"] as? [NSNumber] ?? []).map(\.doubleValue).sorted()
        let zones = HRZoneSet(zones: edges.enumerated().map { i, lower in
            HRZone(number: i + 1, lower: lower, upper: i + 1 < edges.count ? edges[i + 1] : lower + 20, lowerPct: 0, upperPct: 0)
        }, maxHR: (edges.last ?? 180) + 20, source: "android")
        return HeartRateColorScale.anchors(zones: zones, restingHR: number(args["restingHR"]))
    }

    static func input(_ args: [String: Any]) -> DayPage.Input {
        func rows(_ key: String) -> [[String: Any]] { args[key] as? [[String: Any]] ?? [] }
        func sleep(_ n: [String: Any]) -> DayPage.Sleep? {
            guard let start = int(n["start"]), let end = int(n["end"]) else { return nil }
            return .init(start: start, end: end, minutes: number(n["asleep"]) ?? 0)
        }
        var input = DayPage.Input()
        input.nights = rows("nights").compactMap(sleep)
        input.naps = rows("naps").compactMap(sleep)
        input.workouts = rows("workouts").compactMap { w in
            guard let start = int(w["start"]), let end = int(w["end"]), let sport = w["sport"] as? String else { return nil }
            return .init(id: "\(start)|\(sport)", start: start, end: end, sport: sport, name: w["name"] as? String ?? WorkoutSource.localizedDisplaySport(sport),
                         detail: w["detail"] as? String, effort: w["effort"] as? String)
        }
        input.drinks = rows("drinks").compactMap { d in
            guard let id = d["id"] as? String, let at = int(d["at"]), let ml = number(d["ml"]) else { return nil }
            return .init(id: id, at: at, ml: ml)
        }
        input.caffeine = rows("caffeine").compactMap { c in
            guard let id = c["id"] as? String, let at = int(c["at"]) else { return nil }
            return .init(id: id, at: at, mg: number(c["mg"]), imported: c["imported"] as? Bool ?? false)
        }
        input.weights = rows("weights").compactMap { w in
            guard let id = w["id"] as? String, let at = int(w["at"]), let text = w["text"] as? String else { return nil }
            return .init(id: id, at: at, text: text)
        }
        input.ecgs = rows("ecgs").compactMap { e in
            guard let id = e["id"] as? String, let at = int(e["at"]) else { return nil }
            return .init(id: id, at: at, pulse: int(e["hr"]))
        }
        input.moments = rows("moments").compactMap { m in int(m["ts"]).map { .init(ts: $0, note: m["note"] as? String, pulse: int(m["pulse"])) } }
        input.bedtime = int(args["bedtime"])
        return input
    }

    @MainActor
    static func run(_ args: [String: Any], reader: StoreReader, now clock: Date = Date()) async -> Out? {
        guard let day = args["day"] as? String, let midnightDate = StoreReader.localDay(fromKey: day),
              let nextDate = Calendar.current.date(byAdding: .day, value: 1, to: midnightDate),
              let before = Calendar.current.date(byAdding: .day, value: -1, to: midnightDate) else { return nil }
        let now = Int(clock.timeIntervalSince1970)
        var input = input(args)
        let window = DayTrail.window(midnight: Int(midnightDate.timeIntervalSince1970), nextMidnight: Int(nextDate.timeIntervalSince1970),
                                     nights: input.nights.map { $0.start...max($0.start, $0.end) })
        let from = window.lowerBound, to = window.upperBound
        let samples = await reader.hrBuckets(from: from - 1_800, to: min(now, to + 1_800), bucketSeconds: DayTrail.step).map { (ts: $0.ts, bpm: $0.bpm) }
        input.nights = input.nights.filter { $0.start < to }
        input.foods = await FoodLog.named((try? await reader.store.foodLogEntries(from: StoreReader.localDayKey(before), to: StoreReader.localDayKey(nextDate))) ?? [])
            .filter { $0.loggedAt >= from && $0.loggedAt < to }
        input.fasts = await FastingTimer.ended(store: reader.store, now: now, days: max(2, (now - from) / 86_400 + 2)).compactMap(FastingTimer.line)
            .map { .init(id: $0.id, end: $0.endTs, text: $0.durationText) }
        input.plans = (try? await DayPlan.occurrences(from: StoreReader.localDayKey(before), to: StoreReader.localDayKey(nextDate), store: reader.store, timeZone: .current)) ?? []
        if now < to {
            input.planned = CoachPlanStore.shared.proposals.filter { $0.day == day && $0.status.isCommitment && $0.status != .completed }.compactMap { plan in
                plan.time.map { .init(id: plan.id.uuidString, at: Int($0.timeIntervalSince1970), sport: plan.sport, minutes: plan.durationMin) }
            }
        } else {
            input.bedtime = nil
        }
        let hidden = Set(args["hidden"] as? [String] ?? [])
        let entries = DayPage.entries(input, from: from, to: to, now: now, units: WaterUnits(stored: args["units"] as? String ?? "")).filter { !hidden.contains($0.id) }
        return page(entries, asleep: (input.nights + input.naps).map { $0.start...max($0.start, $0.end) }, samples: samples, from: from, to: to, now: now, anchors: anchors(args))
    }

    static func page(_ entries: [DayPage.Entry], asleep: [ClosedRange<Int>], samples: [(ts: Int, bpm: Double)], from: Int, to: Int, now: Int, anchors: [Double]) -> Out {
        let last = max(to, entries.last.map { $0.ahead ? ($0.end ?? $0.start) + 900 : to } ?? to)
        let points = DayTrail.points(samples: samples, asleep: asleep, from: from, to: last, now: now, anchors: anchors)
        let rows = DayTrail.rows(items: DayPage.items(entries), from: from, to: last, now: now).map { row -> Row in
            let kind: String
            switch row.kind { case .item: kind = "item"; case .free: kind = "free"; case .now: kind = "now" }
            return Row(id: row.id, kind: kind, entry: row.itemId, from: row.from, to: row.to, ahead: row.ahead, minHeight: row.minHeight, quiet: row.quiet)
        }
        var around: [String: Around] = [:]
        for entry in entries where !entry.ahead {
            let found = DayTrail.around(start: entry.start, end: entry.end, samples: samples, now: now)
            if !found.isEmpty { around[entry.id] = Around(before: found.before, during: found.during, after: found.after) }
        }
        return Out(from: from, to: last, now: now, step: DayTrail.step, levels: points.map(\.level), states: points.map(\.state.rawValue), rows: rows,
                   entries: entries, around: around)
    }

    /// Seven days from `start` ("yyyy-MM-dd"), each in 24 hours.
    static func week(_ args: [String: Any], reader: StoreReader, now: Date = Date()) async -> Week? {
        guard let start = (args["start"] as? String).flatMap(StoreReader.localDay(fromKey:)) else { return nil }
        let marks = (0...7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: start) }.map { Int($0.timeIntervalSince1970) }
        guard marks.count == 8 else { return nil }
        let samples = await reader.hrBuckets(from: marks[0], to: min(Int(now.timeIntervalSince1970), marks[7]), bucketSeconds: 1_800).map { (ts: $0.ts, bpm: $0.bpm) }
        let anchors = anchors(args)
        return Week(days: zip(marks, marks.dropFirst()).map { DayTrail.hours(samples: samples, midnight: $0, nextMidnight: $1, anchors: anchors) })
    }
}
