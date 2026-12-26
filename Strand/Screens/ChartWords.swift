import Foundation
import StrandAnalytics
import StrandCore

// Analysis migration required: no. Words only.

/// The words every chart and every metric page uses for its gaps, its spans and what is still missing. One source for
/// the iPhone, the Mac and Android (`CoreCharts`).
enum ChartWords {
    // MARK: Gaps

    /// What touching a gap says.
    static func gap(_ gap: ChartGap) -> String {
        gap.isEstimated ? String(localized: "estimated") : reason(gap.reason)
    }

    static func reason(_ reason: ChartGapReason?) -> String {
        switch reason {
        case .notWorn: return String(localized: "Strap not worn")
        case .batteryEmpty: return String(localized: "Battery empty")
        case .notSyncedYet: return String(localized: "Not synced yet")
        case .noSource: return String(localized: "Nothing measures this")
        case nil: return String(localized: "No data")
        }
    }

    // MARK: Spans

    static func span(_ span: MetricSpan) -> String {
        switch span {
        case .day: return String(localized: "Day")
        case .week: return String(localized: "Week")
        case .fourWeeks: return String(localized: "4 weeks")
        case .year: return String(localized: "Year")
        case .twoWeeks: return String(localized: "2 weeks")
        case .threeWeeks: return String(localized: "3 weeks")
        case .quarter: return String(localized: "3 months")
        case .half: return String(localized: "6 months")
        case .all: return String(localized: "All")
        }
    }

    // MARK: Against the usual

    /// The one sentence under a page's value: where it lies against the wearer's own usual range. `low` and `high` are
    /// already written in the page's unit.
    static func usual(_ verdict: MetricDetailTrend.RangeVerdict, low: String, high: String) -> String {
        switch verdict {
        case .inRange: return String(localized: "In your usual range of \(low) to \(high).")
        case .above: return String(localized: "Above your usual range of \(low) to \(high).")
        case .below: return String(localized: "Below your usual range of \(low) to \(high).")
        }
    }

    /// The same place while there are too few readings for a range of one's own.
    static func usualMissing(_ missing: MissingValue) -> String {
        switch missing {
        case .nights(1), .days(1): return String(localized: "One more day with a value and this says what is usual for you.")
        case .nights(let n), .days(let n): return String(localized: "\(n) more days with a value and this says what is usual for you.")
        default: return Self.missing(missing).text
        }
    }

    // MARK: What is missing

    /// What is missing, and the one thing to do about it where there is one.
    struct Missing: Equatable {
        let text: String
        var hint: String?
        /// Both as one line, for a small place and for VoiceOver.
        var line: String { [text, hint].compactMap { $0 }.joined(separator: " ") }
    }

    static func missing(_ missing: MissingValue) -> Missing {
        switch missing {
        case .nights(1): return Missing(text: String(localized: "One more night."), hint: wear)
        case .nights(let n): return Missing(text: String(localized: "\(n) more nights."), hint: wear)
        case .days(1): return Missing(text: String(localized: "One more day with a value."), hint: nil)
        case .days(let n): return Missing(text: String(localized: "\(n) more days with a value."), hint: nil)
        case .wear(let minutes):
            return Missing(text: String(localized: "About \(DurationText.words(Double(minutes))) more of wear."), hint: nil)
        case .entries(1): return Missing(text: String(localized: "One more entry."), hint: nil)
        case .entries(let n): return Missing(text: String(localized: "\(n) more entries."), hint: nil)
        case .sync: return Missing(text: String(localized: "Your strap has not handed this over yet."),
                                   hint: String(localized: "Keep it near this phone."))
        case .source: return Missing(text: String(localized: "Nothing you connected measures this."),
                                     hint: String(localized: "You can connect a source under You, Data."))
        case .signal: return Missing(text: String(localized: "Too few clean readings."),
                                     hint: String(localized: "A strap that sits a little tighter helps."))
        case .wearing: return Missing(text: String(localized: "Appears after you have worn your strap."), hint: nil)
        case .entry: return Missing(text: String(localized: "Nothing entered yet."), hint: nil)
        }
    }

    private static var wear: String { String(localized: "Sleep with your strap on.") }
}
