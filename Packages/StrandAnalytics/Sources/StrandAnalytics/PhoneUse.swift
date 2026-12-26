import Foundation

/// One unlock or lock of the wearer's own phone, as the app saw it while it ran (iOS: protected data becoming
/// available or unavailable; Android: the user-present and screen-off broadcasts). Phone-side evidence, not
/// strap data.
public struct PhoneUseEvent: Equatable, Sendable {
    public let ts: Int
    public let unlocked: Bool
    public init(ts: Int, unlocked: Bool) { self.ts = ts; self.unlocked = unlocked }
}

/// Spans in which the wearer was using their phone, so was awake. The sleep detector reads them as wake,
/// because a wearer lying still with a phone looks asleep to the strap.
public enum PhoneUse {
    /// How long an unlock with no lock after it counts as use: the app may have been stopped before the
    /// phone was locked again, so only the moment of the unlock is certain.
    public static let unpairedUnlockSec = 2 * 60
    /// Longest span one unlock can claim. A lock the app missed must not mark a whole night awake.
    public static let maxSpanSec = 60 * 60

    /// Pair unlocks with the next lock into `[start, end)` spans. A lock with no unlock before it is ignored,
    /// a repeated unlock keeps the first, and every span is capped at `maxSpanSec`. Events need not be
    /// sorted; events after `windowEnd` are ignored.
    public static func spans(_ events: [PhoneUseEvent], windowEnd: Int) -> [(start: Int, end: Int)] {
        var out: [(start: Int, end: Int)] = []
        var open: Int? = nil
        func close(_ s: Int, at end: Int) {
            let e = min(end, s + maxSpanSec)
            if e > s { out.append((start: s, end: e)) }
        }
        for e in events.sorted(by: { $0.ts < $1.ts }) where e.ts <= windowEnd {
            if e.unlocked {
                if open == nil { open = e.ts }
            } else if let s = open {
                close(s, at: e.ts)
                open = nil
            }
        }
        if let s = open { close(s, at: min(windowEnd, s + unpairedUnlockSec)) }
        return out
    }
}

/// Release a capped phone-use override only after continuous strap evidence of sleep.
/// Every new unlock resets confirmation and preserves its own observed wake window.
public func guardedPhoneUse(_ events: [PhoneUseEvent], end: Int, band: [(ts: Int, state: Int)],
                            minimum: Int = 600) -> [(start: Int, end: Int)] {
    precondition(minimum > 0)
    var result = [(start: Int, end: Int)]()
    let events = events.filter { $0.ts <= end }.sorted { $0.ts < $1.ts }
    for span in PhoneUse.spans(events, windowEnd: end) {
        guard span.end - span.start == PhoneUse.maxSpanSec,
              let lock = events.first(where: { !$0.unlocked && $0.ts > span.start }), lock.ts > span.end else {
            result.append(span)
            continue
        }
        let touches = Set(events.lazy.filter {
            $0.unlocked && $0.ts >= span.start && $0.ts < span.end
        }.map(\.ts))
        var release = span.end
        var run = 0
        var previous = span.start
        for sample in band where sample.ts >= span.start && sample.ts < span.end {
            if sample.ts != previous + 1 || touches.contains(sample.ts) { run = 0 }
            previous = sample.ts
            run = sample.state == 2 ? run + 1 : 0
            if run >= minimum {
                release = max(span.start + PhoneUse.unpairedUnlockSec, sample.ts + 1 - minimum)
                break
            }
        }
        var stop = release
        var begin = span.start
        for t in touches.sorted() {
            if t > stop {
                result.append((begin, stop))
                begin = t
            }
            stop = max(stop, min(t + PhoneUse.unpairedUnlockSec, span.end))
        }
        result.append((begin, stop))
    }
    return result
}
