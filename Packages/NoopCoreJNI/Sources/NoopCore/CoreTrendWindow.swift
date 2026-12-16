import Foundation
import StrandAnalytics

/// Trends' "did it move" for Android (`trends.window.*`), through the resolvers the iPhone reads (decision
/// 2026-11-15), so the two phones cannot split, gate or measure a move differently. No store: Android sends the
/// readings it already shows as `points`, `[[day, value], ...]` with `yyyy-MM-dd` day keys.
///
/// - `trends.window.halves`: a chart card's chip (`TrendWindow.halves`, the iPhone's `TrendsView.periodChange`).
///   The days are parsed in UTC, as the iPhone's chart parses its stored day strings.
/// - `trends.window.span`: `span` days ending on `today` against the `span` days before (`WhatChanged.change`).
///
/// Both answer the move (`TrendWindowChange`) or `null` where a half is too thin to compare.
///
/// - `trends.window.weekly`: the points as one mean per calendar week, dated at the week's first reading, with the
///   week starting on `firstWeekday` (1 Sunday, 2 Monday), as the iPhone's `ForgeTrendsView.weeklyMeans` draws a
///   range of three months or more. Display only: answers `[[day, value], ...]`.
enum CoreTrendWindow {

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        switch op {
        case "trends.window.halves":
            let series = points(args).compactMap { p in utc.date(from: p.day).map { (key: $0, value: p.value) } }
            return answer(TrendWindow.halves(of: series))
        case "trends.window.weekly":
            return CoreRead.json(weeklyMeans(points(args), firstWeekday: (args["firstWeekday"] as? NSNumber)?.intValue ?? 2)
                .map { WeekPoint(day: $0.day, value: $0.value) })
        case "trends.window.span":
            return answer(WhatChanged.change(series: points(args),
                                             span: (args["span"] as? NSNumber)?.intValue ?? 0,
                                             today: args["today"] as? String ?? ""))
        default:
            return nil
        }
    }

    static func weeklyMeans(_ pts: [(day: String, value: Double)], firstWeekday: Int) -> [(day: String, value: Double)] {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        cal.firstWeekday = firstWeekday
        var groups: [Date: [(date: Date, day: String, value: Double)]] = [:]
        for p in pts {
            guard let date = utc.date(from: p.day), let start = cal.dateInterval(of: .weekOfYear, for: date)?.start else { continue }
            groups[start, default: []].append((date, p.day, p.value))
        }
        return groups.keys.sorted().compactMap { key in
            guard let g = groups[key], let first = g.min(by: { $0.date < $1.date }) else { return nil }
            return (day: first.day, value: g.map(\.value).reduce(0, +) / Double(g.count))
        }
    }

    private struct WeekPoint: Encodable {
        let day: String
        let value: Double
    }

    private struct Wire: Encodable {
        let beforeMean: Double
        let nowMean: Double
        let beforeCount: Int
        let nowCount: Int
        let absolute: Double
        /// Left out where the earlier half was zero (`TrendWindowChange.relative`).
        let relative: Double?
    }

    private static func answer(_ change: TrendWindowChange?) -> String {
        guard let change else { return "null" }
        return CoreRead.json(Wire(beforeMean: change.beforeMean, nowMean: change.nowMean,
                                  beforeCount: change.beforeCount, nowCount: change.nowCount,
                                  absolute: change.absolute, relative: change.relative))
    }

    private static func points(_ args: [String: Any]) -> [(day: String, value: Double)] {
        ((args["points"] as? [[Any]]) ?? []).compactMap { p in
            guard p.count == 2, let day = p[0] as? String, let value = (p[1] as? NSNumber)?.doubleValue else { return nil }
            return (day: day, value: value)
        }
    }

    private static let utc: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
