import Foundation

// MedalPicture.swift: the drawing of a medal, small in its glass and large behind it when it is open. One per series. Where a person is
// plainly to be seen there are two, and the wearer gets the one that fits them.
//
// Analysis migration required: no.

extension MedalSeries {
    /// The person in the drawings, from the wearer's profile.
    public enum Person: String, Sendable {
        case man = "m", woman = "f"

        /// Nil without a sex that says it: then the drawings take turns.
        public init?(sex: String, bodyFormulaSex: String = "") {
            switch (sex, bodyFormulaSex) {
            case ("male", _): self = .man
            case ("female", _): self = .woman
            case (_, "male"): self = .man
            case (_, "female"): self = .woman
            default: return nil
            }
        }
    }

    /// Whether the drawing shows a person one would take for a man or a woman.
    public var showsPerson: Bool {
        switch self {
        case .liftedWeight, .bestLifts, .runDistance, .runs10, .rideDistance, .swimDistance, .hikes, .climb, .farthest, .activeWeeks,
             .bestStepDay, .walkDistance, .sports, .mobility, .nights, .fullNights, .chargedDays, .foodWeeks, .weekGoals, .balancedWeeks:
            return true
        default: return false
        }
    }

    /// The frame it is set in (`medal_<frame>_<stage>`): one per area, and the two sayings of the gym have their own, a loaded weight
    /// plate and a star.
    public var frame: String {
        switch self {
        case .lightWeight: return "plate"
        case .gainz: return "star"
        default: return area.rawValue
        }
    }

    /// The glass of its frame as colours from left to right, "RRGGBB": the bar towards the next medal is made of the same glass.
    public var colours: [String] {
        switch frame {
        case "strength": return ["D81E5B", "F0503A", "F7A52B"]
        case "endurance": return ["0FA88C", "5CC44A", "D4E83A"]
        case "everyday": return ["E8742A", "F5B02E", "FFDE85"]
        case "sleep": return ["3D5BF0", "7468FF", "5FC8F0"]
        case "recovery": return ["12A898", "4FD6C6", "BFF5EA"]
        case "nutrition": return ["86AE1C", "C9D42B", "F5E65A"]
        case "goals": return ["D42FA0", "A04BE0", "6E72FF"]
        case "plate": return ["2FB35A", "F2C230", "2F7BF0", "E8303A"]
        case "star": return ["19C2B8", "8E5BF0", "FF3D94"]
        default: return ["E0509A", "9A6BE8", "4FC3F0"]
        }
    }

    /// How wide the glass with the drawing is, as a share of the medal's side. The frames grow outwards from stage to stage.
    public func glass(stage: Int) -> Double {
        if self == .gainz { return 0.43 }
        if self == .lightWeight { return [0.615, 0.575, 0.54, 0.51, 0.485][min(max(stage, 1), 5) - 1] }
        switch stage {
        case ...1: return 0.76
        case 2: return 0.635
        case 3, 4: return 0.565
        default: return 0.475
        }
    }

    /// The name of the drawing among the app's pictures ("medal_art_runs", "medal_art_farthest_m").
    public func picture(_ person: Person?) -> String {
        let name = "medal_art_" + rawValue.map { $0.isUppercase ? "_" + $0.lowercased() : String($0) }.joined()
        guard showsPerson else { return name }
        let turn = (Self.allCases.firstIndex(of: self) ?? 0).isMultiple(of: 2) ? Person.woman : .man
        return name + "_" + (person ?? turn).rawValue
    }
}
