import Foundation

/// One `session` message of a FIT file: the whole of it, or one leg of a triathlon. Every watch writes the legs of such a
/// race as sessions of their own, the transitions between them too.
struct FitLeg {
    var start: Date?
    var elapsed: Double?
    var sport: UInt64?
    /// Names the training kinds that share sport 10.
    var subSport: UInt64?
    var distance: Double?
    var calories: Double?
    /// `total_cycles`: strides on foot, strokes in the water, turns on the bike.
    var strides: Int?
    var ascent: Double?
    var avgHr: Int?
    var maxHr: Int?

    var end: Date? { start.flatMap { s in elapsed.map { s.addingTimeInterval($0) } } }

    /// The sport as a readable label, nil for one nobody knows.
    var name: String? {
        let plain = sport.flatMap(Self.sportName)
        return plain == "Training" ? subSport.flatMap(Self.trainingName) ?? plain : plain
    }

    // MARK: - Several legs as one activity

    private static let transition: UInt64 = 3, generic: UInt64 = 0, unknown: UInt64 = 0xFF
    private static let triathlon: Set<UInt64> = [1, 2, 5]

    /// What the legs are together. Transitions name no sport, and the same one twice stays what it is.
    static func sport(of legs: [FitLeg]) -> String? {
        guard legs.count > 1 else { return legs.first?.name }
        let nameless: Set<UInt64> = [transition, generic, unknown]
        let named = legs.filter { leg in
            guard let sport = leg.sport else { return false }
            return !nameless.contains(sport)
        }
        let sports = Set(named.compactMap(\.sport))
        if sports.isSuperset(of: triathlon) { return "Triathlon" }
        if sports.count > 1 { return "Multisport" }
        guard let first = named.first else { return legs.lazy.compactMap(\.name).first }
        return named.allSatisfy { $0.name == first.name } ? first.name : first.sport.flatMap(sportName)
    }

    /// The sum of what the legs say; nil when none says anything.
    static func sum(_ values: [Double?]) -> Double? {
        let known = values.compactMap { $0 }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    /// The average pulse over the legs that have one, each by its length.
    static func averageHr(of legs: [FitLeg]) -> Int? {
        let rated = legs.compactMap { leg in leg.avgHr.map { (bpm: Double($0), seconds: leg.elapsed ?? 0) } }
        guard !rated.isEmpty else { return nil }
        // Plain loops: the older compiler of the release runners gives up on sums like these in one expression.
        var seconds = 0.0, beats = 0.0, plain = 0.0
        for leg in rated {
            seconds += leg.seconds
            beats += leg.bpm * leg.seconds
            plain += leg.bpm
        }
        let mean: Double = seconds > 0 ? beats / seconds : plain / Double(rated.count)
        return Int(mean.rounded())
    }

    // MARK: - Names

    /// Map the FIT `sport` enum to a readable label (the common subset), by the FIT profile numbers.
    /// Unknown → nil (neutral). Strength and cardio are not sports in FIT: they are sub-sports of
    /// training (10), named by ``trainingName(_:)``.
    private static func sportName(_ v: UInt64) -> String? {
        switch v {
        case 0: return "Generic"
        case 1: return "Running"
        case 2: return "Cycling"
        case 5: return "Swimming"
        case 11: return "Walking"
        case 13: return "Alpine Skiing"
        case 14: return "Snowboarding"
        case 15: return "Rowing"
        case 17: return "Hiking"
        case 4: return "Fitness Equipment"
        case 10: return "Training"
        default: return nil
        }
    }

    /// The training kinds FIT files as sport 10 with a `sub_sport`. nil leaves the plain "Training".
    private static func trainingName(_ subSport: UInt64) -> String? {
        switch subSport {
        case 19: return "Stretching"
        case 20: return "Strength Training"
        case 26: return "Cardio"
        case 43: return "Yoga"
        case 44: return "Pilates"
        default: return nil
        }
    }

    static func isFootSport(_ sport: String?) -> Bool {
        switch sport?.lowercased() {
        case "running", "walking", "hiking": return true
        default: return false
        }
    }
}
