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
        /// How hard it is to earn, in words ("Rare medal").
        let rarity: String
        /// The day it was reached ("12 Mar 2026").
        let day: String
        let isNew: Bool
    }
    struct Series: Equatable, Encodable, Identifiable {
        let id: String
        let area: String
        /// "Running distance".
        let title: String
        /// What counts, one sentence.
        let line: String
        /// "340 km" so far.
        let have: String
        /// "Next at 500 km", nil after the last step.
        let next: String?
        let share: Double
        /// The highest first; empty before the first one.
        let steps: [Step]
        /// What the first or next medal will look like while there is none: its number and look.
        let ahead: Step?
    }
    struct Area: Equatable, Encodable, Identifiable { let id: String, title: String, series: [Series] }

    let areas: [Area]
    /// Medals in all, every step counted.
    let count: Int
    /// The next medals within reach: the furthest along first, at most three, and only where something counts already.
    let near: [Series]
    /// Not seen yet: marked as seen once they were shown.
    let newIds: [String]

    init(_ standings: [MedalSeries.Standing]) {
        // A surprise is not named before it is earned.
        let standings = standings.filter { !$0.series.isHidden || !$0.medals.isEmpty }
        let all = standings.map(Self.series)
        areas = MedalSeries.Area.allCases.map { a in Area(id: a.rawValue, title: MedalSeriesText.area(a).words, series: all.filter { $0.area == a.rawValue }) }
        near = Array(zip(standings, all).filter { $0.0.have > 0 && $0.1.ahead != nil }.map(\.1)
            .enumerated().sorted { ($0.element.share, -$0.offset) > ($1.element.share, -$1.offset) }.map(\.element).prefix(3))
        count = standings.reduce(0) { $0 + $1.medals.count }
        newIds = standings.flatMap(\.medals).filter(\.isNew).map(\.id)
    }

    private static func series(_ s: MedalSeries.Standing) -> Series {
        let ahead = s.next.map { mark -> Step in
            let (figure, unit) = onTheMedal(Double(mark), s.series.unit)
            return Step(id: s.series.medalId(mark), figure: figure, unit: unit, stage: s.series.stage(mark), rarity: MedalSeriesText.rarity(s.series.rarity(mark)).words, day: "", isNew: false)
        }
        return Series(id: s.series.rawValue, area: s.series.area.rawValue, title: MedalSeriesText.title(s.series).words,
                      line: MedalSeriesText.line(s.series).words, have: words(s.have, s.series.unit),
                      next: s.next.map { String(localized: "Next at \(words(Double($0), s.series.unit))") }, share: s.share,
                      steps: s.medals.map { m in
                          let (figure, unit) = onTheMedal(Double(m.mark), s.series.unit)
                          return Step(id: m.id, figure: figure, unit: unit, stage: m.stage, rarity: MedalSeriesText.rarity(s.series.rarity(m.mark)).words,
                                      day: DayWords.full(m.earnedDay), isNew: m.isNew)
                      }, ahead: ahead)
    }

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
        guard unit == .count, v >= 1_000_000 else { return amount(v, unit) }
        let style = FloatingPointFormatStyle<Double>.number.notation(.compactName).precision(.fractionLength(0...1)).rounded(rule: .down)
        return (v.formatted(style.locale(AppLanguage.activeLocale)), nil)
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
