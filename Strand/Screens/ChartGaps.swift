import Foundation
import StrandAnalytics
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

extension Repository.TimelineMetric {
    /// Which rule its gaps follow.
    var gapKind: ChartGapKind {
        switch self {
        case .hr: return .pulse
        case .hrv: return .hrv
        case .spo2: return .bloodOxygen
        case .skinTemp: return .skinTemperature
        case .respiration: return .breathing
        case .motion, .bandSleepState, .ouraMovement: return .movement
        }
    }
}

extension Repository {
    /// Why today has no value of `metric`, from what is stored (`MetricStates`); nil when there is one, or no store.
    func missingState(_ metric: MetricStates.Metric, stress: DaytimeStress.Result? = nil, connected: Bool? = nil) async -> ValueState? {
        guard let store = await storeHandle() else { return nil }
        let now = Date(), reader = storeReader(store)
        var facts = await MetricStates.facts(reader: reader, snapshot: await TodaySnapshot.read(repo: self, now: now), days: days,
                                             window: SleepWindowProvider.current, now: now)
        facts.connected = connected
        if let stress { facts = await MetricStates.adding(stress: stress, to: facts, reader: reader, now: now) }
        let state = MetricStates.resolve(metric, facts)
        return state.hasValue ? nil : state
    }
}

extension MetricStates.Metric {
    /// The metric a page of the catalogue shows, where the core can say why it has no value.
    init?(catalogKey key: String) {
        switch key {
        case "recovery": self = .charge
        case "strain": self = .effort
        case "sleep_performance", "sleep_total_min": self = .sleep
        case "stress": self = .stress
        case "hrv": self = .hrv
        case "rhr": self = .restingHeartRate
        case "resp_rate": self = .breathing
        case "skin_temp": self = .skinTemperature
        case "spo2": self = .bloodOxygen
        default: return nil
        }
    }
}

extension CatalogPhrase {
    /// The phrase in the app's language, filled the way the catalogue's own formats are.
    var words: String {
        let format = key.localizedCatalogValue
        guard !args.isEmpty else { return format }
        return String(format: format, locale: AppLanguage.activeLocale, arguments: args.map { arg -> CVarArg in
            switch arg {
            case .int(let v): return v
            case .double(let v): return v
            case .text(let v): return v
            }
        })
    }
}
