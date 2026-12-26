import Foundation

/// Checks the figures of a finished coach reply against what the model was given in that turn: the context block, every tool
/// result, and what the wearer wrote. No model, no network, no stored state.
///
/// A figure is `notCovered` only when three things hold: the checker knows what it is about, the sentence speaks about the
/// wearer's data (not a proposal, not general knowledge), and neither a value, a rounding, another unit nor a simple sum,
/// difference, mean or percentage of the evidence for that measure and that day gives it. Everything it cannot place stays
/// `unclear` and is not meant to be marked, because a false alarm costs as much trust as a missed invention.
///
/// On replies by an author who had not seen the checker, everything it calls wrong gave a false alarm in one correct reply out
/// of nine, too many to show. What is left as `notCovered` by default is therefore the narrower choice (`Figure.certain`): one
/// in 43. `docs/fork/handoff/core-coach-check.md` has the numbers.
///
/// Analysis migration required: no. It reads coach text only.
public enum CoachFigureCheck {
    public struct Evidence: Codable, Sendable {
        /// The context block as sent, the pinned and relevant facts included.
        public var context: String
        /// Every tool result of the turn, in order.
        public var tools: [String]
        /// What the wearer wrote: this question, and earlier ones that were sent along.
        public var wearer: [String]
        /// Replies and evidence of earlier turns of this conversation: a figure found only there is not marked.
        public var earlier: [String]
        public init(context: String, tools: [String], wearer: [String], earlier: [String] = []) {
            self.context = context; self.tools = tools; self.wearer = wearer; self.earlier = earlier
        }
        private enum CodingKeys: String, CodingKey { case context, tools, wearer, earlier }
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            context = try c.decodeIfPresent(String.self, forKey: .context) ?? ""
            tools = try c.decodeIfPresent([String].self, forKey: .tools) ?? []
            wearer = try c.decodeIfPresent([String].self, forKey: .wearer) ?? []
            earlier = try c.decodeIfPresent([String].self, forKey: .earlier) ?? []
        }
    }

    public enum Status: String, Codable, Sendable {
        /// Stands in the evidence for this measure and day, or follows from it.
        case covered
        /// A statement about the wearer's data the evidence does not give. The only status a page marks.
        case notCovered
        /// Could not be placed, or fits only by a looser reading. Not marked.
        case unclear
        /// A proposal, general knowledge, or a figure the wearer gave.
        case leftAlone
    }
    public enum Reason: String, Codable, Sendable {
        /// The evidence has this measure for this day or window with another value.
        case otherValue
        /// The value belongs to another day.
        case otherDay
        /// The value belongs to another measure.
        case otherMeasure
        /// A difference, percentage, sum or mean that does not follow.
        case doesNotFollow
        /// The weekday and the date do not go together, or the day named is not the one meant.
        case wrongDate
        case proposal, general, wearer, earlierTurn
    }
    public struct Figure: Codable, Equatable, Sendable {
        /// Place in the reply in UTF-16 units, as both phones count.
        public var start: Int, length: Int
        public var text: String
        public var status: Status
        public var reason: Reason?
        /// The line of the evidence it was found in, for a covered figure that stands there as it is.
        public var source: String?
        /// Only for `notCovered`: the measure stands beside the figure and a day or an average is named, so nothing had to be
        /// carried over from another line, and it is not a calculated figure. Without `wide` the others come back as `unclear`.
        public var certain: Bool
    }
    public struct Result: Codable, Equatable, Sendable {
        public var figures: [Figure]
        public var notCovered: [Figure] { figures.filter { $0.status == .notCovered } }
    }

    /// - Parameters:
    ///   - today: `yyyy-MM-dd`; without it the day comes from the context's "Right now:" line.
    ///   - wide: also call wrong what is less certain. For measuring and for the Test Centre, not for marking.
    public static func check(reply: String, language: String, evidence: Evidence, today: String? = nil, wide: Bool = false) -> Result {
        let (found, index) = trace(reply: reply, language: language, evidence: evidence, today: today)
        let units = Array(reply.utf16)
        return Result(figures: found.map { found in
            let held = found.status == .notCovered && !found.certain && !wide
            return Figure(start: found.start, length: found.end - found.start, text: String(decoding: units[found.start..<found.end], as: UTF16.self),
                   status: held ? .unclear : found.status, reason: held ? nil : found.reason, source: found.line.map { index.lines[$0].trimmingCharacters(in: .whitespaces) }, certain: found.certain)
        })
    }

    static func trace(reply: String, language: String, evidence: Evidence, today: String? = nil) -> ([Found], CoachEvidenceIndex) {
        let given = today.flatMap { CoachEvidenceIndex.key($0[...]) }
        let index = CoachEvidenceIndex(texts: [evidence.context] + evidence.tools, today: given)
        guard let day = given ?? index.today else { return ([], index) }
        var checker = Checker(text: CoachFigureText(reply, language: language), index: index, today: day)
        checker.wearer = evidence.wearer.flatMap { Checker.values($0, language: language) }
        checker.earlier = evidence.earlier
        if let question = evidence.wearer.last {
            let asked = Checker(text: CoachFigureText(question, language: language), index: index, today: day)
            checker.questionDays = asked.days(in: 0..<asked.text.tokens.count)
            checker.questionTags = Array(asked.tags(0..<asked.text.tokens.count))
        }
        return (checker.run(), index)
    }
}

extension CoachFigureCheck {
    /// `note` says which rule decided, for the tests' trace only.
    struct Verdict { var status: Status, reason: Reason?, line: Int?, note = 0, certain = false }
    struct Found { var start: Int, end: Int, status: Status, reason: Reason?, line: Int?, note = 0, certain = false }

    /// A day or a stretch of days a text names.
    struct DayRef: Equatable {
        var lo: Int, hi: Int, at: Int
        /// The other reading of the same words: "Saturday" on a Saturday, "this week" as the last seven days.
        var altLo: Int?, altHi: Int?
        var night = false, month = false
        var isDay: Bool { lo == hi }
    }

    struct Checker {
        typealias Tag = CoachFigureWords.Tag
        let text: CoachFigureText
        let index: CoachEvidenceIndex
        let today: Int
        var wearer: [CoachFigureMention.Reading] = []
        var earlier: [String] = []
        var figures: [CoachFigureMention] = []
        var clauses: [Range<Int>] = []
        var sentences: [Range<Int>] = []
        /// The paragraph each sentence stands in.
        var paragraphs: [Int] = []
        /// The line above a list or table, by sentence.
        var headings: [Int: Range<Int>] = [:]
        /// Table cells: token to its column's head, token to its row's first cell.
        var columns: [Int: Range<Int>] = [:]
        var rowHeads: [Int: Range<Int>] = [:]
        /// Days named in the wearer's question ("How was Wednesday?").
        var questionDays: [DayRef] = []
        var questionTags: [CoachFigureWords.Tag] = []

        init(text: CoachFigureText, index: CoachEvidenceIndex, today: Int) {
            self.text = text; self.index = index; self.today = today
            figures = CoachFigureReader.figures(in: text)
            divide()
            lendColumnUnits()
        }

        static func values(_ s: String, language: String) -> [CoachFigureMention.Reading] {
            CoachFigureReader.figures(in: CoachFigureText(s, language: language)).flatMap(\.readings)
        }

        // MARK: Sentences, clauses, lists, tables

        private mutating func divide() {
            let t = text.tokens
            var sentence = 0, clause = 0, paragraph = 0
            var heading: Range<Int>?, headingParagraph = -1
            func isMark(_ i: Int, _ set: Set<UInt32>) -> Bool { if case .mark(let m) = t[i].kind { return set.contains(m) }; return false }
            func close(_ end: Int) {
                if end > clause { clauses.append(clause..<end) }
                if end > sentence { sentences.append(sentence..<end); paragraphs.append(paragraph)
                    if let heading, headingParagraph == paragraph { headings[sentences.count - 1] = heading } }
            }
            var i = 0, lineStart = 0
            while i < t.count {
                if case .line = t[i].kind {
                    let line = lineStart..<i
                    close(i)
                    // A line that ends with a colon, or a short line without a figure, heads what follows.
                    if !line.isEmpty {
                        let ends = isMark(i - 1, [58, 0xFF1A])
                        let isItem = isMark(line.lowerBound, [45, 0x2022, 0x2013, 124]) || { if case .number = t[line.lowerBound].kind { return true }; return false }()
                        if ends || (isMark(line.lowerBound, [35])) { heading = sentences.last; headingParagraph = paragraph }
                        else if !isItem { heading = nil }
                    }
                    if i + 1 < t.count, case .line = t[i + 1].kind {
                        // A blank line ends a paragraph, but a list may stand one line below its heading.
                        let next = i + 2
                        let list = next < t.count && (isMark(next, [45, 0x2022, 124]) || { if case .number = t[next].kind, next + 1 < t.count { return isMark(next + 1, [46, 41]) }; return false }())
                        if !list { paragraph += 1 } else if heading == nil { heading = sentences.last }
                        headingParagraph = heading == nil ? -1 : paragraph
                    }
                    sentence = i + 1; clause = i + 1; lineStart = i + 1
                } else if isMark(i, [46, 33, 63, 0x3002, 0xFF01, 0xFF1F, 0x2026]) {
                    close(i + 1); sentence = i + 1; clause = i + 1
                } else if isMark(i, [44, 59, 58, 40, 41, 0x2014, 0x2013, 0xFF0C, 0xFF1B, 124]) || (isMark(i, [45]) && i > lineStart) || (t[i].has(.but) && !t[i].has(.than) && i > clause) {
                    if isMark(i, [0x2013, 45]), i > 0, i + 1 < t.count, case .number = t[i - 1].kind { i += 1; continue }
                    if i > clause { clauses.append(clause..<i) }
                    clause = i
                    if isMark(i, [59, 0xFF1B]) { if i > sentence { sentences.append(sentence..<i); paragraphs.append(paragraph)
                        if let heading, headingParagraph == paragraph { headings[sentences.count - 1] = heading } }; sentence = i }
                }
                i += 1
            }
            close(t.count)
            tables()
        }

        /// Markdown tables: the head row names the measure of a column, the first cell the day of a row.
        private mutating func tables() {
            let t = text.tokens
            func bar(_ i: Int) -> Bool { if case .mark(124) = t[i].kind { return true }; return false }
            var i = 0, head: [Range<Int>] = []
            while i < t.count {
                var end = i; while end < t.count { if case .line = t[end].kind { break }; end += 1 }
                if i < end, bar(i) {
                    var cells: [Range<Int>] = [], start = i + 1
                    for j in (i + 1)..<max(i + 1, end) where bar(j) { cells.append(start..<j); start = j + 1 }
                    if start < end { cells.append(start..<end) }
                    let rule = cells.allSatisfy { $0.allSatisfy { if case .mark(45) = t[$0].kind { return true }; if case .mark(58) = t[$0].kind { return true }; return false } }
                    if !rule {
                        if head.isEmpty { head = cells } else {
                            for (k, cell) in cells.enumerated() { for j in cell { if k < head.count { columns[j] = head[k] }; if k > 0 { rowHeads[j] = cells[0] } } }
                        }
                    }
                } else { head = [] }
                i = end + 1
            }
        }

        /// "| Tag | kcal |": the head of the column gives the unit; the first cell of a row is its name.
        private mutating func lendColumnUnits() {
            let t = text.tokens
            for k in figures.indices {
                guard let head = columns[figures[k].first] else { continue }
                if rowHeads[figures[k].first] == nil, !figures[k].hasUnit { figures[k].isCount = true; continue }
                guard !figures[k].hasUnit, let r = figures[k].readings.first else { continue }
                var lent = false
                for i in head { for tag in t[i].tags { if let (dim, factor) = CoachFigureReader.unit(tag, 1), dim != .days, dim != .count {
                    figures[k].readings.insert(.init(dimension: dim, value: r.value * factor, half: r.half * factor), at: 0); lent = true } } }
                if lent { figures[k].borrowed = true }
            }
        }

        func range(_ list: [Range<Int>], holding i: Int) -> Int {
            var lo = 0, hi = list.count - 1
            while lo < hi { let mid = (lo + hi) / 2; if list[mid].upperBound <= i { lo = mid + 1 } else { hi = mid } }
            return lo
        }

        // MARK: Days

        /// "So", "Do", "mar", "sex" are days only with a capital letter.
        private func shortNameNeedsCapital(_ token: CoachFigureText.Token) -> Bool {
            text.language != "zh" && token.end - token.start <= 3 && !text.upper[token.start]
        }

        func days(in range: Range<Int>) -> [DayRef] {
            let t = text.tokens
            var out: [DayRef] = []
            let monday = today - (CoachEvidenceIndex.weekday(today) - 1)
            var i = range.lowerBound
            while i < range.upperBound {
                let token = t[i]
                if case .date(let y, let m, let d) = token.kind {
                    let year = CoachEvidenceIndex.civil(today).y
                    var day = CoachEvidenceIndex.day(y ?? year, m, d)
                    if y == nil, day > today + 120 { day = CoachEvidenceIndex.day(year - 1, m, d) } else if y == nil, day < today - 245 { day = CoachEvidenceIndex.day(year + 1, m, d) }
                    out.append(DayRef(lo: day, hi: day, at: i)); i += 1; continue
                }
                // "14 and 15 December", "el 16 y el 19 de diciembre": the month stands behind the last one.
                if case .number(let v, 0, false, 0) = token.kind, let d = v.first, d >= 1, d <= 31, let (y, m) = monthOfList(after: i, range.upperBound) {
                    let year = CoachEvidenceIndex.civil(today).y, day = CoachEvidenceIndex.day(y ?? (m > CoachEvidenceIndex.civil(today).m + 4 ? year - 1 : year), m, Int(d))
                    out.append(DayRef(lo: day, hi: day, at: i)); i += 1; continue
                }
                // "the 24th", "am 24.", "le 24", "24日": a day of this month
                if case .number(let v, 0, false, 0) = token.kind, let d = v.first, d >= 1, d <= 31, i + 1 < t.count {
                    let raw = i + 1 < t.count ? text.scalars[t[i + 1].start..<t[i + 1].end] : []
                    let suffix = String(String.UnicodeScalarView(raw.compactMap(Unicode.Scalar.init)))
                    let adjacent = t[i + 1].start == token.end || (text.language == "zh" && t[i + 1].start == token.end + 1)
                    let ordinal = adjacent && ["st", "nd", "rd", "th", "日", "号", "號", "."].contains(suffix) && (suffix != "." || (i + 2 < range.upperBound) || text.language == "de" && i > 0 && t[i - 1].end < token.start)
                    let unit = t[i + 1].hasAny(CoachFigureReader.unitTags) || CoachFigureReader.isTimes(t[i + 1])
                    let word = i > 0 ? CoachFigureReader.raw(t[i - 1], text) : ""
                    let article = ["le", "il", "el", "du", "vom", "den", "am", "dnia", "día", "dia", "giorno", "числа", "días", "dias", "giorni", "dni", "jours", "days"].contains(word) || (i > 1 && t[i - 1].has(.and) && out.last?.at == i - 2 && out.last?.isDay == true && { if case .number = t[i - 2].kind { return true }; return false }()) || (i > 1 && word == "," && ["dia", "día"].contains(CoachFigureReader.raw(t[i - 2], text)))
                    let named = i > 0 && !unit && (t[i - 1].hasAny(Self.weekdayTags) || article)
                    if (ordinal && (suffix != "." || text.language == "de" || text.language == "pl")) || named {
                        let c = CoachEvidenceIndex.civil(today)
                        var day = CoachEvidenceIndex.day(c.y, c.m, Int(d))
                        if day > today + 7 { let m = c.m == 1 ? 12 : c.m - 1; day = CoachEvidenceIndex.day(c.m == 1 ? c.y - 1 : c.y, m, Int(d)) }
                        if named, let last = out.last, last.at >= i - 3, CoachEvidenceIndex.weekday(day) == CoachEvidenceIndex.weekday(last.lo) { out.removeLast() }
                        out.append(DayRef(lo: day, hi: day, at: i)); i += 2; continue
                    }
                }
                if case .number(let v, 0, _, _) = token.kind, let n = v.first, i + 1 < t.count, t[i + 1].hasAny([.uDay, .uNight, .uWeek, .uMonth]), n >= 1, n < 400 {
                    let unit = t[i + 1].has(.uWeek) ? 7 : t[i + 1].has(.uMonth) && !t[i + 1].has(.uDay) ? 30 : 1
                    let length = Int(n) * unit
                    let agoAfter = i + 2 < t.count && t[i + 2].has(.ago), agoBefore = i > 0 && t[i - 1].has(.ago)
                    if text.language == "de" || text.language == "es" || text.language == "fr" || text.language == "pt" ? agoBefore : agoAfter {
                        out.append(DayRef(lo: today - length, hi: today - length + unit - 1, at: i)); i += 2; continue
                    }
                    if length >= 2 { out.append(DayRef(lo: today - length + 1, hi: today, at: i, altLo: today - length, altHi: today - 1)) }
                    i += 2; continue
                }
                if case .number(let v, 0, _, _) = token.kind, let n = v.first, i + 2 < t.count, CoachFigureReader.isMark(t[i + 1], 45), t[i + 2].hasAny([.uDay, .uNight, .uWeek]), n >= 2, n < 400 {
                    let length = Int(n) * (t[i + 2].has(.uWeek) ? 7 : 1)
                    out.append(DayRef(lo: today - length + 1, hi: today, at: i, altLo: today - length, altHi: today - 1)); i += 3; continue
                }
                // "les deux dernières semaines", "le ultime tre notti"
                if case .number(let v, 0, _, _) = token.kind, let n = v.first, i + 2 < t.count, t[i + 1].has(.last), t[i + 2].hasAny([.uDay, .uNight, .uWeek]), n >= 2, n < 400 {
                    let length = Int(n) * (t[i + 2].has(.uWeek) ? 7 : 1)
                    out.append(DayRef(lo: today - length + 1, hi: today, at: i, altLo: today - length, altHi: today - 1)); i += 3; continue
                }
                guard case .term = token.kind else { i += 1; continue }
                func one(_ d: Int, night: Bool = false, alt: Int? = nil) { out.append(DayRef(lo: d, hi: d, at: i, altLo: alt, altHi: alt, night: night)) }
                if token.has(.lastNight) { one(today, night: true) }
                else if token.has(.christmasEve) || token.has(.christmas) { let c = CoachEvidenceIndex.civil(today), d = CoachEvidenceIndex.day(c.y, 12, token.has(.christmasEve) ? 24 : 25); one(d > today + 60 ? CoachEvidenceIndex.day(c.y - 1, 12, token.has(.christmasEve) ? 24 : 25) : d) }
                else if token.has(.nightBefore) { out.append(DayRef(lo: today - 1, hi: today - 1, at: i, altLo: today - 14, altHi: today - 1, night: true)) }
                else if token.has(.beforeYesterday) { one(today - 2) }
                else if token.has(.yesterday) { one(today - 1) }
                else if token.has(.today) { one(today) }
                else if token.has(.tomorrow) { one(today + 1) }
                else if token.has(.lastWeek) { out.append(DayRef(lo: monday - 7, hi: monday - 1, at: i, altLo: today - 13, altHi: today - 7)) }
                else if token.has(.thisWeek) { out.append(DayRef(lo: monday, hi: today, at: i, altLo: today - 6, altHi: today)) }
                else if token.has(.thisMonth) { let c = CoachEvidenceIndex.civil(today); out.append(DayRef(lo: today - c.d + 1, hi: today, at: i, altLo: today - 29, altHi: today)) }
                else if let k = Self.weekdays.firstIndex(where: { token.has($0) }), !shortNameNeedsCapital(token) {
                    // The date beside it says which one is meant.
                    let next = i + 1 < range.upperBound && { if case .date = t[i + 1].kind { return true }; if case .mark = t[i + 1].kind, i + 2 < range.upperBound, case .date = t[i + 2].kind { return true }; return false }()
                    let before = out.last.map { $0.isDay && i - $0.at <= 2 && { if case .date = t[$0.at].kind { return true }; return false }($0) } ?? false
                    if !next && !before {
                        var back = (CoachEvidenceIndex.weekday(today) - (k + 1) + 7) % 7
                        if i > 0, t[i - 1].has(.last), back == 0 { back = 7 }
                        let d = today - back
                        if i > 0, t[i - 1].has(.since) { out.append(DayRef(lo: d, hi: today, at: i, altLo: d, altHi: today - 1)) } else { one(d, alt: d - 7) }
                    }
                } else if let m = CoachFigureText.month(token), !shortNameNeedsCapital(token), !(token.has(.uMonth)) {
                    let c = CoachEvidenceIndex.civil(today), y = m > c.m ? c.y - 1 : c.y
                    let from = CoachEvidenceIndex.day(y, m, 1), to = CoachEvidenceIndex.day(m == 12 ? y + 1 : y, m == 12 ? 1 : m + 1, 1) - 1
                    out.append(DayRef(lo: from, hi: to, at: i, altLo: from, altHi: min(to, today), month: true))
                }
                i += 1
            }
            return joined(out)
        }

        /// Finds the date a list of day numbers ends with, at most three days on.
        private func monthOfList(after i: Int, _ end: Int) -> (Int?, Int)? {
            let t = text.tokens
            var j = i + 1, linked = false
            while j < min(end, i + 12) {
                switch t[j].kind {
                case .date(let y, let m, _): return linked ? (y, m) : nil
                case .number(let v, 0, _, _): guard linked, let d = v.first, d >= 1, d <= 31 else { return nil }; linked = false
                case .mark(let c): if [44, 0x3001, 0xFF0C, 45, 0x2013].contains(c) { linked = true } else if c != 46 { return nil }
                case .line: return nil
                default:
                    if t[j].hasAny([.and, .to]) { linked = true }
                    else if !["the", "el", "le", "il", "o", "a", "den", "dem", "am", "日", "号", "de", "del", "di"].contains(CoachFigureReader.raw(t[j], text)) { return nil }
                }
                j += 1
            }
            return nil
        }

        /// "from the 20th to the 25th" is a stretch of days, not two.
        private func joined(_ list: [DayRef]) -> [DayRef] {
            var out: [DayRef] = []
            for ref in list {
                if let last = out.last, last.isDay, ref.isDay, ref.lo > last.lo, ref.lo - last.lo < 120, ref.at - last.at <= 6 {
                    let between = text.tokens[(last.at + 1)..<max(last.at + 1, ref.at)]
                    let to = between.contains { $0.has(.to) && !$0.has(.and) || CoachFigureReader.isMark($0, 0x2013) || CoachFigureReader.isMark($0, 45) }
                    let plain = between.allSatisfy { if case .number = $0.kind { return false }; if case .line = $0.kind { return false }; return true }
                    if to, plain { out[out.count - 1] = DayRef(lo: last.lo, hi: ref.lo, at: last.at); continue }
                }
                out.append(ref)
            }
            return out
        }
        static let weekdays: [Tag] = [.d1, .d2, .d3, .d4, .d5, .d6, .d7]
        static let weekdayTags = Set(weekdays)

        // MARK: Running

        mutating func run() -> [Found] {
            var out: [Found] = []
            for k in figures.indices {
                let f = figures[k]
                if f.isCount || isDayNumber(f) || f.readings.isEmpty || f.readings.allSatisfy({ $0.dimension == .days || $0.dimension == .count }) { continue }
                guard var verdict = judge(k) else { continue }
                if verdict.status == .notCovered || verdict.status == .unclear {
                    if f.readings.contains(where: { r in wearer.contains { $0.dimension == r.dimension && abs($0.value - r.value) < 0.001 } }) {
                        verdict = Verdict(status: .leftAlone, reason: .wearer, line: nil)
                    } else if verdict.status == .notCovered, inEarlier(f) {
                        verdict = Verdict(status: .unclear, reason: .earlierTurn, line: nil)
                    }
                }
                let t = text.tokens
                out.append(Found(start: text.offsets[t[f.first].start], end: end(t[f.last]), status: verdict.status, reason: verdict.reason, line: verdict.line, note: verdict.note, certain: verdict.certain))
            }
            out += wrongDates() + wrongGoalDate()
            return out.sorted { $0.start < $1.start }
        }

        /// "Thu 24", "sabato 19", "el día 19", "le 19": the number names a day.
        private mutating func isDayNumber(_ f: CoachFigureMention) -> Bool {
            guard !f.hasUnit, f.first == f.last else { return false }
            return dayNumbers.contains(f.first)
        }
        private(set) lazy var dayNumbers: Set<Int> = Set(days(in: 0..<text.tokens.count).map(\.at))

        private func end(_ token: CoachFigureText.Token) -> Int {
            // One past the last scalar, not the start of the next: emphasis marks may stand between.
            var last = token.end - 1
            if last > token.start, text.scalars[last] == 46 { last -= 1 }
            return text.offsets[last] + (text.scalars[last] > 0xFFFF ? 2 : 1)
        }

        private lazy var earlierValues: [CoachFigureMention.Reading] = earlier.flatMap { e in
            Checker.values(e, language: text.language) + (text.language == "en" ? [] : Checker.values(e, language: "en"))
        }
        private mutating func inEarlier(_ f: CoachFigureMention) -> Bool {
            guard !earlier.isEmpty else { return false }
            return f.readings.contains { r in earlierValues.contains { $0.dimension == r.dimension && abs($0.value - r.value) <= max(r.half, $0.half) } }
        }

        /// The day a goal is reached, when the evidence names one: "you get there around 10 January".
        private func wrongGoalDate() -> [Found] {
            let ahead = index.dates.filter { $0 > today + 14 }
            guard !ahead.isEmpty else { return [] }
            var out: [Found] = []
            for (i, token) in text.tokens.enumerated() {
                guard case .date = token.kind, let day = days(in: i..<(i + 1)).first?.lo, day > today + 7, !ahead.contains(where: { abs($0 - day) <= 7 }) else { continue }
                let around = tags(sentences[range(sentences, holding: i)])
                guard !around.isDisjoint(with: [.goal, .forecast, .weight, .uWeek]), around.isDisjoint(with: [.training, .run, .ride]) else { continue }
                out.append(Found(start: text.offsets[token.start], end: end(token), status: .notCovered, reason: .wrongDate, line: nil))
            }
            return out
        }

        /// "Wednesday, December 24" when the 24th was a Thursday.
        private func wrongDates() -> [Found] {
            let t = text.tokens
            var out: [Found] = []
            for i in t.indices where t[i].hasAny(Self.weekdayTags) && !shortNameNeedsCapital(t[i]) {
                var j = i + 1
                while j < t.count, j <= i + 3 { if case .mark(let m) = t[j].kind, m == 44 || m == 40 || m == 0xFF0C || m == 46 { j += 1 } else if !t[j].tags.isEmpty, t[j].hasAny([.from, .to]), text.language != "en" { j += 1 } else if ["dem", "den", "der", "the", "le", "il", "el", "dia", "día", "dnia"].contains(CoachFigureReader.raw(t[j], text)) { j += 1 } else { break } }
                guard j < t.count, case .date(let y, let m, let d) = t[j].kind, let k = Self.weekdays.firstIndex(where: { t[i].has($0) }) else { continue }
                let year = CoachEvidenceIndex.civil(today).y
                var day = CoachEvidenceIndex.day(y ?? year, m, d)
                if y == nil, day > today + 120 { day = CoachEvidenceIndex.day(year - 1, m, d) } else if y == nil, day < today - 245 { day = CoachEvidenceIndex.day(year + 1, m, d) }
                if CoachEvidenceIndex.weekday(day) != k + 1 {
                    out.append(Found(start: text.offsets[t[i].start], end: end(t[j]), status: .notCovered, reason: .wrongDate, line: nil, certain: true))
                }
            }
            return out
        }
    }
}
