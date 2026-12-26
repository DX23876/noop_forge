import Foundation
import StrandCore
import StrandDesign

// Analysis migration required: no.

/// The gaps of a chart as it draws them: the core's rule (`ChartGapRule`), the shared words (`ChartWords`), the marks
/// `StrandDesign` takes.
enum ChartGaps {
    static func marks(_ points: [TrendPoint], kind: ChartGapKind, window: ClosedRange<Date>? = nil, spacing: Int? = nil,
                      facts: ChartGapFacts = .none) -> [ChartGapMark] {
        marks(times: points.map { Int($0.date.timeIntervalSince1970) }, kind: kind, window: window, spacing: spacing, facts: facts)
    }

    static func marks(times: [Int], kind: ChartGapKind, window: ClosedRange<Date>? = nil, spacing: Int? = nil,
                      facts: ChartGapFacts = .none) -> [ChartGapMark] {
        let bounds = window.map { Int($0.lowerBound.timeIntervalSince1970)...Int($0.upperBound.timeIntervalSince1970) }
        return ChartGapRule.gaps(times: times.sorted(), kind: kind, window: bounds, spacing: spacing, facts: facts).map {
            ChartGapMark(from: Double($0.start), to: Double($0.end), isEstimated: $0.isEstimated, note: ChartWords.gap($0),
                         step: kind.step(spacing: spacing).map(Double.init))
        }
    }
}

/// How a chart names the moment that is read.
enum ChartMoment {
    /// "Mon 3 Mar", with the year once it is not this one.
    static func day(_ at: Double, calendar: Calendar = .current) -> String { day(Date(timeIntervalSince1970: at), calendar: calendar) }

    static func day(_ date: Date, calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated).day().month(.abbreviated)
        style.timeZone = calendar.timeZone
        let thisYear = calendar.isDate(date, equalTo: Date(), toGranularity: .year)
        return date.formatted((thisYear ? style : style.year()).locale(AppLanguage.activeLocale))
    }

    /// Days the pages keep as midnight in one fixed zone (`yyyy-MM-dd` keys), named in that zone.
    static let dayKeys: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    static func time(_ at: Double) -> String { AppClock.hourMinuteFormatter().string(from: Date(timeIntervalSince1970: at)) }
}

extension Repository {
    /// What is known about a stretch of time, for the reason of a chart's gaps.
    func chartGapFacts(from: Date, to: Date, hasSource: Bool = true) async -> ChartGapFacts {
        guard to > from, let store = await storeHandle() else { return .none }
        return await ChartGapRead.facts(reader: storeReader(store), from: Int(from.timeIntervalSince1970),
                                        to: Int(to.timeIntervalSince1970), hasSource: hasSource)
    }
}
