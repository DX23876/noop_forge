import Foundation
import StrandAnalytics

/// The words for where the week's HRV sits (`HRVWeek`), one wording for the HRV page and the Test Centre on both
/// phones; Android gets them from the core (`hrv.week`). They state a position and nothing else.
///
/// Analysis migration required: no.
enum HRVWeekText {
    static func line(_ outcome: HRVWeek.Outcome) -> String {
        switch outcome {
        case .reading(let r):
            switch r.place {
            case .below: return String(localized: "Your week of HRV: below your usual")
            case .inside: return String(localized: "Your week of HRV: as usual")
            case .above: return String(localized: "Your week of HRV: above your usual")
            }
        case .moreNights(let nights):
            return String(localized: "Your week of HRV: \(moreNights(nights))")
        }
    }

    /// "2 more nights", for whatever still needs them.
    static func moreNights(_ nights: Int) -> String {
        nights == 1 ? String(localized: "1 more night") : String(localized: "\(nights) more nights")
    }

    /// What the band is and why it is narrower than the one over the single nights.
    static func detail(_ reading: HRVWeek.Reading) -> String {
        String(localized: "This week your nights average \(ms(reading.weekMs)) ms. A usual week of yours averages \(ms(reading.lowMs)) to \(ms(reading.highMs)) ms, read from the last three months. An average moves less than single nights do, so this range is narrower than the one for a night. Weeks slightly outside it are common.")
    }

    private static func ms(_ value: Double) -> String { String(Int(value.rounded())) }
}
