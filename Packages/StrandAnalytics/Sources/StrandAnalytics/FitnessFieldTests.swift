import Foundation

// FitnessFieldTests.swift — VO₂max from a test with the strap (Training Load plan §9.8, Q78): the second rank of
// the one VO₂max (`MeasuredVO2`), after a lab value and before a watch. Checked against the sources on 2026-11-30:
//   - the one-mile walk test (Kline et al. 1987, Med Sci Sports Exerc 19:253; the Rockport walk test), in its
//     relative form: VO₂max = 132.853 − 0.0769·weight(lb) − 0.3877·age + 6.315·sex(male 1) − 3.2649·time(min)
//     − 0.1565·heart rate at the end. Developed on adults of 30 to 69; known to read high at low fitness;
//   - the 12-minute run (Cooper 1968, JAMA 203:201): VO₂max = 0.02235·metres − 11.29; known to read low at low and
//     high at high fitness;
//   - a race over Daniels and Gilbert's formula (`RunAnchor.vdot`).
// A test counts for about three months (`validDays`); then the app offers it again.

public enum FitnessFieldTests {

    public enum Kind: String, Codable, CaseIterable, Sendable { case walkMile, cooper12, race }

    public struct Result: Codable, Equatable, Sendable {
        public let kind: Kind
        public let day: String
        public let vo2max: Double
    }

    /// How long a test result heads the VO₂max, and when the test is offered again.
    public static let validDays = 92
    /// The test is offered six to eight weeks after the last one.
    public static let offerAfterDays = 42

    public static let mileMeters = 1_609.344
    /// The ages Kline's sample covered; outside them the result is shown with the note.
    public static let walkAges = 30...69

    /// The one-mile walk test. `minutes` is the time for the mile, `endHeartRate` the pulse at its end.
    public static func walkMile(weightKg: Double, age: Int, male: Bool, minutes: Double, endHeartRate: Double) -> Double? {
        guard weightKg > 0, age > 0, minutes > 0, endHeartRate > 40 else { return nil }
        let pounds = weightKg / 0.45359237
        let v = 132.853 - 0.0769 * pounds - 0.3877 * Double(age) + 6.315 * (male ? 1 : 0)
            - 3.2649 * minutes - 0.1565 * endHeartRate
        return v > 0 ? v : nil
    }

    /// The 12-minute run from the metres covered.
    public static func cooper12(meters: Double) -> Double? {
        let v = 0.02235 * meters - 11.29
        return meters > 0 && v > 0 ? v : nil
    }

    /// The newest test still valid on `day`, nil without one.
    public static func current(_ results: [Result], on day: String) -> Result? {
        results.filter { $0.day <= day && StrengthSession.daysBetween($0.day, and: day) <= validDays }
            .max { $0.day < $1.day }
    }

    /// Whether to offer the test on `day`: never taken, or the last one six weeks back or more.
    public static func shouldOffer(_ results: [Result], on day: String) -> Bool {
        guard let last = results.filter({ $0.day <= day }).max(by: { $0.day < $1.day }) else { return true }
        return StrengthSession.daysBetween(last.day, and: day) >= offerAfterDays
    }
}
