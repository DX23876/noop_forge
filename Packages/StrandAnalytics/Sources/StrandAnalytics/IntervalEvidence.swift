import Foundation
import WhoopProtocol

/// Offline replay only. Never enable this on a live store. The release recipe and
/// persisted scores stay unchanged until independent validation and migration review.
public enum IntervalReplay {
    #if FORGE_INTERVAL_REPLAY
    public static let enabled = true
    #else
    public static let enabled = false
    #endif
}

extension WorkoutDetector {
    /// A motion run may include chores on both sides of training. Find sustained
    /// elevated minutes inside it, then let the normal zone and coverage checks decide.
    static func trainingWindows(_ samples: [(ts: Int, bpm: Double)], active: [Int],
                                rest: Double, maximum: Double) -> [(Int, Int)] {
        guard let first = samples.first, let last = samples.last,
              last.ts - first.ts >= 20 * 60, maximum > rest else { return [] }
        let threshold = rest + 0.45 * (maximum - rest)
        var result: [(Int, Int)] = []
        var start = 0, end = 0, count = 0
        func flush() {
            guard count >= 12, count * 90 >= end - start,
                  active.lazy.filter({ $0 >= start && $0 <= end }).prefix(120).count >= 120 else { return }
            result.append((start, end))
        }
        var i = 0
        while i < samples.count {
            let t = samples[i].ts
            var sum = 0.0, n = 0
            while i < samples.count && samples[i].ts - t < 60 {
                sum += samples[i].bpm
                n += 1
                i += 1
            }
            guard n >= 45, sum >= threshold * Double(n) else { continue }
            if count == 0 || t - end > 180 {
                flush()
                start = t
                count = 0
            }
            end = samples[i - 1].ts
            count += 1
        }
        flush()
        return result
    }
}

extension SleepStager {
    /// Require continuous observed seconds. Unlike the graph, never carry the
    /// last state across a hole. Band states indicate sleep/wake, not stages.
    static func observedSpans(_ band: [(ts: Int, state: Int)], state: Int,
                              minimum: Int) -> [Range<Int>] {
        var result: [Range<Int>] = []
        var start: Int?, last = 0
        func close() {
            if let start, last + 1 - start >= minimum { result.append(start..<(last + 1)) }
            start = nil
        }
        for row in band {
            if row.state != state || row.ts - last != 1 { close() }
            if row.state == state {
                if start == nil { start = row.ts }
                last = row.ts
            }
        }
        close()
        return result
    }

    /// Recover a missing leading fragment only if it runs into the accepted
    /// night. Phone activity, a removed strap or missing physiology veto it.
    static func supportedOnset(start: Int, previousEnd: Int?, asleep: [Range<Int>],
                               hr: [HRSample], gravity: [GravitySample],
                               excluded: [(start: Int, end: Int)]) -> Int {
        guard let span = asleep.first(where: { $0.contains(start) }),
              span.lowerBound >= (previousEnd ?? Int.min),
              (10 * 60 ... 90 * 60).contains(start - span.lowerBound),
              !excluded.contains(where: { $0.start < start && $0.end > span.lowerBound }) else { return start }
        let prefix = span.lowerBound..<start
        let beats = hr.filter { prefix.contains($0.ts) && (30...120).contains($0.bpm) }
        let motion = gravity.compactMap { prefix.contains($0.ts) ? $0.dynAccel : nil }
        guard beats.count >= prefix.count * 9 / 10, motion.count >= prefix.count * 9 / 10,
              motion.reduce(0,+) / Double(motion.count) < 0.04 else { return start }
        return prefix.lowerBound
    }

    /// A sustained "up" reading can contradict light sleep. Preserve REM,
    /// deep sleep, explicit wake and the exact time covered by every segment.
    static func refineLightSleep(_ session: SleepSession, up: [Range<Int>]) -> SleepSession {
        guard !session.hrOnly, !up.isEmpty else { return session }
        var stages: [StageSegment] = []
        for segment in session.stages {
            guard segment.stage == "light" else { stages.append(segment); continue }
            var cursor = segment.start
            for span in up where span.upperBound > cursor && span.lowerBound < segment.end {
                let lo = max(cursor, span.lowerBound), hi = min(segment.end, span.upperBound)
                if cursor < lo { stages.append(.init(start: cursor, end: lo, stage: "light")) }
                stages.append(.init(start: lo, end: hi, stage: "wake"))
                cursor = hi
            }
            if cursor < segment.end { stages.append(.init(start: cursor, end: segment.end, stage: "light")) }
        }
        guard stages != session.stages else { return session }
        return SleepSession(start: session.start, end: session.end,
            efficiency: efficiency(start: session.start, end: session.end, stages: stages),
            stages: stages, restingHR: session.restingHR, avgHRV: session.avgHRV)
    }
}
