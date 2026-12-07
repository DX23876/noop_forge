import Foundation

/// One offload's worth of the WHOOP 4.0 v24 record-tail candidates (#2945), summarised for the strap log.
///
/// Instrumentation only: nothing here is shown or fed to a score (the SpO2 candidate byte itself is banked
/// separately, see `HistoricalStreams`, and reaches a tile only behind its Lab switch). Three fields a
/// community decode proposed from one strap and one wearer are collected so 4.0 owners' logs can confirm
/// or refute them on other straps and firmware:
/// - `beat_confidence@35`: does dropping low-confidence seconds change the night's rMSSD?
/// - `spo2_candidate_86`: does the byte appear only in short windows about every 19 min, at 70-100?
/// - `step_counter_92`: does the counter only ever rise, and by how much over the batch?
///
/// Accumulated record by record in `HistoricalStreams` (Kotlin twin: `Whoop4TailProbe.kt`), in the order
/// the strap sent the records. The line format is a contract between the two platforms' logs.
public struct Whoop4TailProbe: Equatable, Codable, Sendable {
    /// A record at or above this confidence counts as "top" (255 is the strap's best).
    public static let topConfidence = 255
    /// Below this the strap's R-R is off the waveform about half the time (whoop_protocol.json @35).
    public static let lowConfidence = 150
    /// A gap longer than this between two in-band SpO2 candidate seconds starts a new window.
    public static let windowGapSeconds = 120

    public private(set) var records = 0
    public private(set) var confidenceLow = 0
    public private(set) var confidenceMid = 0
    public private(set) var confidenceTop = 0
    /// Sums of squared successive R-R differences: over every pair, and over pairs whose two beats both
    /// came from top-confidence records. rMSSD = sqrt(sum / count).
    private var ssdAll = 0.0, pairsAll = 0
    private var ssdTop = 0.0, pairsTop = 0
    private var lastRR: Int?
    private var lastRRTop = false

    public private(set) var counterFirst: Int?
    public private(set) var counterLast: Int?
    public private(set) var counterDrops = 0
    public private(set) var firstTs: Int?
    public private(set) var lastTs: Int?

    public private(set) var spo2Values = 0
    public private(set) var spo2Sum = 0
    public private(set) var spo2Min: Int?
    public private(set) var spo2Max: Int?
    public private(set) var spo2Windows = 0
    private var firstSpo2Ts: Int?
    private var lastSpo2Ts: Int?

    public init() {}

    public var isEmpty: Bool { records == 0 }

    /// Fold in one decoded v24 record.
    public mutating func add(ts: Int, confidence: Int?, rr: [Int], spo2Candidate: Int?, counter: Int?) {
        records += 1
        if firstTs == nil { firstTs = ts }
        lastTs = ts
        let top: Bool
        if let c = confidence {
            if c >= Self.topConfidence { confidenceTop += 1 } else if c < Self.lowConfidence { confidenceLow += 1 } else { confidenceMid += 1 }
            top = c >= Self.topConfidence
        } else {
            top = false
        }
        for interval in rr where interval > 0 {
            if let prev = lastRR {
                let d = Double(interval - prev)
                ssdAll += d * d; pairsAll += 1
                if top && lastRRTop { ssdTop += d * d; pairsTop += 1 }
            }
            lastRR = interval
            lastRRTop = top
        }
        if let v = spo2Candidate, (70...100).contains(v) {
            if lastSpo2Ts.map({ ts - $0 > Self.windowGapSeconds }) ?? true { spo2Windows += 1 }
            if firstSpo2Ts == nil { firstSpo2Ts = ts }
            lastSpo2Ts = ts
            spo2Values += 1; spo2Sum += v
            spo2Min = min(spo2Min ?? v, v); spo2Max = max(spo2Max ?? v, v)
        }
        if let c = counter {
            if counterFirst == nil { counterFirst = c }
            if let last = counterLast, c < last { counterDrops += 1 }
            counterLast = c
        }
    }

    /// Fold a later chunk of the same offload into this one. The one R-R pair that straddles the chunk
    /// boundary is not counted; a SpO2 window that straddles it is counted once.
    public mutating func merge(_ other: Whoop4TailProbe) {
        guard other.records > 0 else { return }
        records += other.records
        confidenceLow += other.confidenceLow; confidenceMid += other.confidenceMid; confidenceTop += other.confidenceTop
        ssdAll += other.ssdAll; pairsAll += other.pairsAll
        ssdTop += other.ssdTop; pairsTop += other.pairsTop
        lastRR = other.lastRR; lastRRTop = other.lastRRTop
        if firstTs == nil { firstTs = other.firstTs }
        lastTs = other.lastTs ?? lastTs
        if let b = other.counterFirst {
            if let last = counterLast, b < last { counterDrops += 1 }
            if counterFirst == nil { counterFirst = b }
        }
        counterDrops += other.counterDrops
        counterLast = other.counterLast ?? counterLast
        if other.spo2Values > 0 {
            var windows = other.spo2Windows
            if let mine = lastSpo2Ts, let theirs = other.firstSpo2Ts, theirs - mine <= Self.windowGapSeconds {
                windows -= 1
            }
            spo2Windows += windows
            spo2Values += other.spo2Values; spo2Sum += other.spo2Sum
            spo2Min = [spo2Min, other.spo2Min].compactMap { $0 }.min()
            spo2Max = [spo2Max, other.spo2Max].compactMap { $0 }.max()
            if firstSpo2Ts == nil { firstSpo2Ts = other.firstSpo2Ts }
            lastSpo2Ts = other.lastSpo2Ts
        }
    }

    public var rmssdAll: Double? { pairsAll > 0 ? (ssdAll / Double(pairsAll)).squareRoot() : nil }
    public var rmssdTop: Double? { pairsTop > 0 ? (ssdTop / Double(pairsTop)).squareRoot() : nil }

    /// The strap-log line, or nil when the batch held no v24 record.
    public var logLine: String? {
        guard records > 0 else { return nil }
        func pct(_ n: Int) -> String { String(format: "%.1f", Double(n) * 100 / Double(records)) }
        func ms(_ v: Double?) -> String { v.map { String(format: "%.1f", $0) } ?? "-" }
        var parts = ["WHOOP 4.0 tail probe (#2945): records=\(records)",
                     "conf<\(Self.lowConfidence)=\(pct(confidenceLow))% mid=\(pct(confidenceMid))% top=\(pct(confidenceTop))%",
                     "rmssd all=\(ms(rmssdAll)) ms (\(pairsAll) pairs) top-only=\(ms(rmssdTop)) ms (\(pairsTop) pairs)"]
        if let a = counterFirst, let b = counterLast {
            let hours = (firstTs != nil && lastTs != nil) ? Double(lastTs! - firstTs!) / 3600 : 0
            parts.append("counter \(a)->\(b) (+\(b - a) over \(String(format: "%.1f", hours)) h, drops=\(counterDrops))")
        } else {
            parts.append("counter -")
        }
        if spo2Values > 0, let lo = spo2Min, let hi = spo2Max {
            let mean = String(format: "%.1f", Double(spo2Sum) / Double(spo2Values))
            parts.append("spo2 candidate windows=\(spo2Windows) values=\(spo2Values) mean=\(mean) range=\(lo)-\(hi)")
        } else {
            parts.append("spo2 candidate none")
        }
        return parts.joined(separator: " · ")
    }
}
