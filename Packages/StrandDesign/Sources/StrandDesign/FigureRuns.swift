import SwiftUI

/// A figure split into its digits and its units, so "7 h 21 min" is drawn as large digits with small units.
///
/// Only a text that begins with a figure is split; a name ("Upper body", "Zone 2") stays one run in the figure's size.
public enum FigureRuns {
    public struct Run: Equatable, Sendable {
        public let text: String
        public let isUnit: Bool
        public init(_ text: String, isUnit: Bool) {
            self.text = text
            self.isUnit = isUnit
        }
    }

    public static func split(_ value: String) -> [Run] {
        guard let first = value.first(where: { !$0.isWhitespace }), first.isNumber || "+-−±<~≈".contains(first),
              value.contains(where: \.isNumber) else { return value.isEmpty ? [] : [Run(value, isUnit: false)] }
        var runs: [Run] = []
        var text = "", unit = false
        // The space before a unit belongs to the unit, so it is as narrow as the unit is small; the space after it
        // belongs to the next figure and sets the two pairs apart.
        var spaces = ""
        func close() {
            if !text.isEmpty { runs.append(Run(text, isUnit: unit)) }
            text = ""
        }
        for c in value {
            if c.isWhitespace { spaces.append(c); continue }
            let startsUnit = c.isLetter || c == "%" || c == "°"
            if startsUnit && !unit { close(); unit = true } else if c.isNumber && unit { close(); unit = false }
            text += spaces
            spaces = ""
            text.append(c)
        }
        close()
        return runs
    }
}

public extension Text {
    /// A figure with its units at the unit's size: the digits in `font`, everything between them in `unitFont`.
    static func figure(_ value: String, font: Font, unitFont: Font, unitColor: Color? = nil) -> Text {
        FigureRuns.split(value).reduce(Text(verbatim: "")) { text, run in
            guard run.isUnit else { return text + Text(verbatim: run.text).font(font) }
            let part = Text(verbatim: run.text).font(unitFont)
            return text + (unitColor.map { part.foregroundColor($0) } ?? part)
        }
    }
}
