import Foundation

/// A recording of which only a part counts (`SessionSpan` in StrandCore). The whole recording is kept elsewhere.
extension WorkoutRecordingTimeline {
    /// Active seconds, without pauses, at a moment. nil for a recording that does not know when it began.
    public func activeSeconds(atUnixSeconds t: Double) -> Double? {
        guard let start = startUnixSeconds else { return nil }
        let paused = (pauses ?? []).reduce(0.0) { sum, p in
            sum + max(0, min(p.endUnixSeconds ?? .greatestFiniteMagnitude, t) - max(p.startUnixSeconds, start))
        }
        return max(0, t - start - paused)
    }

    /// The readings with the moment each was taken.
    public var timedReadings: [(ts: Double, bpm: Int)] {
        guard let start = startUnixSeconds else { return [] }
        let stops = (pauses ?? []).compactMap { p in p.endUnixSeconds.map { (p.startUnixSeconds, $0) } }
        return readings.map { r in
            var t = start + r.seconds
            for (from, to) in stops where from < t { t += to - from }
            return (t, r.bpm)
        }
    }

    /// The part between two moments. `distanceM` and the heights are those of the part, nil where they are not known.
    ///
    /// A kilometre split is kept when it lies inside. When the start moves, every split would begin somewhere else, so
    /// there are none: a split that was never run must not become a best.
    public func part(from: Double, to: Double, distanceM: Double?, ascentM: Double?, descentM: Double?) -> WorkoutRecordingTimeline? {
        guard let a = activeSeconds(atUnixSeconds: from), let b = activeSeconds(atUnixSeconds: to), b > a else { return nil }
        let startsSame = a < 1
        var out = WorkoutRecordingTimeline(splitLengthM: startsSame && distanceM != nil ? splitLengthM : nil,
                                           zoneUpperBPM: zoneUpperBPM, zoneLowerBPM: zoneLowerBPM)
        let kept = readings.filter { $0.seconds >= a && $0.seconds < b }
            .map { Reading(seconds: $0.seconds - a, bpm: $0.bpm, zone: $0.zone) }
        func inside(_ all: [Section]) -> [Section] {
            all.filter { $0.startSeconds >= a && $0.endSeconds <= b }.enumerated().map { i, s in
                Section(index: i + 1, startSeconds: s.startSeconds - a, endSeconds: s.endSeconds - a, distanceM: s.distanceM,
                        interrupted: s.interrupted, partial: s.partial, ascentM: s.ascentM, descentM: s.descentM)
            }
        }
        out.setPart(readings: kept, splits: startsSame && distanceM != nil ? inside(splits) : [], laps: inside(laps),
                    distanceM: distanceM ?? 0, pauses: pauses.map { all in
                        all.compactMap { p in
                            let s = max(p.startUnixSeconds, from), e = min(p.endUnixSeconds ?? to, to)
                            return e > s ? Pause(startUnixSeconds: s, endUnixSeconds: e) : nil
                        }
                    }, hasRouteGap: hasRouteGap, ascentM: ascentM, descentM: descentM)
        if startsSame { out.guidance = guidance; out.pacer = pacer }
        out.startUnixSeconds = max(from, startUnixSeconds ?? from)
        out.endUnixSeconds = min(to, endUnixSeconds ?? to)
        return out.isValid ? out : nil
    }
}
