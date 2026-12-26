import Foundation

/// One reading of a report that the existing review page can show and save as it is: a plain number in the unit the Lab Book
/// stores. `LabReport.read` returns the whole sheet, with what is left out here.
public struct LabReportTextCandidate: Sendable, Equatable, Identifiable {
    public let markerKey: String
    public let category: LabMarkerCategory
    public let value: Double
    public let unit: String
    /// The range the laboratory printed, to be stored as the reading's `referenceText`.
    public let referenceText: String?
    /// The value as printed where it was converted ("0,92 mg/dl"), to be stored as `valueText`.
    public let printed: String?
    /// Why this reading should be looked at twice; a page shows the printed `line` with it and does not choose it by itself.
    public let doubts: [LabReport.Doubt]
    /// The line it was read from.
    public let line: String

    public var id: String { markerKey + "\u{1}" + unit + "\u{1}" + String(value) }

    public init(markerKey: String, category: LabMarkerCategory, value: Double, unit: String, referenceText: String? = nil, printed: String? = nil,
                doubts: [LabReport.Doubt] = [], line: String = "") {
        self.markerKey = markerKey
        self.category = category
        self.value = value
        self.unit = unit
        self.referenceText = referenceText
        self.printed = printed
        self.doubts = doubts
        self.line = line
    }
}

/// Candidates from a text-based report. No date is guessed: the review UI asks the person to select
/// the report date before saving. `skippedLines` is informational only and never names the file.
public struct LabReportTextImportResult: Sendable, Equatable {
    public let candidates: [LabReportTextCandidate]
    public let skippedLines: Int
    public let textTooLarge: Bool
    /// See `LabReport.Answer.severalPeople`.
    public let severalPeople: Bool

    public init(candidates: [LabReportTextCandidate], skippedLines: Int, textTooLarge: Bool, severalPeople: Bool = false) {
        self.candidates = candidates
        self.skippedLines = skippedLines
        self.textTooLarge = textTooLarge
        self.severalPeople = severalPeople
    }
}

/// Text extraction for a PDF's embedded text (or a future on-device OCR result). It intentionally
/// accepts no file URL and performs no I/O, so it stays pure, testable and usable on both platforms.
public enum LabReportTextImport {
    /// A report should contain only a few pages of text. Bound the work before regular-expression scans.
    public static let maxCharacters = 500_000
    /// Provenance written by the app only after the user accepts the review sheet.
    public static let sourceId = "lab-document"

    /// What a page can save that asks for one date and stores plain numbers: no "<0.5", nothing paired from torn columns, and
    /// from a sheet with several dates only the newest one's values.
    public static func parse(text: String) -> LabReportTextImportResult {
        let answer = LabReport.read(text)
        guard !answer.textTooLarge else { return LabReportTextImportResult(candidates: [], skippedLines: 0, textTooLarge: true) }
        // A value without a day of its own is of the day of the sheet, which no column of earlier results can be newer than.
        let sheet = answer.suggestedDay
        func day(_ finding: LabReport.Finding) -> String { finding.day ?? sheet ?? "9999" }
        let newest = answer.findings.map(day).max()
        let usable = answer.findings.filter { $0.bound == nil && !$0.doubts.contains(.columns) && day($0) == newest }
        let candidates = usable.map { finding in
            LabReportTextCandidate(markerKey: finding.markerKey, category: finding.category, value: finding.value, unit: finding.unit, referenceText: finding.referenceText,
                                   printed: finding.converted ? finding.printedValue + " " + finding.printedUnit : nil, doubts: finding.doubts, line: finding.line)
        }
        let lines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
        return LabReportTextImportResult(candidates: candidates.sorted { $0.markerKey < $1.markerKey }, skippedLines: max(0, lines - Set(usable.map(\.line)).count),
                                         textTooLarge: false, severalPeople: answer.severalPeople)
    }
}
