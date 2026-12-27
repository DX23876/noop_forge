import Foundation
import StrandAnalytics
import StrandCore

// Analysis migration required: no. The charts' and metric pages' shared rules for Android: gaps, spans, the sentence
// against one's own usual, what a value means and what is still missing. The rules are StrandCore's, the words the
// iPhone's own (`ChartWords`, `MetricMeaningText`). Pure but for `read.chartGaps`, which asks the store why.

enum CoreCharts {
    static func run(_ op: String, _ args: [String: Any]) -> String? {
        func int(_ k: String) -> Int? { (args[k] as? NSNumber)?.intValue }
        func double(_ k: String) -> Double? { (args[k] as? NSNumber)?.doubleValue }
        func string(_ k: String) -> String? { args[k] as? String }
        switch op {
        case "chart.gaps":
            return gaps(args, facts: .none)
        case "chart.spans":
            struct Span: Encodable { let id: String, name: String, days: Int?, lit: String? }
            struct Wire: Encodable { let main: [Span], more: [Span], day: Span }
            func wire(_ s: MetricSpan) -> Span { Span(id: s.rawValue, name: ChartWords.span(s), days: s.days, lit: s.lit?.rawValue) }
            return CoreRead.json(Wire(main: MetricSpan.main(hasDay: false).map(wire), more: MetricSpan.more.map(wire), day: wire(.day)))
        case "chart.window":
            // Day keys in, day keys out: the span's days, `back` whole spans before the newest one.
            struct Wire: Encodable { let from: String?, to: String?, hasEarlier: Bool }
            guard let span = string("span").flatMap(MetricSpan.init(rawValue:)), let last = string("last").flatMap(day) else { return nil }
            let back = int("back") ?? 0
            let window = span.window(endingOn: last, back: back, calendar: calendar)
            return CoreRead.json(Wire(from: window.map { key($0.lowerBound) }, to: window.map { key($0.upperBound) },
                                      hasEarlier: span.hasEarlier(oldest: string("oldest").flatMap(day), endingOn: last, back: back,
                                                                  calendar: calendar)))
        case "chart.usual":
            // Where a value lies against the wearer's usual (`UsualRange`). The caller writes both ends in its unit and
            // asks `chart.usualText`; `text` instead where there is nothing to write.
            struct Wire: Encodable { var verdict: String?, low: Double?, high: Double?, text: String? }
            guard let latest = double("latest"), let today = string("today") else { return nil }
            let values = (args["values"] as? [NSNumber] ?? []).map(\.doubleValue)
            var band: ClosedRange<Double>?
            if let low = double("low"), let high = double("high"), low <= high { band = low...high }
            switch UsualRange.place(latest: latest, on: string("day"), readings: Array(zip(args["days"] as? [String] ?? [], values)).map { ($0, $1) },
                                    key: string("key") ?? "", today: today, band: band) {
            case .judged(let verdict, let range)?:
                let word = switch verdict { case .above: "above"; case .below: "below"; case .inRange: "in" }
                return CoreRead.json(Wire(verdict: word, low: range.lowerBound, high: range.upperBound))
            case .running(let range?)?: return CoreRead.json(Wire(verdict: "running", low: range.lowerBound, high: range.upperBound))
            case .running(nil)?: return CoreRead.json(Wire(text: ChartWords.soFar))
            case .missing(let missing)?: return CoreRead.json(Wire(text: ChartWords.usualMissing(missing)))
            case nil: return CoreRead.json(Wire())
            }
        case "chart.usualText":
            if string("verdict") == "running" {
                return CoreRead.json(["text": ChartWords.usualSoFar(low: string("low") ?? "", high: string("high") ?? "")])
            }
            let verdict: MetricDetailTrend.RangeVerdict = switch string("verdict") {
            case "above": .above
            case "below": .below
            default: .inRange
            }
            return CoreRead.json(["text": ChartWords.usual(verdict, low: string("low") ?? "", high: string("high") ?? "")])
        case "chart.missing":
            struct Wire: Encodable { let text: String, hint: String?, action: String }
            let have = int("have") ?? 0, need = int("need") ?? 0
            let asked: MissingValue.Need
            switch string("kind") {
            case "nights": asked = .ownNights(have: have, need: need)
            case "days": asked = .days(have: have, need: need)
            case "entries": asked = .entries(have: have, need: need)
            default: asked = .reading
            }
            guard let missing = MissingValue.resolve(asked, hasSource: (args["hasSource"] as? NSNumber)?.boolValue ?? true,
                                                     syncPending: (args["syncPending"] as? NSNumber)?.boolValue ?? false) else { return "null" }
            let words = ChartWords.missing(missing)
            return CoreRead.json(Wire(text: words.text, hint: words.hint, action: missing.action.rawValue))
        case "chart.joins":
            // How far apart two readings of a curve laid over another one may lie and still be joined.
            guard let kind = string("kind").flatMap(ChartGapKind.init(rawValue:)) else { return nil }
            return CoreRead.json(["joins": ChartGapRule.joins(times: (args["times"] as? [NSNumber] ?? []).map(\.intValue).sorted(), kind: kind)])
        case "chart.meaning":
            guard let text = string("key").flatMap(MetricMeaningText.text) else { return "null" }
            return CoreRead.json(["means": text.means, "made": text.made])
        default:
            return nil
        }
    }

    /// The gaps with their words. `times` ascending in Unix seconds, or in days for a chart whose places are days.
    static func gaps(_ args: [String: Any], facts: ChartGapFacts) -> String {
        struct Wire: Encodable { let from: Int, to: Int, estimated: Bool, note: String, step: Int? }
        let kind = (args["kind"] as? String).flatMap(ChartGapKind.init(rawValue:)) ?? .daily(key: args["key"] as? String ?? "")
        let times = (args["times"] as? [NSNumber] ?? []).map(\.intValue).sorted()
        let spacing = (args["spacing"] as? NSNumber)?.intValue
        var window: ClosedRange<Int>?
        if let from = (args["from"] as? NSNumber)?.intValue, let to = (args["to"] as? NSNumber)?.intValue, from <= to { window = from...to }
        return CoreRead.json(ChartGapRule.gaps(times: times, kind: kind, window: window, spacing: spacing, facts: facts).map {
            Wire(from: $0.start, to: $0.end, estimated: $0.isEstimated, note: ChartWords.gap($0), step: kind.step(spacing: spacing))
        })
    }

    /// `chart.gaps` with what the store knows about the strap in that time.
    static func gapsWithReasons(_ args: [String: Any], reader: StoreReader) async -> String {
        guard let from = (args["from"] as? NSNumber)?.intValue, let to = (args["to"] as? NSNumber)?.intValue else { return gaps(args, facts: .none) }
        return gaps(args, facts: await ChartGapRead.facts(reader: reader, from: from, to: to,
                                                          hasSource: (args["hasSource"] as? NSNumber)?.boolValue ?? true))
    }

    /// Day keys have no zone of their own: counted in one fixed one, so no clock change moves a day.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private static func day(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func key(_ date: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
}

extension CatalogPhrase {
    /// What `ChartWords` asks for on the iPhone too (`ChartGaps.swift`).
    var words: String { CorePhrase.text(self) }
}
