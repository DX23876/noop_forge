import Foundation
import StrandAnalytics
import StrandCore
import StrandTraining

// YearSportDeck.swift: the year in sport as cards to page through, for both phones (the same way `YearLetterPage` carries the
// year letter). `YearInSport` counts; here every number gets its words and its unit, and every drawing its shares between 0
// and 1. The phones only draw. Shared with the core (`NoopCoreJNI/Sources/NoopCore/Shared`), so Android shows the same cards.
//
// The same type draws the pictures that leave the app: built from `YearInSport.forSharing`, it holds nothing the shared year
// does not hold.
//
// Analysis migration required: no.

struct YearSportDeck: Equatable, Encodable {
    /// A figure with what it is ("212 h", "Training time").
    struct Figure: Equatable, Encodable { let label: String, value: String }
    struct Bar: Equatable, Encodable {
        /// Under the bar; empty where the axis stays quiet.
        let label: String
        /// Its height, 0 to 1; nil is a gap: nothing is known there.
        let share: Double?
        let strong: Bool
    }
    struct Chart: Equatable, Encodable {
        /// "bars", or "curve" for a value that never starts at nought.
        let kind: String
        let bars: [Bar]
        /// The scale from the top down.
        let axis: [String]
    }
    /// A line of small squares: "1" trained, "0" not, "." not known or still to come.
    struct Line: Equatable, Encodable { let label: String, cells: String }
    struct Row: Equatable, Encodable {
        let title: String
        let detail: String?
        let value: String?
        /// Its part of the largest one, for a bar under it.
        let share: Double?
        /// "Still your best".
        let mark: String?
    }
    struct Card: Equatable, Encodable, Identifiable {
        /// "cover" or the chapter's kind.
        let id: String
        /// The picture behind it, by the name both phones have it under.
        let photo: String
        let title: String
        /// The one big figure or name; the cover has `figures` in its place.
        var value: String?
        /// A second, smaller one beside it.
        var aside: String?
        var line: String?
        var before: Figure?
        var figures: [Figure] = []
        var chart: Chart?
        var grid: [Line] = []
        var rows: [Row] = []
        /// The drawing in words, for a screen reader.
        var spoken: String?
        var isHealth = false
    }

    let year: Int
    let title: String
    /// The years there is a page for, newest first.
    let years: [Int]
    let cards: [Card]
    let undecided: String?
    /// While the year has too little: the sentence and how far it is.
    let empty: String?
    let have: Int
    let need: Int
    let shareNote: String
    let shareHealth: String

    /// `sex` as the wearer entered it, nil when nothing was entered: only for which of two pictures stands behind a card.
    init(_ y: YearInSport, sex: String?) {
        year = y.year
        title = YearText.title(y).words
        years = y.years
        undecided = YearText.undecided(y.undecided)?.words
        empty = y.chapters.isEmpty ? YearText.empty(y.year).words : nil
        have = min(y.sessions, YearInSport.Rules.sessions)
        need = YearInSport.Rules.sessions
        shareNote = YearText.shareNote.words
        shareHealth = YearText.shareHealth.words
        let build = YearSportCards(y, sex: sex)
        cards = y.chapters.isEmpty ? [] : [build.cover()] + y.chapters.map(build.card)
    }
}

/// The way to the page, on Training: what it says, and whether it is a picture or a row.
struct YearSportDoor: Equatable, Encodable {
    let year: Int
    let title: String
    let detail: String
    let photo: String
    let isPicture: Bool

    init(_ e: YearInSport.Entry) {
        year = e.year
        title = YearText.title(year: e.year, isRunning: e.isRunning).words
        detail = String(localized: "\(e.sessions) sessions")
        photo = YearSportCards.coverPhoto
        isPicture = e.isSeason
    }
}

/// Builds the cards of one year.
private struct YearSportCards {
    static let coverPhoto = "msg_sportyear_box"
    let y: YearInSport
    let sex: String?

    init(_ y: YearInSport, sex: String?) { self.y = y; self.sex = sex }

    // MARK: Cards

    func cover() -> YearSportDeck.Card {
        var card = YearSportDeck.Card(id: "cover", photo: Self.coverPhoto, title: YearText.title(y).words)
        let wanted: [YearInSport.Kind] = [.time, .distance, .days, .climb, .weeks]
        card.figures = Array(wanted.compactMap { kind in y.chapters.first { $0.kind == kind } }.prefix(4))
            .map { YearSportDeck.Figure(label: YearText.title($0.kind).words, value: figure($0.value, $0.unit)) }
        card.line = String(localized: "\(y.sessions) sessions")
        return card
    }

    func card(_ c: YearInSport.Chapter) -> YearSportDeck.Card {
        var card = YearSportDeck.Card(id: c.kind.rawValue, photo: photo(c), title: YearText.title(c.kind).words)
        card.line = YearText.line(c).words
        card.isHealth = c.kind.isHealth
        if let before = c.before { card.before = YearSportDeck.Figure(label: YearText.before(y).words, value: figure(before, c.unit)) }
        switch c.kind {
        case .time, .distance, .climb:
            card.value = figure(c.value, c.unit)
            card.chart = bars(c)
            card.spoken = spoken(c)
        case .strongestMonth:
            card.value = c.month.map(YearLetterText.monthName)
            card.aside = figure(c.value, c.unit)
            card.chart = bars(c)
            card.spoken = spoken(c)
        case .days:
            card.value = figure(c.value, c.unit)
            card.grid = days(c)
            card.spoken = spoken(c)
        case .weeks:
            card.value = figure(c.value, c.unit)
            card.grid = weeks(c)
        case .restingHeartRate, .hrv:
            card.value = figure(c.value, c.unit)
            card.chart = curve(c)
            card.spoken = spoken(c)
        case .sport, .exercise, .partOfDay:
            card.value = name(c.name)
            card.chart = c.hours.map(hours)
            card.rows = ranked(c)
        case .bestTimes, .records, .medals:
            card.value = figure(c.value, .count)
            card.rows = c.items.map(row)
        }
        return card
    }

    // MARK: Words

    private func name(_ n: YearInSport.Name?) -> String {
        guard let n else { return "" }
        guard let raw = n.text else { return YearText.hidden(n.kind).words }
        switch n.kind {
        case .sport: return WorkoutSource.localizedDisplaySport(raw)
        case .exercise: return ExerciseWords.title(raw, id: n.id)
        case .partOfDay: return YearText.partOfDay(raw).words
        case .goal: return raw
        }
    }

    private func figure(_ v: Double, _ unit: YearInSport.Unit) -> String {
        switch unit {
        case .minutes: return v >= 600 ? String(localized: "\(Int((v / 60).rounded())) h") : DurationText.words(v)
        case .seconds: return RaceUnits.clock(v)
        case .kilometers:
            let shown = RaceUnits.imperial ? UnitFormatter.kmToMiles(v) : v
            return shown >= 100 ? "\(whole(shown)) \(UnitFormatter.distanceUnit(RaceUnits.distanceSystem))"
                : UnitFormatter.distanceFromKilometers(v, system: RaceUnits.distanceSystem)
        case .meters: return "\(whole(climb(v))) \(RaceUnits.imperial ? "ft" : "m")"
        case .kilograms: return LiftWords.weight(v)
        case .beatsPerMinute: return "\(whole(v)) \(String(localized: "bpm"))"
        case .milliseconds: return "\(whole(v)) \(String(localized: "ms"))"
        case .days: return String(localized: "\(Int(v)) days")
        case .weeks: return String(localized: "\(Int(v)) weeks")
        case .sessions: return String(localized: "\(Int(v)) sessions")
        case .count: return whole(v)
        }
    }

    private func climb(_ m: Double) -> Double { RaceUnits.imperial ? m * UnitFormatter.feetPerMeter : m }

    private func whole(_ v: Double) -> String {
        v.rounded().formatted(.number.precision(.fractionLength(0)).locale(AppLanguage.activeLocale))
    }

    private func joined(_ parts: [String?]) -> String? {
        let said = parts.compactMap { $0 }.filter { !$0.isEmpty }
        return said.isEmpty ? nil : said.joined(separator: " · ")
    }

    // MARK: Rows

    private func ranked(_ c: YearInSport.Chapter) -> [YearSportDeck.Row] {
        let most = Double(c.items.compactMap(\.times).max() ?? 0)
        return c.items.map { i in
            YearSportDeck.Row(title: name(i.name), detail: i.unit == .minutes ? i.value.map { figure($0, .minutes) } : nil,
                              value: i.times.map { String(localized: "\($0) sessions") }, share: most > 0 ? i.times.map { Double($0) / most } : nil, mark: nil)
        }
    }

    private func row(_ i: YearInSport.Item) -> YearSportDeck.Row {
        let day = i.day.map { DayWords.short($0) }
        if let meters = i.distanceM {
            return YearSportDeck.Row(title: RouteText.distance(meters).words, detail: joined([name(i.name), day, i.before.map { String(localized: "The year before: \(figure($0, .seconds))") }]),
                         value: i.value.map { figure($0, .seconds) }, share: nil, mark: i.isBestEver == true ? YearText.bestEver.words : nil)
        }
        if let value = i.value, let unit = i.unit, unit == .kilograms || unit == .kilometers {
            return YearSportDeck.Row(title: name(i.name), detail: joined([i.reps.map { String(localized: "\($0) reps") }, day, i.before.map { String(localized: "Before: \(figure($0, unit))") }]),
                         value: figure(value, unit), share: nil, mark: nil)
        }
        return YearSportDeck.Row(title: i.medalKind.map { MedalText.title($0, count: Int(i.value ?? 0)).words } ?? name(i.name),
                     detail: joined([i.medalKind == nil ? nil : i.name.map { name($0) }, day]), value: nil, share: nil, mark: nil)
    }

    // MARK: Drawings

    private func shown(_ v: Double, _ unit: YearInSport.Unit) -> Double {
        switch unit {
        case .minutes: return v / 60
        case .kilometers: return RaceUnits.imperial ? UnitFormatter.kmToMiles(v) : v
        case .meters: return climb(v)
        default: return v
        }
    }

    private func axisUnit(_ unit: YearInSport.Unit) -> String {
        switch unit {
        case .minutes: return String(localized: "h")
        case .kilometers: return UnitFormatter.distanceUnit(RaceUnits.distanceSystem)
        case .meters: return RaceUnits.imperial ? "ft" : "m"
        default: return ""
        }
    }

    /// A bar a month on a scale with round marks. The strongest month stands out where the chapter is about it.
    private func bars(_ c: YearInSport.Chapter) -> YearSportDeck.Chart? {
        guard let months = c.months else { return nil }
        let values = months.map { $0.map { shown($0, c.unit) } }
        guard let most = values.compactMap({ $0 }).max(), most > 0 else { return nil }
        let top = Self.roundTop(most), unit = axisUnit(c.unit)
        func mark(_ v: Double) -> String { (v.rounded() == v ? whole(v) : UnitFormatter.localizedMark(String(format: "%.1f", v))) + (unit.isEmpty ? "" : " \(unit)") }
        return YearSportDeck.Chart(kind: "bars", bars: values.enumerated().map { i, v in
            YearSportDeck.Bar(label: YearLetterPage.monthLetter(i + 1), share: v.map { max(0, $0) / top }, strong: c.kind != .strongestMonth || c.month == i + 1)
        }, axis: [mark(top), mark(top / 2), "0"])
    }

    /// The next round number at or above: 1, 2, 3, 4, 5, 6, 8 or 10 times a power of ten, so the middle mark reads well too.
    static func roundTop(_ v: Double) -> Double {
        let power = pow(10, floor(log10(v)))
        return ([1, 2, 3, 4, 5, 6, 8].first { $0 * power >= v - 1e-9 } ?? 10) * power
    }

    /// Between two marks around what was measured, since a resting pulse never starts at nought.
    private func curve(_ c: YearInSport.Chapter) -> YearSportDeck.Chart? {
        guard let months = c.months, let least = months.compactMap({ $0 }).min(), let most = months.compactMap({ $0 }).max() else { return nil }
        let low = floor((least - 1) / 5) * 5, high = ceil((most + 1) / 5) * 5
        return YearSportDeck.Chart(kind: "curve", bars: months.enumerated().map { i, v in
            YearSportDeck.Bar(label: YearLetterPage.monthLetter(i + 1), share: v.map { ($0 - low) / (high - low) }, strong: true)
        }, axis: [whole(high), whole(low)])
    }

    private func hours(_ counts: [Int]) -> YearSportDeck.Chart {
        let most = counts.max() ?? 0
        return YearSportDeck.Chart(kind: "bars", bars: counts.enumerated().map { h, n in
            YearSportDeck.Bar(label: h % 6 == 0 ? "\(h)" : "", share: most > 0 ? Double(n) / Double(most) : 0, strong: n == most)
        }, axis: [whole(Double(most)), "0"])
    }

    /// Twelve lines of days.
    private func days(_ c: YearInSport.Chapter) -> [YearSportDeck.Line] {
        let trained = Set(c.dates ?? [])
        let leap = y.year % 4 == 0 && (y.year % 100 != 0 || y.year % 400 == 0)
        return [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31].enumerated().map { m, count -> YearSportDeck.Line in
            let known = c.months.map { $0.indices.contains(m) && $0[m] != nil } ?? true
            return YearSportDeck.Line(label: YearLetterPage.monthLetter(m + 1), cells: (1...count).map { d -> String in
                let day = String(format: "%04d-%02d-%02d", y.year, m + 1, d)
                return trained.contains(day) ? "1" : (!known || day > y.through ? "." : "0")
            }.joined())
        }
    }

    /// Every week of the year from the one 1 January lies in, a quarter to a line.
    private func weeks(_ c: YearInSport.Chapter) -> [YearSportDeck.Line] {
        let trained = Set(c.dates ?? []), first = String(format: "%04d-01-01", y.year)
        guard let weekday = WallClock.weekday(first) else { return [] }
        var monday = WallClock.shift(first, by: -((weekday + 5) % 7)), cells: [String] = []
        while monday <= String(format: "%04d-12-31", y.year) {
            cells.append(trained.contains(monday) ? "1" : (monday > y.through ? "." : "0"))
            monday = WallClock.shift(monday, by: 7)
        }
        return stride(from: 0, to: cells.count, by: 14).map { YearSportDeck.Line(label: "", cells: cells[$0..<min($0 + 14, cells.count)].joined()) }
    }

    private func spoken(_ c: YearInSport.Chapter) -> String? {
        c.months.map { months in
            months.enumerated().compactMap { i, v in v.map { "\(YearLetterText.monthName(i + 1)) \(figure($0, c.unit))" } }.joined(separator: ", ")
        }
    }

    // MARK: Pictures

    /// Of a scene that exists twice, the one with somebody like the wearer; without an answer always the same one.
    private func version(_ name: String) -> String { "\(name)_\(sex == "male" ? "m" : "f")" }

    private func photo(_ c: YearInSport.Chapter) -> String {
        switch c.kind {
        case .time: return "msg_week_shoes_row"
        case .distance: return "msg_cardio_path"
        case .climb: return "msg_ready_stairs"
        case .days: return "msg_week_calendar_window"
        case .weeks: return "msg_habit_path_worn"
        case .strongestMonth: return version("msg_record_hill")
        case .sport: return sport(c.name?.text)
        case .exercise: return version("msg_strength_bar")
        case .partOfDay: return c.name?.text == "afternoon" ? "msg_ready_bike" : "msg_ready_dawn_city"
        case .bestTimes: return "msg_session_track"
        case .records: return "msg_record_cairn"
        case .restingHeartRate: return "msg_rest_hammock_summer"
        case .hrv: return "msg_stress_breath"
        case .medals: return version("msg_medal_hook")
        }
    }

    private func sport(_ stored: String?) -> String {
        guard let stored else { return "msg_done_shoes" }
        switch AthleteModelPass.family(sport: stored, kind: TrainingActivityClassifier.kind(forStoredName: stored)) {
        case .running: return "msg_newyear_frost"
        case .cycling: return "msg_done_bike_wall"
        case .swimming: return "msg_cardio_pool"
        case .rowing: return "msg_cardio_rower"
        case .hiking: return "msg_done_hiker"
        case .walking: return "msg_easy_towpath_summer"
        case .strength: return version("msg_strength_row")
        default: return "msg_done_shoes"
        }
    }
}

// MARK: - Words the year and the medals share

/// An exercise by the name it has in the app's language, also where only its English title was kept.
enum ExerciseWords {
    static func title(_ raw: String, id: String? = nil) -> String {
        (id ?? known[raw]).map { ExerciseTitles.title(id: $0, english: raw) } ?? raw
    }
    private static let known = Dictionary(BundledExerciseCatalog.exercises.map { ($0.title, $0.id) }, uniquingKeysWith: { first, _ in first })
}

/// A lifted weight in the wearer's training unit.
enum LiftWords {
    static func weight(_ kg: Double) -> String {
        UnitFormatter.localizedMark(LiftFormat.weight(kg, system: TrainingPreferences.weightUnit.system))
    }
}

/// Stored days ("yyyy-MM-dd") as the app's language writes them.
enum DayWords {
    /// "12 Mar", where the year is known.
    static func short(_ day: String) -> String { written(day, "dMMM") }
    /// "12 Mar 2026".
    static func full(_ day: String) -> String { written(day, "dMMMyyyy") }

    private static func written(_ day: String, _ template: String) -> String {
        CachedDateText.day(day).map { CachedDateText.string($0, template: template, locale: AppLanguage.activeLocale) } ?? day
    }
}
