import XCTest
@testable import StrandAnalytics

/// The faster forms of the daily rhythm fit must return the same bits as the plain ones they replaced. The plain forms are kept here and
/// compared over many random inputs.
final class CosinorAgeSpeedTests: XCTestCase {
    private struct SeededRandom: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    // MARK: - Daily rhythm

    func testMinuteBucketsKeepEveryBit() {
        var random = SeededRandom(state: 11)
        for round in 0..<40 {
            let offset = Int.random(in: -12...14, using: &random) * 3_600 + (round % 3) * 900
            var samples: [CosinorAgeEngine.ActivitySample] = []
            var ts = 1_700_000_000 + Int.random(in: 0..<86_400, using: &random)
            for _ in 0..<Int.random(in: 0...6_000, using: &random) {
                ts += Int.random(in: 0...90, using: &random)
                samples.append(.init(ts: ts, g: Double.random(in: 0...1.5, using: &random)))
            }
            if round % 4 == 0 { samples.shuffle(using: &random) }
            let fast = CosinorAgeEngine.dailyMinuteSeriesWithCounts(samples, tzOffsetSeconds: offset)
            let plain = Self.plainBuckets(samples, tzOffsetSeconds: offset)
            XCTAssertEqual(fast.count, plain.count)
            for (a, b) in zip(fast, plain) {
                XCTAssertEqual(a.counts, b.counts)
                XCTAssertEqual(a.meansMg.map { $0?.bitPattern }, b.meansMg.map { $0?.bitPattern })
            }
        }
    }

    func testCosinorFitAndSpreadKeepEveryBit() {
        var random = SeededRandom(state: 12)
        var spreads = 0
        for round in 0..<30 {
            let days = Self.randomDays(count: 1 + round % 8, using: &random)
            let fast = CosinorAgeEngine.cosinorMinuteLevel(days), plain = Self.plainFit(days)
            XCTAssertEqual(fast?.mesor.bitPattern, plain?.mesor.bitPattern)
            XCTAssertEqual(fast?.amplitude.bitPattern, plain?.amplitude.bitPattern)
            XCTAssertEqual(fast?.acrophaseRadians.bitPattern, plain?.acrophaseRadians.bitPattern)
            let spread = CosinorAgeEngine.jackknifeSD(days: days, age: 40, sex: .female)
            XCTAssertEqual(spread?.bitPattern, Self.plainSpread(days: days, age: 40, sex: .female)?.bitPattern)
            if spread != nil { spreads += 1 }
        }
        XCTAssertGreaterThan(spreads, 10)
        XCTAssertNil(CosinorAgeEngine.cosinorMinuteLevel([]))
    }

    private static func randomDays(count: Int, using random: inout SeededRandom) -> [CosinorAgeEngine.DaySeries] {
        var days: [CosinorAgeEngine.DaySeries] = []
        for _ in 0..<count {
            let missing = Double.random(in: 0...0.6, using: &random)
            var minutes: [Double?] = []
            for m in 0..<CosinorAgeEngine.minutesPerDay {
                let angle: Double = Double(m - 850) * Double.pi / 720
                let wave: Double = 30 + 22 * cos(angle)
                let noise = Double.random(in: -6...6, using: &random)
                minutes.append(Double.random(in: 0..<1, using: &random) < missing ? nil : max(0, wave + noise))
            }
            days.append(.init(minutes: minutes, validMinutes: minutes.compactMap { $0 }.count))
        }
        return days
    }

    private static func plainBuckets(_ samples: [CosinorAgeEngine.ActivitySample],
                                     tzOffsetSeconds: Int) -> [CosinorAgeEngine.MinuteBuckets] {
        var sums: [Int: [Int: Double]] = [:], counts: [Int: [Int: Int]] = [:]
        for s in samples {
            let local = s.ts + tzOffsetSeconds
            let day = Int((Double(local) / 86_400).rounded(.down))
            let minute = min(1_439, max(0, (local - day * 86_400) / 60))
            sums[day, default: [:]][minute, default: 0] += s.g * 1000.0
            counts[day, default: [:]][minute, default: 0] += 1
        }
        return sums.keys.sorted().map { day in
            var means: [Double?] = [], count: [Int] = []
            for m in 0..<1_440 {
                let n = counts[day]?[m] ?? 0
                count.append(n)
                means.append(n > 0 ? (sums[day]?[m] ?? 0) / Double(n) : nil)
            }
            return CosinorAgeEngine.MinuteBuckets(meansMg: means, counts: count)
        }
    }

    private static func plainFit(_ days: [CosinorAgeEngine.DaySeries]) -> CosinorAgeEngine.CosinorFit? {
        guard !days.isEmpty else { return nil }
        let w = 2.0 * Double.pi / 1_440
        var sumY = 0.0, sumC = 0.0, sumS = 0.0, sumCC = 0.0, sumSS = 0.0, sumCS = 0.0, sumYC = 0.0, sumYS = 0.0
        var n = 0.0, t = 0
        for day in days {
            for slot in 0..<1_440 {
                t += 1
                guard let y = day.minutes[slot] else { continue }
                let c = cos(w * Double(t)), s = sin(w * Double(t))
                sumY += y; sumC += c; sumS += s
                sumCC += c * c; sumSS += s * s; sumCS += c * s
                sumYC += y * c; sumYS += y * s
                n += 1
            }
        }
        guard n >= 3 else { return nil }
        let minorA = sumCC * sumSS - sumCS * sumCS
        let minorB = sumC * sumSS - sumCS * sumS
        let minorC = sumC * sumCS - sumCC * sumS
        let det = n * minorA - sumC * minorB + sumS * minorC
        guard abs(det) > 1e-12 else { return nil }
        let mixB = sumYC * sumSS - sumCS * sumYS
        let mixC = sumYC * sumCS - sumCC * sumYS
        let mixD = sumC * sumYS - sumYC * sumS
        let detM = sumY * minorA - sumC * mixB + sumS * mixC
        let detB = n * mixB - sumY * minorB + sumS * mixD
        let mixE = sumCC * sumYS - sumYC * sumCS
        let detG = n * mixE - sumC * mixD + sumY * minorC
        let beta = detB / det, gamma = detG / det
        var phi = atan2(-gamma, beta)
        if phi > 0 { phi -= 2.0 * Double.pi }
        return .init(mesor: detM / det, amplitude: (beta * beta + gamma * gamma).squareRoot(), acrophaseRadians: phi)
    }

    private static func plainSpread(days: [CosinorAgeEngine.DaySeries], age: Double,
                                    sex: CosinorAgeEngine.Sex) -> Double? {
        guard days.count >= 3 else { return nil }
        var ages: [Double] = []
        for skip in days.indices {
            var subset = days
            subset.remove(at: skip)
            guard let fit = plainFit(subset), fit.mesor > 0,
                  fit.amplitude / abs(fit.mesor) >= CosinorAgeEngine.minRelativeAmplitude else { continue }
            let ba = CosinorAgeEngine.biologicalAge(mesor: fit.mesor, amplitude: fit.amplitude,
                                                    acrophaseRadians: fit.acrophaseRadians, age: age, sex: sex)
            if ba.isFinite, ba > 0, ba < 120 { ages.append(ba) }
        }
        guard ages.count >= 3 else { return nil }
        var sum = 0.0
        for a in ages { sum += a }
        let mean = sum / Double(ages.count)
        var squares = 0.0
        for a in ages { squares += (a - mean) * (a - mean) }
        return (squares / Double(ages.count - 1)).squareRoot()
    }
}
