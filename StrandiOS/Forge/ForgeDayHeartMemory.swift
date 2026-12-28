#if os(iOS)
import Foundation
import StrandAnalytics
import StrandDesign

/// The pulse of the day as it was last drawn (tester wish, 2026-12-27): a card opened again, also after a cold start,
/// shows the curve so far at once while the rest is read behind it. One strap and one day only, so a new morning or
/// another strap never starts from it. In memory for the app's life, and as one small file the system may clear.
/// Presentation only: the values are those the card's own read produced. Android: `DayHeartMemory`.
@MainActor enum ForgeDayHeartMemory {
    private static var kept: Stored?
    private static var writing: Task<Void, Never>?
    static var file = URL.cachesDirectory.appending(path: "today-pulse.json")

    static func last(strap: String, now: Date = Date()) -> ForgeDayHeartReading? {
        if kept == nil { kept = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) } }
        guard let kept, kept.strap == strap, kept.day == dayStart(now), kept.to <= now else { return nil }
        return kept.reading(now: now)
    }

    /// A reading without a curve is not kept: opened on it, the card would say "no heart rate" before it knows.
    static func keep(_ reading: ForgeDayHeartReading, strap: String, now: Date = Date()) {
        guard reading.samples.count >= 2 else { return }
        let stored = Stored(reading, strap: strap, day: dayStart(now))
        kept = stored
        let file = file, before = writing
        writing = Task.detached(priority: .utility) {
            await before?.value
            try? JSONEncoder().encode(stored).write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    /// For tests: waits for the file, then forgets what is in memory, as a new start of the app does.
    static func startAnew() async {
        await writing?.value
        kept = nil
    }

    private static func dayStart(_ now: Date) -> Date { Calendar.current.startOfDay(for: now) }

    /// The reading as the file holds it.
    private struct Stored: Codable, Sendable {
        struct Span: Codable { var start: Date; var end: Date; var text: String? }
        struct Gap: Codable { var from: Double; var to: Double; var estimated: Bool; var note: String; var step: Double? }

        let strap: String
        let day: Date
        let from: Date
        let to: Date
        let times: [Int]
        let bpm: [Double]
        let night: Span?
        let workouts: [Span]
        let gaps: [Gap]
        let resting: Double?
        let asleepLow: Double?
        let peak: Double?
        let peakTs: Int?
        let stressNow: Double?
        let highStressMinutes: Int?

        init(_ r: ForgeDayHeartReading, strap: String, day: Date) {
            self.strap = strap
            self.day = day
            from = r.window.lowerBound
            to = r.window.upperBound
            times = r.samples.map(\.ts)
            bpm = r.samples.map(\.bpm)
            night = r.night.map { Span(start: $0.start, end: $0.end, text: $0.label) }
            workouts = r.workouts.map { Span(start: $0.start, end: $0.end, text: $0.symbol) }
            gaps = r.gaps.map { Gap(from: $0.from, to: $0.to, estimated: $0.isEstimated, note: $0.note, step: $0.step) }
            resting = r.summary?.restingBpm
            asleepLow = r.summary?.asleepLowBpm
            peak = r.summary?.peakBpm
            peakTs = r.summary?.peakTs
            stressNow = r.summary?.stressNow
            highStressMinutes = r.summary?.highStressMinutes
        }

        func reading(now: Date) -> ForgeDayHeartReading {
            // Stress "now" is only said while it still is.
            let fresh = now.timeIntervalSince(to) <= 15 * 60
            return ForgeDayHeartReading(
                samples: zip(times, bpm).map { (ts: $0, bpm: $1) },
                night: night.map { .init(start: $0.start, end: $0.end, label: $0.text) },
                workouts: workouts.map { .init(start: $0.start, end: $0.end, symbol: $0.text ?? "") },
                window: from...max(from, to),
                summary: highStressMinutes.map {
                    DayHeartSummary(restingBpm: resting, asleepLowBpm: asleepLow, peakBpm: peak, peakTs: peakTs,
                                    stressNow: fresh ? stressNow : nil, highStressMinutes: $0)
                },
                gaps: gaps.map { ChartGapMark(from: $0.from, to: $0.to, isEstimated: $0.estimated, note: $0.note, step: $0.step) })
        }
    }
}
#endif
