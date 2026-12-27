import Foundation
import StrandAnalytics
import WhoopProtocol
import XCTest

/// One prediction per protocol recording, with no reference class passed to either detector.
final class PublicIntervalTests: XCTestCase {
    private struct Recording: Decodable {
        let group: String
        let beats: [Int]
        let gravity: [[Double]]
    }

    private struct Counts {
        var sessions = 0, candidates = 0, pairs = 0, bouts = 0, hiit = 0
        var patterns = [0, 0, 0]
    }

    func testPublicIntervals() throws {
        guard let path = ProcessInfo.processInfo.environment["PUBLIC_INTERVALS"] else {
            throw XCTSkip("Set PUBLIC_INTERVALS to the prepared public exercise corpus")
        }
        let records = try JSONDecoder().decode([Recording].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        var groups = [String: Counts]()
        for record in records {
            var counts = groups[record.group, default: Counts()]
            counts.sessions += 1
            let start = 86400
            let hr = record.beats.enumerated().compactMap { i, value in
                value > 0 ? HRSample(ts: start + i, bpm: value) : nil
            }
            let span = start..<(start + record.beats.count)
            for (index, maximum) in [170, 190, 210].enumerated() {
                if ActivityCandidates.intervalPattern(hr, in: span, maxHR: maximum) {
                    counts.patterns[index] += 1
                }
            }
            // Only cycling has an aligned accelerometer here. Do not manufacture step or activity classes.
            if !record.gravity.isEmpty {
                let gravity = try record.gravity.enumerated().map { i, g -> GravitySample in
                    guard g.count == 3 else { throw CocoaError(.fileReadCorruptFile) }
                    return GravitySample(ts: start + i, x: g[0], y: g[1], z: g[2])
                }
                let minutes = stride(from: 0, to: record.beats.count, by: 60).compactMap { i -> ActivityCandidates.Minute? in
                    let valid = record.beats[i...].prefix(60).filter { $0 > 0 }
                    guard valid.count >= 30 else { return nil }
                    let bpm = Double(valid.reduce(0, +)) / Double(valid.count)
                    return .init(ts: start + i, bpm: bpm, steps: nil, walkSeconds: nil,
                                 runSeconds: nil, classSeconds: nil, asleep: false)
                }
                let rows = ActivityCandidates.candidates(minutes, restingHR: 60, hrMax: 190, everydayHRR: nil)
                let bouts = AnalyticsEngine.detectDayBouts(hr: hr, gravity: gravity, restingHR: 60,
                                                           maxHR: 190, profile: .init(maxHR: 190))
                if !rows.isEmpty { counts.candidates += 1 }
                if !bouts.isEmpty { counts.bouts += 1 }
                let paired = zip(rows, rows.dropFirst()).contains { ActivityCandidates.vigorousPair($0, $1) }
                if paired { counts.pairs += 1 }
                let reviewed = IntervalReplay.enabled && paired
                    ? ActivityCandidates.reviewed(rows, bouts: bouts.map { $0.start..<$0.end },
                                                  answered: [], hr: hr, maxHR: 190) : rows
                if reviewed.contains(where: { $0.kinds.first == .hiit }) { counts.hiit += 1 }
            }
            groups[record.group] = counts
        }
        XCTAssertEqual(records.filter { $0.group.hasPrefix("ANAEROBIC-") }.count, 29)
        XCTAssertEqual(records.filter { $0.group.hasPrefix("AEROBIC-") }.count, 27)
        for group in groups.keys.sorted() {
            print("PUBLIC", IntervalReplay.enabled, group, try XCTUnwrap(groups[group]))
        }
    }
}
