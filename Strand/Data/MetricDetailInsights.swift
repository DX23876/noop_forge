import Foundation
import StrandAnalytics

/// What a metric's detail page reads besides its chart, shared by iOS (`MetricDetailView`) and the Android core:
/// the window before the visible one, the statistics and change over it, and the catalog measures that moved with
/// the metric. Pure, so both platforms show the same numbers from the same series.
enum MetricDetailInsights {
    /// One measure that moved together with the page's metric over the visible window.
    struct Correlation: Equatable {
        let key: String
        let source: String
        let title: String
        let category: String
        let r: Double
        let n: Int
    }

    /// The measures each score is worked out from, by catalog key.
    static let scoreInputs: [String: Set<String>] = [
        "recovery": ["hrv", "rhr", "resp_rate", "skin_temp", "sleep_performance"],
        "stress": ["hrv", "rhr"],
    ]

    /// Whether one of the two keys is a score and the other one of its inputs, in either order.
    static func isScoreAndInput(_ a: String, _ b: String) -> Bool {
        (scoreInputs[a]?.contains(b) ?? false) || (scoreInputs[b]?.contains(a) ?? false)
    }

    /// The window immediately before the visible one, as many readings long, taken from the full [series]
    /// (ascending by day). Empty for the all-history view or when nothing precedes the window.
    static func previousWindow(series: [(day: String, value: Double)], windowed: [(day: String, value: Double)],
                               isAll: Bool) -> [(day: String, value: Double)] {
        guard !isAll, let firstDay = windowed.first?.day,
              let lo = series.firstIndex(where: { $0.day == firstDay }) else { return [] }
        let prevLo = max(0, lo - windowed.count)
        guard prevLo < lo else { return [] }
        return Array(series[prevLo..<lo])
    }

    /// The catalog measures whose daily values moved with [windowed] (|r| at least 0.30 over at least ten shared
    /// days), strongest first, at most six. A score beside its own inputs is left out: Charge moving with HRV says
    /// nothing the wearer did not know.
    static func correlations(metricKey: String, windowed: [(day: String, value: Double)],
                             others: [(metric: MetricDescriptor, series: [(day: String, value: Double)])])
        -> [Correlation] {
        let myDays = Set(windowed.map(\.day))
        guard !myDays.isEmpty else { return [] }
        var rows: [Correlation] = []
        for entry in others {
            if isScoreAndInput(metricKey, entry.metric.key) { continue }
            let otherWindowed = entry.series.filter { myDays.contains($0.day) }
            let pairs = CorrelationEngine.alignByDay(windowed, otherWindowed)
            guard pairs.count >= 10, let c = CorrelationEngine.pearson(pairs), abs(c.r) >= 0.3 else { continue }
            rows.append(Correlation(key: entry.metric.key, source: entry.metric.source, title: entry.metric.title,
                                    category: entry.metric.category, r: c.r, n: c.n))
        }
        rows.sort { abs($0.r) > abs($1.r) }
        return Array(rows.prefix(6))
    }

    /// Two or three questions for the coach, chosen from which way the metric moved and whether that direction is
    /// the wanted one. A flat window, or a metric with no declared polarity, gets the neutral pair, so nothing asks
    /// "why is it falling?" about a line that did not fall.
    /// The metric's name is deliberately NOT interpolated: the question stands inside that metric's own card, so
    /// "this" is unambiguous, while "Why is my %@ going up?" would force a gendered possessive around a noun whose
    /// gender the sentence cannot know, which German, French, Spanish and Italian cannot write at once.
    static func coachQuestions(hasDelta: Bool, direction: Int, higherIsBetter: Bool?) -> [String] {
        var out: [String] = []
        if hasDelta, direction != 0, let better = higherIsBetter {
            let wanted = (direction > 0) == better
            out.append(direction > 0
                       ? String(localized: "Why is this going up?")
                       : String(localized: "Why is this going down?"))
            out.append(wanted
                       ? String(localized: "How do I keep this going?")
                       : String(localized: "What can I do to turn this around?"))
        } else {
            out.append(String(localized: "What is driving this?"))
            out.append(String(localized: "Is this a normal range for me?"))
        }
        out.append(String(localized: "What else moves with this?"))
        return out
    }
}
