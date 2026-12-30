import Foundation

/// The stages of one stored sleep the wearer set by hand, beside the ones that were measured.
///
/// Kept as the stretches they painted, not as a finished night: the measured stages can still get better (a late sync
/// brings the readings, a corrected bedtime adds an hour) and the wearer's word then lies over the new ones unchanged.
/// `sleepSession.stagesJSON` holds the result (`applied`), so every score and every page reads the corrected night
/// without knowing about it; `sleepSession.stageCorrection` holds this.
public struct SleepStageCorrection: Equatable, Sendable {

    /// One stretch of the night in one stage, in unix seconds. Stage names as stored: "wake", "light", "deep", "rem".
    public struct Stretch: Equatable, Sendable {
        public var start: Int, end: Int, stage: String
        public init(start: Int, end: Int, stage: String) {
            self.start = start
            self.end = end
            self.stage = stage
        }
    }

    /// The row as it was before its stages were set by hand, for "Back to measured".
    public struct Before: Equatable, Sendable {
        public var startTsAdjusted: Int?, endTs: Int, edited: Bool
        public init(startTsAdjusted: Int?, endTs: Int, edited: Bool) {
            self.startTsAdjusted = startTsAdjusted
            self.endTs = endTs
            self.edited = edited
        }
    }

    public static let stages = ["wake", "light", "deep", "rem"]

    /// What the wearer painted, oldest first and without overlap.
    public var stretches: [Stretch]
    /// The measured stages of the row, a segment array like `stagesJSON`.
    public var measured: String
    public var before: Before

    /// Nil when nothing painted is left inside the row.
    public init?(stretches: [Stretch], measured: String, before: Before) {
        let clean = Self.painted(stretches)
        guard !clean.isEmpty else { return nil }
        self.stretches = clean
        self.measured = measured
        self.before = before
    }

    // MARK: The result

    /// The stages the night counts with: the measured ones, with the painted stretches over them.
    public var applied: String? {
        guard let measured = Self.segments(measured) else { return nil }
        return Self.encode(Self.overlay(measured, with: stretches))
    }

    /// `base` with each of `stretches` over it in order, neighbours of one stage joined.
    public static func overlay(_ base: [Stretch], with stretches: [Stretch]) -> [Stretch] {
        var out = base
        for new in stretches where new.end > new.start {
            var next: [Stretch] = []
            next.reserveCapacity(out.count + 2)
            for old in out {
                guard old.start < new.end, old.end > new.start else { next.append(old); continue }
                if old.start < new.start { next.append(Stretch(start: old.start, end: new.start, stage: old.stage)) }
                if old.end > new.end { next.append(Stretch(start: new.end, end: old.end, stage: old.stage)) }
            }
            next.append(new)
            out = next
        }
        return joined(out)
    }

    /// What was painted, the later stroke over the earlier one. An unknown stage or an empty stretch is left out.
    public static func painted(_ strokes: [Stretch]) -> [Stretch] {
        let known = strokes.compactMap { stroke -> Stretch? in
            let stage = stroke.stage == "awake" ? "wake" : stroke.stage
            guard stages.contains(stage), stroke.end > stroke.start else { return nil }
            return Stretch(start: stroke.start, end: stroke.end, stage: stage)
        }
        return overlay([], with: known)
    }

    private static func joined(_ list: [Stretch]) -> [Stretch] {
        var out: [Stretch] = []
        for next in list.sorted(by: { $0.start < $1.start }) {
            if let last = out.last, last.stage == next.stage, last.end >= next.start {
                out[out.count - 1].end = max(last.end, next.end)
            } else {
                out.append(next)
            }
        }
        return out
    }

    /// The part of `stretches` that lies inside `[start, end]`.
    public static func clipped(_ stretches: [Stretch], start: Int, end: Int) -> [Stretch] {
        stretches.compactMap { stretch in
            let from = max(stretch.start, start), to = min(stretch.end, end)
            return to > from ? Stretch(start: from, end: to, stage: stretch.stage) : nil
        }
    }

    /// Minutes asleep in a list of segments.
    public static func asleepMinutes(_ segments: [Stretch]) -> Double {
        segments.reduce(0.0) { sum, one in one.stage == "wake" ? sum : sum + Double(one.end - one.start) / 60 }
    }

    // MARK: Stored form

    /// A stored segment array, oldest first; nil for a night that has minutes per stage and no times.
    public static func segments(_ json: String?) -> [Stretch]? {
        guard let json, let data = json.data(using: .utf8),
              let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return nil }
        let out = stretches(list)
        return out.isEmpty ? nil : out.sorted { $0.start < $1.start }
    }

    private static func stretches(_ list: [[String: Any]]) -> [Stretch] {
        list.compactMap { one in
            guard let start = (one["start"] as? NSNumber)?.intValue, let end = (one["end"] as? NSNumber)?.intValue,
                  let name = one["stage"] as? String, end > start else { return nil }
            let stage = name == "awake" ? "wake" : name
            return stages.contains(stage) ? Stretch(start: start, end: end, stage: stage) : nil
        }
    }

    /// In the form the stager writes (`AnalyticsEngine.encodeStages`), keys sorted, so equal stages are equal text.
    public static func encode(_ segments: [Stretch]) -> String? {
        guard !segments.isEmpty else { return nil }
        return text(segments.map(object))
    }

    private static func object(_ one: Stretch) -> [String: Any] {
        ["start": one.start, "end": one.end, "stage": one.stage]
    }

    private static func text(_ value: Any) -> String? {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public var json: String? {
        var was: [String: Any] = ["end": before.endTs, "edited": before.edited]
        if let start = before.startTsAdjusted { was["start"] = start }
        let object: [String: Any] = ["stretches": stretches.map(Self.object), "measured": measured, "before": was]
        return Self.text(object)
    }

    public init?(json: String?) {
        guard let json, let data = json.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let list = object["stretches"] as? [[String: Any]],
              let measured = object["measured"] as? String,
              let was = object["before"] as? [String: Any],
              let end = (was["end"] as? NSNumber)?.intValue else { return nil }
        self.init(stretches: Self.stretches(list), measured: measured,
                  before: Before(startTsAdjusted: (was["start"] as? NSNumber)?.intValue, endTs: end,
                                 edited: (was["edited"] as? NSNumber)?.boolValue ?? true))
    }
}
