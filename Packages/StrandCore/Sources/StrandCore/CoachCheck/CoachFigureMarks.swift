// i18n: data (catalogue phrases; German in backlog/plans/strings/round-b-w11.md until the catalogue has them)
import Foundation

/// One figure of a reply that `CoachFigureCheck` found neither in what the coach was given nor following from it. Kept with
/// the message, so the mark is there again when the chat is opened later, when the evidence is long gone.
public struct CoachFigureMark: Codable, Equatable, Sendable {
    /// Place in the reply in UTF-16 units, as both phones count.
    public let start: Int, length: Int
    public let text: String
    public let reason: CoachFigureCheck.Reason?
    /// The length of the reply it was found in. A regenerated reply keeps its versions in one message; the mark speaks only of its own.
    public let replyLength: Int

    public init(start: Int, length: Int, text: String, reason: CoachFigureCheck.Reason?, replyLength: Int) {
        self.start = start; self.length = length; self.text = text; self.reason = reason; self.replyLength = replyLength
    }

    func fits(_ units: [UInt16]) -> Bool {
        replyLength == units.count && start >= 0 && length > 0 && start + length <= units.count
            && String(decoding: units[start..<start + length], as: UTF16.self) == text
    }
}

/// What a page shows of the check: a mark on the figure and one line under the reply. It only ever says that a figure was
/// not found, never that it is wrong and never that the others are right: the check finds part of what is invented.
///
/// Analysis migration required: no.
public enum CoachFigureMarks {
    /// The scheme of the link a marked figure becomes. It leads nowhere; the page opens the line under the reply.
    public static let scheme = "forge-figure"

    public struct Shown: Equatable, Sendable {
        /// The reply with each marked figure as a link of `scheme`. A figure in code or inside a link stays as it is.
        public let text: String
        public let line: CatalogPhrase
        public let figures: [Figure]
        public let explain: CatalogPhrase
    }
    public struct Figure: Equatable, Sendable {
        public let text: String
        public let why: CatalogPhrase
    }

    public static func marks(_ result: CoachFigureCheck.Result, reply: String) -> [CoachFigureMark] {
        let length = reply.utf16.count
        return result.notCovered.map { .init(start: $0.start, length: $0.length, text: $0.text, reason: $0.reason, replyLength: length) }
    }

    /// Nil when nothing is to be marked in this text.
    public static func shown(_ text: String, _ marks: [CoachFigureMark]) -> Shown? {
        let units = Array(text.utf16)
        var fitting: [CoachFigureMark] = []
        for mark in marks.sorted(by: { $0.start < $1.start }) where mark.fits(units) {
            if let last = fitting.last, mark.start < last.start + last.length { continue }
            fitting.append(mark)
        }
        guard !fitting.isEmpty else { return nil }
        var out: [UInt16] = [], at = 0
        for (i, mark) in fitting.enumerated() {
            out += units[at..<mark.start]
            let figure = units[mark.start..<mark.start + mark.length]
            at = mark.start + mark.length
            if linkable(units, mark) {
                out += "[".utf16
                out += figure
                out += "](\(scheme):\(i))".utf16
            } else {
                out += figure
            }
        }
        out += units[at...]
        let n = fitting.count
        return Shown(text: String(decoding: out, as: UTF16.self),
                     line: n == 1 ? CatalogPhrase("coach.figures.one", "One figure was not found in what the coach was given.")
                         : CatalogPhrase("coach.figures.many", "%lld figures were not found in what the coach was given.", [.int(n)]),
                     figures: fitting.map { .init(text: $0.text, why: why($0.reason)) },
                     explain: CatalogPhrase("coach.figures.explain", "Forge marks only what it is sure about. A figure without a mark is not proven right."))
    }

    /// Plain letters and digits in plain text: a link inside code or another link would show its brackets.
    private static func linkable(_ units: [UInt16], _ mark: CoachFigureMark) -> Bool {
        let markup = Set("[]()*_`|\\\n".utf16)
        guard !units[mark.start..<mark.start + mark.length].contains(where: markup.contains) else { return false }
        let from = units[..<mark.start].lastIndex(of: 10).map { $0 + 1 } ?? 0
        let before = units[from..<mark.start]
        guard before.filter({ $0 == 96 }).count % 2 == 0 else { return false }
        if let open = before.lastIndex(of: 91), before[open...].firstIndex(of: 93) == nil { return false }
        if let close = before.lastIndex(of: 93), close + 1 < mark.start, units[close + 1] == 40, before[(close + 1)...].firstIndex(of: 41) == nil { return false }
        return fence(units[..<from]) == false
    }

    /// Whether a code block is open at the end of `units`.
    private static func fence(_ units: ArraySlice<UInt16>) -> Bool {
        units.split(separator: 10).filter { $0.drop { $0 == 32 }.starts(with: [96, 96, 96]) }.count % 2 == 1
    }

    private static func why(_ reason: CoachFigureCheck.Reason?) -> CatalogPhrase {
        switch reason {
        case .otherValue: return CatalogPhrase("coach.figure.otherValue", "Your data shows a different number here.")
        case .otherDay: return CatalogPhrase("coach.figure.otherDay", "This number belongs to another day.")
        case .otherMeasure: return CatalogPhrase("coach.figure.otherMeasure", "This number belongs to something else.")
        case .doesNotFollow: return CatalogPhrase("coach.figure.doesNotFollow", "This doesn't follow from your data.")
        case .wrongDate: return CatalogPhrase("coach.figure.wrongDate", "The day and the date don't match.")
        case .proposal, .general, .wearer, .earlierTurn, nil: return CatalogPhrase("coach.figure.notFound", "The coach was not given this number.")
        }
    }
}
