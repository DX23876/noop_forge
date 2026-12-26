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
        case .moved: return String(localized: "Too much movement")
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

    /// The place of a value whose day is not over: no judgement, only what a whole day usually has.
    static func usualSoFar(low: String, high: String) -> String {
        String(localized: "So far today. A whole day is usually \(low) to \(high).")
    }

    static var soFar: String { String(localized: "So far today") }

    /// The same place while there are too few readings for a range of one's own.
    static func usualMissing(_ missing: MissingValue) -> String {
        switch missing {
        case .days(1): return String(localized: "One more day with a value and this says what is usual for you.")
        case .days(let n): return String(localized: "\(n) more days with a value and this says what is usual for you.")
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
        case .state(let state, let metric):
            // Why a metric has no value has its words in the core, one sentence for every page and curve.
            return Missing(text: ValueStateText.sentence(state, metric: metric)?.words ?? reason(nil), hint: ValueStateText.next(state, metric: metric)?.words)
        case .days(1): return Missing(text: String(localized: "One more day with a value."), hint: nil)
        case .days(let n): return Missing(text: String(localized: "\(n) more days with a value."), hint: nil)
        case .entries(1): return Missing(text: String(localized: "One more entry."), hint: nil)
        case .entries(let n): return Missing(text: String(localized: "\(n) more entries."), hint: nil)
        case .source: return Missing(text: String(localized: "Nothing you connected measures this."),
                                     hint: String(localized: "You can connect a source under You, Data."))
        case .entry: return Missing(text: String(localized: "Nothing entered yet."), hint: nil)
        }
    }
}
