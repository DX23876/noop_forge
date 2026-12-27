import Foundation

/// Reads the text of a laboratory report into readings the wearer confirms one by one.
///
/// It takes only what it can place: a known name at the start of a line, one value, a unit this marker is printed in and a
/// number a living person can have. Everything else that looks like a result comes back as `Unassigned` with its line and the
/// reason; prose, addresses and headings are left out. It says nothing about what a value means, saves nothing and sends
/// nothing: the text comes from the phone's own text recognition and stays there.
///
/// What it knows about a sheet: columns that text recognition tore into separate lines, a sheet with one column per date,
/// a value printed as "<0.5", flags (H, L, +, -, *, ↑, ↓), decimal comma and thousands point, and urine beside blood.
///
/// Analysis migration required: no. No stored value or formula changes.
public enum LabReport {
    /// Bound the work before scanning; a report has a few pages.
    public static let maxCharacters = LabReportTextImport.maxCharacters

    public enum Flag: String, Sendable, Codable, Equatable {
        case high, low
        /// Printed as remarkable without a direction ("*").
        case marked
    }

    /// The laboratory gave a limit instead of a value: "<0.5" is below, ">90" above.
    public enum Bound: String, Sendable, Codable, Equatable { case below, above }

    /// Why a reading should be looked at twice. It is a proposal all the same.
    public enum Doubt: String, Sendable, Codable, Equatable {
        /// The sheet says glucose, not that it was taken fasting.
        case fasting
        /// The name says less than the marker ("Bilirubin" without "total").
        case name
        /// Names, values and units stood in separate columns and were paired by their order.
        case columns
        /// The printed flag does not fit the printed range.
        case flag
        /// Several reference ranges stood on the line, so none was taken.
        case range
        /// The text recognition was not sure of the number, its unit or its name, or its decimal sign seems lost.
        case recognition
    }

    public struct Finding: Sendable, Codable, Equatable {
        public var markerKey: String
        public var category: LabMarkerCategory
        /// In `unit`, the one the Lab Book stores. With `bound` set this is the limit, not a measurement.
        public var value: Double
        public var unit: String
        public var bound: Bound?
        /// The value and unit exactly as printed.
        public var printedValue: String
        public var printedUnit: String
        /// Whether `value` was calculated from the printed one.
        public var converted: Bool
        /// The reference range as printed; with its unit where the value was converted. `LabReferenceRanges` reads it
        /// before any general range.
        public var referenceText: String?
        public var flag: Flag?
        /// The day of the column this value stood in, or of the date on its line. Nil: the sheet's own date counts.
        public var day: String?
        public var doubts: [Doubt]
        /// The line it was read from.
        public var line: String

        /// The row for the Lab Book. A limit is kept as text and never becomes a number in a chart.
        public func marker(takenAt: Date, source: String = LabReportTextImport.sourceId) -> LabMarker {
            let printed = printedUnit.isEmpty ? printedValue : printedValue + " " + printedUnit
            return LabMarker(markerKey: markerKey, category: category, value: bound == nil ? value : nil,
                             valueText: bound != nil || converted ? printed : nil, unit: unit, takenAt: takenAt, source: source, note: nil,
                             referenceText: referenceText)
        }
    }

    public enum Reason: String, Sendable, Codable, Equatable {
        /// A result with a name that is not in the catalogue.
        case unknown
        /// No unit, or none this marker is printed in.
        case unit
        /// More than one value and nothing that tells them apart.
        case several
        /// Urine, stool or another specimen than blood.
        case specimen
        /// A relative of a marker that is another thing: free, ionised, a ratio, two hours after a meal.
        case kind
        /// The number cannot be read, or no living person has it.
        case value
        /// Names and values stood in separate columns that do not fit together.
        case columns
        /// The same marker twice with different values.
        case twice
    }

    public struct Unassigned: Sendable, Codable, Equatable {
        public var reason: Reason
        public var line: String
        /// The marker the line seems to be about, where there is one.
        public var markerKey: String?
    }

    public struct SheetDate: Sendable, Codable, Equatable {
        public enum Role: String, Sendable, Codable { case collected, reported, column, unknown }
        /// `yyyy-MM-dd`; nil when day and month cannot be told apart.
        public var day: String?
        /// The two days "03/04/2026" can mean.
        public var alternatives: [String]
        public var role: Role
        public var text: String
    }

    public struct Answer: Sendable, Codable, Equatable {
        public var findings: [Finding]
        public var unassigned: [Unassigned]
        public var dates: [SheetDate]
        /// The language most names were found in, as the app writes it; nil without names.
        public var language: String?
        public var textTooLarge: Bool
        /// Two dates of birth stand in the text, so it may hold pages of two people. The page says so before anything is saved.
        public var severalPeople = false

        /// The day to offer first: when the blood was taken, else the only date of the sheet that is not said to be another
        /// one. Nil asks the wearer.
        public var suggestedDay: String? {
            let taken = Set(dates.filter { $0.role == .collected }.map(\.day))
            if taken.count == 1, let day = taken.first { return day }
            guard taken.isEmpty else { return nil }
            let open = Set(dates.filter { $0.role == .unknown }.map(\.day))
            return open.count == 1 ? open.first ?? nil : nil
        }
    }

    /// - Parameter language: the app's language, used only where the sheet itself does not tell (03/04/2026, 4.610).
    /// - Parameter now: no sheet is from the future.
    public static func read(_ text: String, language: String = "en", now: Date = Date()) -> Answer {
        guard text.count <= maxCharacters else { return Answer(findings: [], unassigned: [], dates: [], language: nil, textTooLarge: true) }
        return LabReportReading(text, language: language, now: now).answer()
    }

    /// Whether a living person can have this value, in the unit the health records keep. True for a marker without a known span.
    public static func isPossible(_ value: Double, markerKey: String) -> Bool { LabUnits.specs[markerKey]?.plausible.contains(value) ?? (value >= 0) }

    // MARK: - Words

    struct Word: Equatable { var word: String; var start: Int; var end: Int }

    static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "œ", with: "oe")
    }

    static func isHan(_ character: Character) -> Bool {
        character.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }
    }

    /// Runs of letters and digits, folded, Chinese characters one by one, with their place in the text. "T.S.H." is one word.
    static func words(_ text: String) -> [Word] {
        let all = Array(text)
        var out: [Word] = [], i = 0
        while i < all.count {
            guard all[i].isLetter || all[i].isNumber else { i += 1; continue }
            let start = i
            var k = i, letters = ""
            while k + 1 < all.count, all[k].isLetter, !isHan(all[k]), all[k + 1] == "." { letters.append(all[k]); k += 2 }
            // The last point is often left out.
            if letters.count >= 1, k < all.count, all[k].isLetter, !isHan(all[k]), k + 1 == all.count || !(all[k + 1].isLetter || all[k + 1].isNumber) { letters.append(all[k]); k += 1 }
            if letters.count >= 2, k == all.count || !(all[k].isLetter || all[k].isNumber) {
                out.append(Word(word: fold(letters), start: start, end: k)); i = k; continue
            }
            if isHan(all[i]) { i += 1 } else { while i < all.count, all[i].isLetter || all[i].isNumber, !isHan(all[i]) { i += 1 } }
            out.append(Word(word: fold(String(all[start..<i])), start: start, end: i))
        }
        return out
    }
}
