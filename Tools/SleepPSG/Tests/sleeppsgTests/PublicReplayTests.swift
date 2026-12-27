import Foundation
import StrandAnalytics
import XCTest
@testable import sleeppsg

/// Optional external check. The label window defines the evaluation domain, never the detected session.
final class PublicReplayTests: XCTestCase {
    func testPublicSleep() throws {
        guard let path = ProcessInfo.processInfo.environment["SLEEP_ACCEL_ROOT"] else {
            throw XCTSkip("Set SLEEP_ACCEL_ROOT to the extracted public corpus")
        }
        let root = try XCTUnwrap(SleepAccel.resolveRoot(path))
        let ids = SleepAccel.subjectIDs(root: root)
        XCTAssertEqual(ids.count, 31)
        var errors = [String: [Double]]()
        var predictions = [UInt8]()
        let stages = ["wake", "light", "deep", "rem"]
        var correct = 0
        for id in ids {
            guard let night = Edges.load(root: root, id: id) else { continue }
            let sessions = SleepStager.detectSleep(hr: night.hr, rr: night.rr, gravity: night.grav1hz, method: .v3)
            let flags = Edges.asleepFlags(sessions, night: night)
            let score = Edges.score(night, flags: flags)
            errors["total", default: []].append(score.tstErrMin)
            if let onset = score.onsetErrMin { errors["onset", default: []].append(onset) }
            if let end = score.finalErrMin { errors["final", default: []].append(end) }
            var delta = [String: Double]()
            for (i, label) in night.truth.enumerated() {
                guard let label else { continue }
                let mid = night.start + 30 * i + 15
                let segment = sessions.first { $0.start <= mid && mid < $0.end }?.stages
                    .first { $0.start <= mid && mid < $0.end }
                let predicted = flags[i] ? try XCTUnwrap(segment?.stage) : "wake"
                predictions.append(UInt8(try XCTUnwrap(stages.firstIndex(of: predicted))))
                if predicted == label { correct += 1 }
                delta[predicted, default: 0] += 0.5
                delta[label, default: 0] -= 0.5
            }
            for stage in stages { errors[stage, default: []].append(delta[stage, default: 0]) }
            XCTAssertEqual(-delta["wake", default: 0], score.tstErrMin)
        }
        XCTAssertFalse(predictions.isEmpty)
        print("PUBLIC replay=\(IntervalReplay.enabled) correct=\(correct) scored=\(predictions.count)")
        for name in errors.keys.sorted() {
            let e = errors[name] ?? []
            print("PUBLIC", name, e.count, e.reduce(0,+) / Double(e.count), e.map(abs).reduce(0,+) / Double(e.count))
        }
        // Compare both builds locally without printing epoch labels.
        if let path = ProcessInfo.processInfo.environment["PUBLIC_PREDICTIONS"] {
            let url = URL(fileURLWithPath: path)
            if IntervalReplay.enabled {
                let baseline = try Data(contentsOf: url)
                XCTAssertEqual(baseline.count, predictions.count)
                print("PUBLIC changed", zip(baseline, predictions).filter { $0 != $1 }.count)
            } else {
                try Data(predictions).write(to: url, options: .withoutOverwriting)
            }
        }
    }
}
