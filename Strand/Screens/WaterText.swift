import Foundation
import StrandCore
import StrandTraining

// Analysis migration required: no. Words only.

/// The words for an amount of water in the wearer's unit. Unit, rounding and quick amounts are `WaterUnits`; the
/// iPhone, the Mac and Android (`CoreWater`) read their text here.
enum WaterText {
    static var units: WaterUnits { WaterUnits(stored: UnitPrefs.bodySystem.rawValue) }

    // MARK: Text

    /// The number alone, with the reader's decimal mark.
    static func number(_ figure: WaterUnits.Figure) -> String {
        figure.text(mark: AppLanguage.activeLocale.decimalSeparator ?? ".")
    }

    /// The unit alone, for a tile that sets it smaller beside the number.
    static func unit(_ measure: WaterUnits.Measure) -> String {
        switch measure {
        case .millilitres: return String(localized: "ml")
        case .litres: return String(localized: "L")
        case .fluidOunces: return String(localized: "fl oz")
        }
    }

    static func text(_ figure: WaterUnits.Figure) -> String {
        switch figure.measure {
        case .millilitres: return String(localized: "\(Int(figure.number)) ml")
        case .litres: return String(localized: "\(number(figure)) L")
        case .fluidOunces: return String(localized: "\(Int(figure.number)) fl oz")
        }
    }

    /// The amount with its unit in full, for VoiceOver and TalkBack.
    static func spoken(_ figure: WaterUnits.Figure) -> String {
        switch figure.measure {
        case .millilitres: return String(localized: "\(Int(figure.number)) millilitres")
        case .litres: return String(localized: "\(number(figure)) litres")
        case .fluidOunces: return String(localized: "\(Int(figure.number)) fluid ounces")
        }
    }

    /// One drink ("250 ml", "8 fl oz").
    static func drink(_ ml: Double, units: WaterUnits = WaterText.units) -> String { text(units.drink(ml)) }

    /// A day's water ("1.3 L", "44 fl oz").
    static func total(_ ml: Double, units: WaterUnits = WaterText.units) -> String { text(units.total(ml)) }

    /// The day against its goal ("1.2 / 3.2 L", "41 / 108 fl oz").
    static func total(_ ml: Double, of goal: Double, units: WaterUnits = WaterText.units) -> String {
        number(units.total(ml, of: goal)) + " / " + text(units.total(goal))
    }

    // MARK: Quick amounts

    static func name(_ vessel: WaterUnits.Vessel) -> String {
        switch vessel {
        case .sip: return String(localized: "Sip")
        case .cup: return String(localized: "Cup")
        case .glass: return String(localized: "Glass")
        case .bottle: return String(localized: "Bottle")
        }
    }

    /// "Sip 30 ml · Cup 250 ml · Bottle 500 ml", the line under the buttons.
    static func quickLine(_ units: WaterUnits = WaterText.units) -> String {
        units.quickAmounts.map { name($0.vessel) + " " + drink(Double($0.ml), units: units) }.joined(separator: " · ")
    }

    /// The water tile of the Log widget and the plus sheet: a cup, in the wearer's words.
    static func quickLog(units: WaterUnits = WaterText.units) -> QuickLog.Water {
        QuickLog.Water(ml: units.cupMl, name: String(localized: "Water"), detail: drink(Double(units.cupMl), units: units),
                       total: { total($0, units: units) })
    }
}
