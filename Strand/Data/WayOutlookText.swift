import Foundation
import StrandCore
import StrandTraining

// The words before a way is started, for the iPhone and Android (NoopCoreJNI `CoreWayPlan`). Every line stands for something known; nothing is
// said about the rest.
//
// Analysis migration required: no.

/// One line of the card: what it is about, the short answer, and a sentence where one helps.
struct WayOutlookLine: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var value: String
    var detail: String?
}

enum WayOutlookText {
    static var title: String { String(localized: "Before you go") }
    static var start: String { String(localized: "Start time") }
    static var tomorrow: String { String(localized: "Tomorrow") }

    static func lines(_ o: WayOutlook) -> [WayOutlookLine] {
        var out = [WayOutlookLine(id: "end", title: o.comesBack ? String(localized: "Back at about") : String(localized: "There at about"),
                                  value: RaceUnits.timeOfDay(o.endMinute), detail: nil)]
        if let light = o.light { out.append(self.light(light, comesBack: o.comesBack)) }
        if let sky = o.sky {
            out.append(weather(sky))
            if let wind = sky.wind { out.append(WayOutlookLine(id: "wind", title: String(localized: "Wind"), value: RaceUnits.speed(wind.mps), detail: self.wind(wind))) }
        }
        if let a = o.alike {
            out.append(WayOutlookLine(id: "effort", title: String(localized: "Effort"), value: range(a.low, a.high),
                                      detail: String(localized: "As in your last \(a.sessions) workouts of about this length.")))
        }
        if let b = o.battery {
            out.append(WayOutlookLine(id: "battery", title: String(localized: "Core Battery"), value: String(localized: "about \(-Int(b.points.rounded()))"),
                                      detail: String(localized: "It stands at \(Int(b.now.rounded())) now. An estimate from the pulse of those workouts.")))
        }
        if let f = o.fuel {
            out.append(WayOutlookLine(id: "drink", title: String(localized: "Drink"), value: String(localized: "about \(RaceUnits.drink(Double(f.drinkMl)))"),
                                      detail: String(localized: "\(RaceUnits.drink(f.drinkMlPerHour)) an hour. Let your thirst decide.")))
            if let c = f.carbsPerHour {
                out.append(WayOutlookLine(id: "food", title: String(localized: "Carbohydrates"), value: String(localized: "\(c.lowerBound) to \(c.upperBound) g an hour"), detail: nil))
            }
        }
        return out
    }

    /// Named under the lines when one of them comes from the weather.
    static func source(_ o: WayOutlook) -> String? { o.sky == nil ? nil : RaceText.source }

    private static func light(_ l: RouteOutlook.Light, comesBack: Bool) -> WayOutlookLine {
        func line(_ value: String, _ detail: String?) -> WayOutlookLine { WayOutlookLine(id: "light", title: String(localized: "Daylight"), value: value, detail: detail) }
        switch l {
        case .alwaysLight: return line(String(localized: "All the way"), nil)
        case .dark: return line(String(localized: "Dark all the way"), String(localized: "Take a light and wear something bright."))
        case .risesOnTheWay(let sunrise):
            return line(String(localized: "Light from \(RaceUnits.timeOfDay(Int(sunrise.rounded())))"), String(localized: "You start in the dark. Take a light and wear something bright."))
        case let .setsOnTheWay(sunset, dark):
            return line(String(localized: "Light until \(RaceUnits.timeOfDay(Int(sunset.rounded())))"),
                        String(localized: "The sun sets \(DurationText.words(dark)) before the end. Take a light and wear something bright."))
        case let .light(sunset, spare):
            // Only when it gets close is it worth a sentence.
            let close = spare <= 60 ? (comesBack ? String(localized: "You are back \(DurationText.words(spare)) before sunset.")
                                                 : String(localized: "You are there \(DurationText.words(spare)) before sunset.")) : nil
            return line(String(localized: "Light until \(RaceUnits.timeOfDay(Int(sunset.rounded())))"), close)
        }
    }

    private static func weather(_ s: RouteOutlook.Sky) -> WayOutlookLine {
        let low = RaceUnits.temperature(s.lowC), high = RaceUnits.temperature(s.highC)
        let hot = s.heat == .hot || s.heat == .extreme
        let words = [hot ? String(localized: "Hot. Go early or late, and by effort instead of pace.") : nil, s.rainMm >= 0.5 ? String(localized: "Rain is likely.") : nil]
            .compactMap { $0 }.joined(separator: " ")
        return WayOutlookLine(id: "weather", title: String(localized: "Weather"), value: low == high ? low : String(localized: "\(low) to \(high)"), detail: words.isEmpty ? nil : words)
    }

    private static func wind(_ w: RouteOutlook.Wind) -> String {
        switch (w.out, w.back) {
        case (.against, .behind?): return String(localized: "Against you on the way out, behind you on the way back.")
        case (.behind, .against?): return String(localized: "Behind you on the way out, against you on the way back. Save something for it.")
        case (.against, .against?): return String(localized: "Mostly against you, out and back.")
        case (.behind, .behind?): return String(localized: "Mostly behind you, out and back.")
        case (.against, .across?): return String(localized: "Against you on the way out, from the side on the way back.")
        case (.across, .against?): return String(localized: "From the side on the way out, against you on the way back.")
        case (.behind, .across?): return String(localized: "Behind you on the way out, from the side on the way back.")
        case (.across, .behind?): return String(localized: "From the side on the way out, behind you on the way back.")
        case (.against, nil): return String(localized: "Mostly against you.")
        case (.behind, nil): return String(localized: "Mostly behind you.")
        case (.across, _): return String(localized: "Mostly from the side.")
        }
    }

    private static func range(_ low: Double, _ high: Double) -> String {
        let scale = UnitPrefs.currentEffortScale()
        let a = UnitFormatter.effortDisplay(low, scale: scale), b = UnitFormatter.effortDisplay(high, scale: scale)
        return a == b ? a : String(localized: "\(a) to \(b)")
    }
}
