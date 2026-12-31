import Foundation
import StrandCore

// MedalCollection.swift: the growing medals (`MedalSeries`) as the pages show them, for both phones: words, units, order, how far the
// next step is. The phones only draw. Shared with the core (`NoopCoreJNI/Sources/NoopCore/Shared`), so Android says the same.
//
// Analysis migration required: no.

struct MedalCollection: Equatable, Encodable {
    /// One step already reached.
    struct Step: Equatable, Encodable, Identifiable {
        let id: String
        /// The number on the medal, without its unit ("1,000", from a million on "2.5M"), and the unit under it ("km"), nil for a plain count.
        let figure: String
        let unit: String?
        /// The look, 1 to 5.
        let stage: Int
        /// The width of its glass, as a share of the side (`MedalSeries.glass`).
        let glass: Double
        /// How hard it is to earn, in words ("Rare medal").
        let rarity: String
        /// The day it was reached ("12 Mar 2026").
        let day: String
        let isNew: Bool
    }
    /// One best or one reached goal that stands behind a medal ("Bench press", "100 kg", "New best weight · 3 Mar 2026").
    struct Moment: Equatable, Encodable, Identifiable { let id: String, title: String, value: String?, detail: String }
    struct Series: Equatable, Encodable, Identifiable {
        let id: String
        let area: String
        /// The frame it is set in (`MedalSeries.frame`).
        let frame: String
        /// The glass of that frame, "RRGGBB" from left to right (`MedalSeries.colours`).
        let colours: [String]
        /// The drawing in its glass and behind it (`MedalSeries.picture`).
        let picture: String
        /// What the medal is called ("Ever Further").
        let name: String
        /// What it counts: "Running distance".
        let title: String
        /// What counts, one sentence.
        let line: String
        /// "340 km" so far.
        let have: String
        /// "340 of 500 km" on the way to the next one, else `have`.
        let progress: String
        /// "Next at 500 km", nil after the last step.
        let next: String?
        let share: Double
        /// The highest first; empty before the first one.
        let steps: [Step]
        /// What the first or next medal will look like while there is none: its number and look.
        let ahead: Step?
        /// What it was earned with, the newest first; empty where only a total counts.
        var moments: [Moment] = []
    }
    struct Area: Equatable, Encodable, Identifiable { let id: String, title: String, series: [Series] }

    let areas: [Area]
    /// Medals in all, every step counted.
    let count: Int
    /// The next medals within reach: the furthest along first, at most three, and only where something counts already.
    let near: [Series]
    /// Not seen yet: marked as seen once they were shown.
    let newIds: [String]
    /// What to mark as seen once the page was open: the new ones and what stands behind them.
    let seenIds: [String]

    /// `records` are the single bests and reached goals (`Medals`): each stands behind the medal that counts its kind.
    init(_ standings: [MedalSeries.Standing], records: [Medals.Medal] = [], person: MedalSeries.Person? = nil) {
        // A surprise is not named before it is earned.
        let standings = standings.filter { !$0.series.isHidden || !$0.medals.isEmpty }
        let behind = Dictionary(grouping: records) { Self.home($0.kind) }
        let all = standings.map { s -> Series in
            var one = Self.series(s, person: person)
            one.moments = Self.newestFirst(behind[s.series] ?? []).map { (record: Medals.Medal) -> Moment in
                let entry = MedalShelf.entry(record)
                return Moment(id: entry.id, title: entry.title, value: entry.value, detail: entry.detail)
            }
            return one
        }
        areas = MedalSeries.Area.allCases.map { a in Area(id: a.rawValue, title: MedalSeriesText.area(a).words, series: all.filter { $0.area == a.rawValue }) }
        near = Self.nearest(standings, all)
        count = standings.reduce(0) { $0 + $1.medals.count }
        newIds = standings.flatMap(\.medals).filter(\.isNew).map(\.id)
        seenIds = newIds + records.filter(\.isNew).map(\.id)
    }

    // Written out in steps, here and below: the older compiler that builds the release gives up on such chains.
    private static func newestFirst(_ records: [Medals.Medal]) -> [Medals.Medal] {
        records.sorted { (a: Medals.Medal, b: Medals.Medal) -> Bool in
            let dayA: String = a.latestDay ?? a.earnedDay, dayB: String = b.latestDay ?? b.earnedDay
            return dayA != dayB ? dayA > dayB : a.id < b.id
        }
    }

    private static func nearest(_ standings: [MedalSeries.Standing], _ all: [Series]) -> [Series] {
        var begun: [(place: Int, series: Series)] = []
        for (i, s) in standings.enumerated() where s.have > 0 && all[i].ahead != nil { begun.append((begun.count, all[i])) }
        begun.sort { a, b in a.series.share != b.series.share ? a.series.share > b.series.share : a.place < b.place }
        return begun.prefix(3).map(\.series)
    }

    /// The medal a single best or a goal counts towards. The counts of records and weeks have no lines of their own: the medals show
    /// those numbers themselves.
    private static func home(_ kind: Medals.Kind) -> MedalSeries? {
        switch kind {
        case .weight: return .bestLifts
        case .distance: return .farthest
        case .goal: return .goals
        case .recordCount, .trainingWeeks, .strengthWeeks: return nil
        }
    }

    private static func series(_ s: MedalSeries.Standing, medals: [MedalSeries.Medal]? = nil, person: MedalSeries.Person?) -> Series {
        let ahead = s.next.map { mark -> Step in
            step(s.series, mark: mark, id: s.series.medalId(mark), stage: s.series.stage(mark), day: "", isNew: false)
        }
        let next: String? = s.next.map { mark -> String in
            let reach = words(s.series.reach(mark, units), s.series.unit)
            return String(localized: "Next at \(reach)")
        }
        let steps: [Step] = (medals ?? s.medals).map { m -> Step in
            step(s.series, mark: m.mark, id: m.id, stage: m.stage, day: DayWords.full(m.earnedDay), isNew: m.isNew)
        }
        return Series(id: s.series.rawValue, area: s.series.area.rawValue, frame: s.series.frame, colours: s.series.colours, picture: s.series.picture(person), name: MedalSeriesText.name(s.series).words,
                      title: MedalSeriesText.title(s.series).words,
                      line: MedalSeriesText.line(s.series).words, have: words(s.have, s.series.unit),
                      progress: progress(s), next: next, share: s.share, steps: steps, ahead: ahead)
    }

    private static func step(_ series: MedalSeries, mark: Int, id: String, stage: Int, day: String, isNew: Bool) -> Step {
        let (figure, unit) = onTheMedal(series.reach(mark, units), series.unit)
        let rarity = MedalSeriesText.rarity(series.rarity(mark)).words
        return Step(id: id, figure: figure, unit: unit, stage: stage, glass: series.glass(stage: stage), rarity: rarity, day: day, isNew: isNew)
    }

    /// The unit once, unless the two amounts are written in different ones (900 kg of 5 t).
    private static func progress(_ s: MedalSeries.Standing) -> String {
        guard let next = s.next else { return words(s.have, s.series.unit) }
        let have = amount(s.have, s.series.unit), need = amount(s.series.reach(next, units), s.series.unit)
        let sofar = have.unit == need.unit ? have.figure : words(s.have, s.series.unit)
        return String(localized: "\(sofar) of \(words(s.series.reach(next, units), s.series.unit))")
    }

    /// The medal the workout that began at `start` on `day` brought: the hardest one not looked at yet, with the step it earned in front.
    /// What was written down before it began belongs to an earlier one.
    static func earned(_ standings: [MedalSeries.Standing], on day: String, start: Int, person: MedalSeries.Person? = nil) -> Series? {
        let fresh = standings.filter(\.series.comesFromTraining)
            .compactMap { s in s.medals.first { $0.isNew && $0.earnedDay == day && $0.awardedTs >= start }.map { (s, $0) } }
        guard let (s, medal) = fresh.max(by: { a, b in
            let rarityA = a.0.series.rarity(a.1.mark).rawValue, rarityB = b.0.series.rarity(b.1.mark).rawValue
            return rarityA != rarityB ? rarityA < rarityB : a.1.stage < b.1.stage
        }) else { return nil }
        return series(s, medals: [medal], person: person)
    }

    /// What the wearer measures in: the steps stand at round numbers of it (`MedalSeries.reach`).
    static var units: MedalSeries.Units { .init(pounds: TrainingPreferences.weightUnit.system == .imperial, miles: RaceUnits.imperial) }

    static func words(_ v: Double, _ unit: MedalSeries.Unit) -> String {
        let (figure, unit) = amount(v, unit)
        return unit.map { "\(figure) \($0)" } ?? figure
    }

    /// The number in the wearer's units. Rounded down, so that nothing reads as reached before it is.
    static func amount(_ v: Double, _ unit: MedalSeries.Unit) -> (figure: String, unit: String?) {
        switch unit {
        case .count: return (figure(v, 0), nil)
        case .hours: return (figure(v, 0), String(localized: "h"))
        case .kilograms:
            let pounds = TrainingPreferences.weightUnit.system == .imperial
            if pounds { return (figure(v * UnitFormatter.poundsPerKilogram, 0), "lb") }
            // Tonnes from the first one on: seven digits would not fit on a medal.
            return v < 1_000 ? (figure(v, 0), "kg") : (figure(v / 1_000, v < 100_000 ? 1 : 0), "t")
        case .kilometres:
            let shown = RaceUnits.imperial ? UnitFormatter.kmToMiles(v) : v
            return (figure(shown, shown < 100 ? 1 : 0), RaceUnits.imperial ? "mi" : "km")
        case .metres: return (figure(RaceUnits.imperial ? v * UnitFormatter.feetPerMeter : v, 0), RaceUnits.imperial ? "ft" : "m")
        }
    }

    /// The number as it stands on the medal itself: seven digits do not fit there, so a million is written short.
    static func onTheMedal(_ v: Double, _ unit: MedalSeries.Unit) -> (figure: String, unit: String?) {
        let pounds = unit == .kilograms && units.pounds, shown = pounds ? v * UnitFormatter.poundsPerKilogram : v
        guard unit == .count || pounds, shown >= 1_000_000 - 1e-3 else { return amount(v, unit) }
        let style = FloatingPointFormatStyle<Double>.number.notation(.compactName).precision(.fractionLength(0...1)).rounded(rule: .down)
        return ((shown + 1e-3).formatted(style.locale(AppLanguage.activeLocale)), pounds ? "lb" : nil)
    }

    private static func figure(_ v: Double, _ decimals: Int) -> String {
        let f = NumberFormatter()
        f.locale = AppLanguage.activeLocale
        f.numberStyle = .decimal
        f.maximumFractionDigits = decimals
        f.roundingMode = .down
        // A whole number that a sum of decimals ends just under.
        return f.string(from: NSNumber(value: v + 1e-6)) ?? "\(Int(v))"
    }
}
