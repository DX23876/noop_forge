import Foundation

// MedalUnits.swift: the same steps for a wearer who weighs in pounds and runs in miles, at round numbers of their own. A medal keeps its
// id and its look; only the amount it stands at differs, so "1,000 km" is "500 mi" there and never "621 mi".
//
// Analysis migration required: no. Read from stored values only.

extension MedalSeries {
    /// What the wearer measures in.
    public struct Units: Equatable, Sendable {
        public var pounds: Bool
        public var miles: Bool
        public init(pounds: Bool = false, miles: Bool = false) { self.pounds = pounds; self.miles = miles }
        public static let metric = Units()
    }

    /// The way back from the factors the app writes these units with (`UnitFormatter`), so a step reads as the round number it is.
    static let kgPerPound = 1 / 2.20462, kmPerMile = 1 / 0.621371, metresPerFoot = 1 / 3.28084

    /// The steps in pounds, miles or feet, one for each of `marks`; nil where the steps are the same for everybody.
    var imperialMarks: [Int]? {
        switch self {
        case .liftedWeight: return [2_000, 25_000, 100_000, 250_000, 500_000, 1_000_000, 2_500_000, 5_000_000, 10_000_000]
        case .runDistance: return [5, 25, 50, 150, 300, 500, 1_500, 3_000, 5_000]
        case .rideDistance: return [15, 50, 150, 300, 500, 1_500, 3_000, 5_000, 15_000]
        case .swimDistance: return [1, 3, 5, 15, 30, 50, 150]
        case .walkDistance: return [5, 25, 50, 150, 300, 500, 1_500]
        // The sixth is Mount Everest in both.
        case .climb: return [300, 1_500, 3_000, 7_500, 15_000, 29_032, 75_000, 150_000, 300_000]
        default: return nil
        }
    }

    /// The amount a step stands at, in `unit`.
    public func reach(_ mark: Int, _ units: Units) -> Double {
        let factor: Double
        switch unit {
        case .kilograms where units.pounds: factor = Self.kgPerPound
        case .kilometres where units.miles: factor = Self.kmPerMile
        case .metres where units.miles: factor = Self.metresPerFoot
        default: return Double(mark)
        }
        guard let own = imperialMarks, let i = marks.firstIndex(of: mark), own.indices.contains(i) else { return Double(mark) }
        return Double(own[i]) * factor
    }
}
