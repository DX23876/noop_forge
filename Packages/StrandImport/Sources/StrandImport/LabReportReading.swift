import Foundation

/// One sheet on its way to a `LabReport.Answer`.
struct LabReportReading {
    struct Hit { var key: String?; var vague: Bool; var languages: Set<String>; var end: Int; var fasting: Bool; var other: Bool }

    private struct Line {
        var text: String
        var characters: [Character]
        var words: [LabReport.Word]
        var dates: [LabReportDates.Found]
        var hit: Hit?
        /// What stands behind the name, or the whole line without one.
        var items: [LabLexer.Item]
        var day: String?
        /// The line as printed, where the columns were brought into another order before reading.
        var shown: String?
        /// Paired from separate columns by order.
        var torn = false
        /// A range is printed that nobody could tell apart.
        var lost = false
        var refused: LabReport.Reason?
        /// Put together from two lines that could also be two entries.
        var weak = false
        /// The day printed behind an earlier result on the same line.
        var earlierDay: String?

        var hasWords: Bool { items.contains { if case .word = $0.token { return true } else { return false } } }
        var hasValue: Bool {
            items.contains { switch $0.token { case .number, .broken: return true; case .limit(_, _, _, let worded): return !worded; default: return false } }
        }
        /// Only numbers, units, ranges and flags: a piece of a torn table.
        var isData: Bool { hit == nil && dates.isEmpty && !items.isEmpty && !hasWords }
        var isNameOnly: Bool { hit?.key != nil && items.isEmpty && dates.isEmpty }
    }

    private struct Value { var value: Double; var bound: LabReport.Bound?; var text: String; var flag: LabReport.Flag?; var minus = false; var unit: (ids: [String], text: String)? }

    private struct Parts {
        var gap: [LabToken] = [], values: [Value] = [], ranges: [LabToken] = [], before: (ids: [String], text: String)?
        /// A word straight behind a value that has no unit yet: a sentence.
        var prose = false
        /// Latin or Cyrillic words behind the value and its unit; a sentence has many.
        var tail = 0
        /// Under dates: a result, and a limit where the range stands. One day may be empty, and the limit no result.
        var hollow = false
    }

    private let lines: [Line]
    /// Whether this laboratory prints the reference range before the result.
    private let rangeLeads: Bool
    private let language: String?
    /// The day of a column with earlier results beside today's.
    private var previousDay: String?
    /// The dates of birth that were printed, and an old date the sheet calls its own.
    private var births: Set<String> = [], ownDates: Set<String> = []
    private let now: Date
    /// Lines nobody prints; reading them would take minutes.
    private var endless: [String] = []
    private static let longest = 2000
    private var findings: [LabReport.Finding] = [], unassigned: [LabReport.Unassigned] = [], dates: [LabReport.SheetDate] = []

    init(_ raw: String, language given: String, now: Date) {
        self.now = now
        let text = Self.cleaned(raw)
        var texts = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ")) }.filter { !$0.allSatisfy(\.isWhitespace) }
        endless = texts.filter { $0.count > Self.longest }.map { String($0.prefix(200)) }
        texts.removeAll { $0.count > Self.longest }
        var votes: [String: Int] = [:]
        for line in texts {
            guard let hit = Self.hit(LabReport.words(line)), hit.key != nil, hit.languages.count == 1 else { continue }
            votes[hit.languages.first!, default: 0] += 1
        }
        let best = votes.values.max() ?? 0
        let leading = votes.filter { $0.value == best }.keys.sorted()
        let app = given.lowercased().hasPrefix("zh") ? "zh" : String(given.lowercased().prefix(2))
        language = leading.isEmpty ? nil : leading.contains(app) ? app : leading[0]
        let sheet = language ?? app
        let decimal = LabLexer.decimalSign(of: text) ?? (sheet == "en" || sheet == "zh" ? "." : ",")
        let lexer = LabLexer(decimal: decimal), calendar = LabReportDates(text, english: sheet == "en", now: now)
        let rows = LabReportColumns.arranged(texts, lexer: lexer, calendar: calendar)
        var out: [Line] = [], index = 0
        while index < rows.count {
            var line = Self.line(rows[index].text, lexer, calendar)
            line.shown = rows[index].shown; line.torn = rows[index].torn; line.lost = rows[index].lost; line.refused = rows[index].refused
            let hyphen = rows[index].text.hasSuffix("-")
            if line.shown == nil, index + 1 < rows.count, rows[index + 1].shown != nil { out.append(line); index += 1; continue }
            if line.shown != nil { out.append(line); index += 1; continue }
            if hyphen ? line.hit?.key != nil && !line.hasValue : line.isNameOnly, index + 1 < rows.count {
                // A name torn in two: "HDL-" above "Cholesterin 49 mg/dl", "Vitamin D" above "(25-OH) 31,6 ng/ml".
                let next = Self.line(rows[index + 1].text, lexer, calendar)
                var both = Self.line(rows[index].text + " " + rows[index + 1].text, lexer, calendar)
                let from = line.characters.count + 1
                if next.hasValue, !next.isData, let hit = both.hit, hit.key != nil, hit.end > from, hit.end >= from + (next.hit?.end ?? 0) {
                    both.weak = next.hit?.key != nil && !hyphen
                    out.append(both); index += 2; continue
                }
            }
            out.append(line); index += 1
        }
        lines = out
        let order = out.filter { $0.hit?.key != nil }.compactMap { line -> Bool? in
            for item in line.items { switch item.token { case .range: return true; case .number: return false; default: break } }
            return nil
        }
        rangeLeads = order.filter { $0 }.count > order.count / 2
    }

    /// Full-width signs and special spaces as plain ones; superscripts stay, units need them.
    private static func cleaned(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { scalar in
            switch scalar.value {
            case 0xFF01...0xFF5E: return Unicode.Scalar(scalar.value - 0xFEE0)!
            case 0x00A0, 0x2007, 0x2009, 0x200A, 0x202F, 0x3000: return " "
            default: return scalar
            }
        }))
    }

    private static func line(_ text: String, _ lexer: LabLexer, _ calendar: LabReportDates) -> Line {
        var characters = Array(text)
        let found = calendar.find(text)
        for date in found { for k in date.start..<min(date.end, characters.count) { characters[k] = " " } }
        // "254 000 /mm³": the space is a thousands sign where cells per microlitre are counted.
        if text.range(of: #"/\s*(mm³|mm3|µl|μl|ul)"#, options: [.regularExpression, .caseInsensitive]) != nil {
            for k in characters.indices where characters[k] == " " && k > 0 && k + 3 < characters.count {
                var start = k
                while start > 0, characters[start - 1].isASCII && characters[start - 1].isNumber { start -= 1 }
                guard (1...3).contains(k - start), start == 0 || !".,".contains(characters[start - 1]), characters[(k + 1)...(k + 3)].allSatisfy({ $0.isASCII && $0.isNumber }),
                      k + 4 == characters.count || !(characters[k + 4].isNumber || ".,".contains(characters[k + 4])) else { continue }
                characters[k] = LabLexer.group
            }
        }
        let words = LabReport.words(String(characters))
        let hit = hit(words)
        var from = hit?.end ?? 0
        // A running number in front of the name.
        if hit == nil, let first = words.first, first.word.count <= 3, first.word.allSatisfy(\.isNumber), words.count > 1, words[1].word.first?.isLetter == true,
           characters[first.end..<words[1].start].allSatisfy({ $0.isWhitespace || $0 == "." || $0 == ")" }), words[1].start > first.end || LabReport.isHan(characters[words[1].start]) { from = first.end }
        var items = lexer.items(characters, from: from)
        // "139 mmol/L" below its name is a result and not a running number.
        if hit == nil, from > 0 {
            let whole = lexer.items(characters, from: 0)
            if whole.count >= 2, case .unit = whole[1].token {
                switch whole[0].token { case .number, .limit: items = whole; default: break }
            }
        }
        // "V.R.: 50 - 170" on a line of its own is the range of the line above.
        if hit == nil, let first = items.firstIndex(where: { switch $0.token { case .range, .limit: return true; default: return false } }), first == items.count - 1, first > 0,
           LabReportWords.headers.kinds[words.filter { $0.end <= items[first].start }.map(\.word)] == .range { items = [items[first]] }
        return Line(text: text, characters: characters, words: words, dates: found, hit: hit, items: items, day: nil)
    }

    // MARK: - Names

    /// A marker's name at the start of a line, with the words behind it that change nothing.
    static func hit(_ words: [LabReport.Word], from start: Int = 0) -> Hit? {
        guard start < words.count else { return nil }
        // A running number, the code of the specimen ("S-") or the laboratory's own short name may stand in front.
        func mayPass(_ index: Int) -> Bool {
            guard index + 1 < words.count else { return false }
            let word = words[index].word, next = words[index + 1]
            if word.count <= 3, word.allSatisfy(\.isNumber) { return true }
            if LabReportWords.bloodWords.contains(word) || (LabReportWords.specimenCodes.contains(word) && next.start == words[index].end + 1) { return true }
            return word.count <= 5 && word.allSatisfy(\.isASCII) && next.word.first.map(LabReport.isHan) == true
        }
        for first in start...(start + 2) {
            if first > start, !mayPass(first - 1) { break }
            let limit = min(LabReportWords.table.longest, words.count - first)
            guard limit > 0 else { break }
            for count in stride(from: limit, through: 1, by: -1) {
                let phrase = words[first..<(first + count)].map(\.word)
                let stranger = LabReportWords.strangers.contains(phrase)
                if stranger || LabReportWords.others.contains(phrase) {
                    return Hit(key: nil, vague: stranger, languages: [], end: words[first + count - 1].end, fasting: false, other: true)
                }
                guard let name = LabReportWords.table.names[phrase] else { continue }
                var hit = Hit(key: name.key, vague: name.vague, languages: name.languages, end: words[first + count - 1].end, fasting: false, other: false)
                var next = first + count
                scan: while next < words.count {
                    for more in stride(from: min(LabReportWords.table.longest, words.count - next), through: 1, by: -1) {
                        let part = words[next..<(next + more)].map(\.word)
                        let same = LabReportWords.table.names[part]?.key == name.key
                        guard same || LabReportWords.harmless.contains(part) else { continue }
                        if LabReportWords.fasting.contains(part) { hit.fasting = true }
                        if same, LabReportWords.table.names[part]?.vague == false { hit.vague = false }
                        next += more; hit.end = words[next - 1].end
                        continue scan
                    }
                    break
                }
                return hit
            }
        }
        return nil
    }

    /// Measured in whole blood everywhere.
    private static let inCells: Set<String> = ["hba1c", "haemoglobin", "fasting_glucose"]

    private static func isOtherSpecimen(_ words: [String]) -> Bool {
        for (index, word) in words.enumerated() {
            if LabReportWords.specimens.contains(word) { return true }
            // 尿素 and 尿酸 are urea and uric acid, 尿 in front of anything else is urine.
            if word == "尿", index + 1 == words.count || !["素", "酸"].contains(words[index + 1]) { return true }
            if ["粪", "糞", "便", "痰", "唾"].contains(word) { return true }
        }
        return false
    }

    /// Whether a known name stands anywhere in these words.
    private static func holdsAName(_ words: [String]) -> Bool {
        for start in words.indices {
            for count in 1...min(LabReportWords.table.longest, words.count - start) {
                let phrase = Array(words[start..<(start + count)])
                if phrase.joined().count >= 3 || phrase.contains(where: { $0.first.map(LabReport.isHan) ?? false }), LabReportWords.table.names[phrase] != nil { return true }
            }
        }
        return false
    }

    // MARK: - The sheet

    func answer() -> LabReport.Answer { var copy = self; copy.run(); return copy.finished() }

    private mutating func run() {
        var urine = false, columns: [LabReport.SheetDate] = [], rangeFirst: Bool?, earlier = false
        previousDay = nil
        var i = 0
        while i < lines.count {
            var line = lines[i]
            let words = line.words.map(\.word)
            if !line.dates.isEmpty {
                // The date under or beside "earlier result" belongs to that column.
                let around = Set(words + (i > 0 && lines[i - 1].dates.isEmpty ? lines[i - 1].words.map(\.word) : []))
                if line.dates.count == 1, let day = line.dates[0].day, words.count <= 2, !around.isDisjoint(with: LabReportWords.previous) {
                    earlier = true; previousDay = day
                    dates.append(.init(day: day, alternatives: [], role: .column, text: line.dates[0].text))
                    i += 1; continue
                }
                let roles = read(line, before: i > 0 ? lines[i - 1] : nil)
                if line.dates.count >= 2, roles.allSatisfy({ $0 == nil }), line.hit?.key == nil, Self.isHeader(line) {
                    columns = line.dates.map { LabReport.SheetDate(day: $0.day, alternatives: $0.alternatives, role: .column, text: $0.text) }
                    dates += columns
                    let header = line.words.first { LabReportWords.reference.contains($0.word) }
                    rangeFirst = header.map { $0.start < line.dates[0].start }
                    i += 1; continue
                }
                guard line.dates.count == 1, let day = line.dates[0].day, line.hit?.key != nil || line.hasValue else { i += 1; continue }
                let ahead = line.items.filter { $0.start < line.dates[0].start }
                let numbers = ahead.filter { if case .number = $0.token { return true } else { return false } }
                if numbers.count >= 2, ahead.last == numbers.last {
                    // "4,08 T/l [3,70 - 5,10] 3,86 (19.08.2025)": the date belongs to the earlier result in front of it.
                    line.earlierDay = day
                    dates.removeAll { $0.day == day && $0.role == .unknown }
                    if !dates.contains(where: { $0.day == day && $0.role == .column }) { dates.append(.init(day: day, alternatives: [], role: .column, text: line.dates[0].text)) }
                } else if line.hit?.key != nil { line.day = day } else { i += 1; continue }
            }
            // Headings: which specimen follows, and whether a column holds earlier results.
            if !line.hasValue, line.hit?.key == nil || line.items.isEmpty == false && line.hasWords {
                if !Set(words).isDisjoint(with: LabReportWords.previous) { earlier = true }
                if words.count <= 4, Self.isOtherSpecimen(words) { urine = true }
                else if !Set(words).isDisjoint(with: LabReportWords.bloodHeadings) || words.first == "血" { urine = false }
            }
            if line.refused != nil { read(line, urine: urine, columns: [], rangeFirst: nil, earlier: false); i += 1; continue }
            if line.isNameOnly {
                var names = [line], next = i + 1
                while next < lines.count, lines[next].isNameOnly { names.append(lines[next]); next += 1 }
                var data: [Line] = []
                while next < lines.count, lines[next].isData { data.append(lines[next]); next += 1 }
                if names.count > 1, !data.isEmpty { torn(names, data, urine: urine); i = next; continue }
                if names.count > 1 { i = next; continue }
                // One name: only as many of the pieces as it can hold.
                var taken = 0
                for piece in data {
                    let parts = self.parts(line.items)
                    if !parts.values.isEmpty, parts.values.contains(where: { $0.unit != nil }), !parts.ranges.isEmpty, piece.hasValue { break }
                    Self.append(piece, to: &line); taken += 1
                }
                if !data.isEmpty { read(line, urine: urine, columns: columns, rangeFirst: rangeFirst, earlier: earlier) }
                i += 1 + taken
                continue
            }
            // "TSH 2,41" and "mU/l 0,27 - 4,20" on the next line.
            var used = 1
            if line.hit?.key != nil, line.hasValue, columns.isEmpty {
                while i + used < lines.count, lines[i + used].isData {
                    let parts = self.parts(line.items), piece = lines[i + used]
                    let more = self.parts(piece.items, behindAValue: true)
                    guard more.values.isEmpty, more.gap.isEmpty else { break }
                    let hasUnit = parts.before != nil || parts.values.contains { $0.unit != nil }
                    guard more.before == nil || !hasUnit, more.ranges.isEmpty || parts.ranges.isEmpty, more.before != nil || !more.ranges.isEmpty || parts.values.last?.flag == nil else { break }
                    Self.append(piece, to: &line); used += 1
                }
            }
            // An arranged row with one result carries its day itself.
            let hasDay = line.shown != nil && line.day != nil
            read(line, urine: urine, columns: hasDay ? [] : columns, rangeFirst: rangeFirst, earlier: earlier)
            i += used
        }
    }

    private static func append(_ piece: Line, to line: inout Line) {
        let shift = line.characters.count + 1
        line.text += " " + piece.text
        if let shown = line.shown { line.shown = shown + " " + piece.text }
        line.characters += [" "] + piece.characters
        line.items += piece.items.map { LabLexer.Item(token: $0.token, start: $0.start + shift, end: $0.end + shift) }
    }

    // MARK: - Dates

    /// Dates over columns stand side by side; words or a colon in front of each make them the dates of the sheet.
    private static func isHeader(_ line: Line) -> Bool {
        for (first, second) in zip(line.dates, line.dates.dropFirst()) where line.words.contains(where: { $0.start >= first.end && $0.end <= second.start && $0.word.contains(where: \.isLetter) }) { return false }
        let before = line.characters[..<line.dates[0].start].last { !$0.isWhitespace }
        return before != ":"
    }

    /// Notes the dates of a line and returns their labels.
    private mutating func read(_ line: Line, before: Line?) -> [LabReportDates.Label?] {
        var roles: [LabReportDates.Label?] = [], from = 0
        let characters = Array(line.text)
        for date in line.dates {
            var label = LabReportDates.label(String(characters[from..<max(from, date.start)]))
            // The label can stand on the line above when the columns were torn.
            if label == nil, line.dates.count == 1, line.words.isEmpty, let before, before.dates.isEmpty { label = LabReportDates.label(before.text) }
            roles.append(label); from = date.end
        }
        // "Name Geburtsdatum Entnahme" above "Müller 17.06.1971 12.11.2025": the labels stand over the dates in the same order.
        if line.dates.count >= 2, roles.allSatisfy({ $0 == nil }), let before, before.dates.isEmpty {
            let above = LabReportDates.labels(before.text)
            if above.count == line.dates.count { roles = above }
        }
        // Without any label: a lifetime lies between a birthday and a sheet, not between two sheets.
        if line.dates.count == 2, roles == [nil, nil], let first = line.dates[0].day, let second = line.dates[1].day, let a = Int(first.prefix(4)), let b = Int(second.prefix(4)), abs(a - b) >= 18 {
            births.insert(min(first, second))
            dates.append(.init(day: max(first, second), alternatives: [], role: .unknown, text: line.dates[a < b ? 1 : 0].text))
            return [.born, .born]
        }
        for (date, role) in zip(line.dates, roles) where role == .born { if let day = date.day { births.insert(day) } }
        if !Set(line.words.map(\.word)).isDisjoint(with: LabReportWords.sheetDate) { ownDates.formUnion(line.dates.compactMap(\.day)) }
        if roles.contains(where: { $0 != nil }) || line.dates.count == 1 || (line.hit?.key == nil && !Self.isHeader(line)) {
            // A date on a result's own line belongs to that result.
            if line.hit?.key != nil, roles == [nil] { return roles }
            for (date, role) in zip(line.dates, roles) where role != .born {
                dates.append(.init(day: date.day, alternatives: date.alternatives, role: role == .collected ? .collected : role == .reported ? .reported : .unknown, text: date.text))
            }
        }
        return roles
    }

    // MARK: - One line

    private func parts(_ items: [LabLexer.Item], behindAValue: Bool = false) -> Parts {
        var out = Parts()
        var ahead: LabReport.Flag?, aheadMinus = false
        // "CRP (mg/L) <0.5 <5.0": of two limits behind the unit the first is the result.
        let limits = items.filter { if case .limit(_, _, _, false) = $0.token { return true } else { return false } }
        let onlyLimits = limits.count == 2 && !items.contains { switch $0.token { case .number, .range: return true; default: return false } }
        for (index, item) in items.enumerated() {
            var numberNext = false
            if index + 1 < items.count, case .number = items[index + 1].token { numberNext = true }
            // "< 116 mg/dL 141" where the ranges stand first.
            if index + 2 < items.count, case .unit = items[index + 1].token, case .number = items[index + 2].token { numberNext = true }
            switch item.token {
            case .number(let value, let text):
                // "01" at the end of a line is the number of the laboratory, never a result.
                if !out.values.isEmpty || !out.ranges.isEmpty, text.count == 2, text.hasPrefix("0") { continue }
                out.values.append(Value(value: value, bound: nil, text: text, flag: ahead, minus: ahead != nil && aheadMinus)); ahead = nil
            case .limit(let bound, let value, let text, let worded):
                if !worded, !behindAValue, out.values.isEmpty, out.before == nil || onlyLimits, out.ranges.isEmpty, !(rangeLeads && numberNext) { out.values.append(Value(value: value, bound: bound, text: text)) }
                else {
                    // "Vitamin D less than 20 ng/mL (1,2)": a limit in words before any unit and value is a sentence.
                    if worded, out.values.isEmpty, out.before == nil, out.ranges.isEmpty { out.prose = true }
                    out.ranges.append(item.token)
                }
            case .range: out.ranges.append(item.token)
            case .unit(let ids, let text):
                if let last = out.values.indices.last {
                    if out.values[last].unit == nil { out.values[last].unit = (ids, text) }
                } else if out.before == nil || out.before!.ids == ["%"] { out.before = (ids, text) }
            case .flag(let flag, let minus):
                if let last = out.values.indices.last { if out.values[last].flag == nil { out.values[last].flag = flag; out.values[last].minus = minus } }
                else if flag == .marked || out.gap.isEmpty { ahead = flag; aheadMinus = minus }
            case .word(let word) where LabReportWords.reference.contains(word): break
            case .word, .broken:
                if out.values.isEmpty { out.gap.append(item.token) }
                else if out.values.last!.unit == nil, out.before == nil, out.ranges.isEmpty { out.prose = true }
                else if case .word(let word) = item.token, word.count > 1, word.first.map(LabReport.isHan) == false { out.tail += 1; if out.tail >= 4 { out.prose = true } }
            }
        }
        return out
    }

    private mutating func refuse(_ reason: LabReport.Reason, _ line: Line, key: String? = nil) {
        let text = line.shown ?? line.text
        guard unassigned.last?.line != text || unassigned.last?.reason != reason else { return }
        unassigned.append(.init(reason: reason, line: text, markerKey: key.map { $0 == "bun" ? "custom_urea" : $0 }))
    }

    private mutating func read(_ line: Line, urine: Bool, columns: [LabReport.SheetDate], rangeFirst: Bool?, earlier: Bool) {
        var line = line
        if let reason = line.refused {
            if line.hit?.key != nil { refuse(urine ? .specimen : reason, line, key: line.hit!.key) }
            return
        }
        // Two results beside each other: the second starts at its name, behind a finished first one.
        if columns.isEmpty, line.hit?.key != nil {
            var complete = false
            for (index, item) in line.items.enumerated() {
                if case .unit = item.token, line.items[..<index].contains(where: { if case .number = $0.token { return true }; if case .limit = $0.token { return true }; return false }) { complete = true }
                guard complete, case .word = item.token, let at = line.words.firstIndex(where: { $0.start == item.start }), let hit = Self.hit(line.words, from: at), hit.key != nil else { continue }
                let rest = line.items.filter { $0.start >= hit.end }
                let next = self.parts(rest)
                guard next.gap.isEmpty, next.values.contains(where: { $0.unit != nil }) else { continue }
                var second = line
                second.hit = hit; second.items = rest; second.text = String(Array(line.text)[min(item.start, line.text.count)...])
                line.items = Array(line.items[..<index]); line.text = String(Array(line.text)[..<min(item.start, line.text.count)]).trimmingCharacters(in: .whitespaces)
                read(line, urine: urine, columns: columns, rangeFirst: rangeFirst, earlier: earlier)
                read(second, urine: urine, columns: columns, rangeFirst: rangeFirst, earlier: earlier)
                return
            }
        }
        if line.hit?.key == "bp" { bloodPressure(line); return }
        if line.hit?.key == nil {
            // "Alfa-1 glicoproteina": a number tied to a name is part of it.
            let characters = line.characters
            line.items.removeAll { item in
                guard case .number = item.token, item.start > 1 else { return false }
                return characters[item.start - 1] == "-" && characters[item.start - 2].isLetter
            }
        }
        var parts = self.parts(line.items)
        let names = line.words.prefix { word in !line.items.contains { item in
            switch item.token { case .number, .limit, .range: return item.start <= word.start; case .unit: return line.hit != nil && item.start <= word.start; default: return false }
        } }.map(\.word)

        guard let hit = line.hit, let key = hit.key else {
            // A name nobody here knows: listed only when the line really is a result.
            // "糖类抗原125": a number written into a name.
            if parts.values.count == 2, let first = line.items.first(where: { if case .number = $0.token { return true } else { return false } }), first.start > 0, LabReport.isHan(line.characters[first.start - 1]) { parts.values.removeFirst() }
            let ratio = !Set(names).isDisjoint(with: LabReportWords.ratios) || names.last == "比"
            guard parts.values.count == 1 || (!columns.isEmpty && parts.values.count == columns.count) || ((earlier || line.earlierDay != nil) && parts.values.count == 2 && parts.values[1].unit == nil), !parts.prose, names.filter({ $0.first.map(LabReport.isHan) == false }).count <= 8, names.contains(where: { $0.contains(where: \.isLetter) }),
                  parts.values.contains { $0.unit != nil } || parts.before != nil || ((ratio || line.hit?.other == true) && (!parts.ranges.isEmpty || line.items.count == parts.gap.count + 1)) else { return }
            if urine || Self.isOtherSpecimen(names) { refuse(.specimen, line) }
            else { refuse(ratio || (line.hit?.other == true && line.hit?.vague == false) || Self.holdsAName(names) ? .kind : .unknown, line) }
            return
        }

        if !columns.isEmpty { parts = byColumn(line.items, columns.count, rangeFirst: rangeFirst) }
        let hasUnit = parts.before != nil || parts.values.contains { $0.unit != nil }
        if parts.values.isEmpty {
            // "Kalium hämolytisch (3,5 - 5,1)": the result is a word.
            if !parts.ranges.isEmpty, (1...2).contains(parts.gap.count), !parts.prose, !hasUnit, case .range? = line.items.last?.token { refuse(.value, line, key: key); return }
            if hasUnit, parts.gap.contains(where: { if case .broken = $0 { return true } else { return false } }) { refuse(.value, line, key: key) }
            return
        }
        guard !parts.prose else {
            // "Glucose 2 h after load 7.1 mmol/L": the number with the unit is about something else.
            if parts.values.count > 1, parts.values.last?.unit != nil { refuse(urine ? .specimen : .kind, line, key: key) }
            return
        }
        if urine || Self.isOtherSpecimen(names) { refuse(.specimen, line, key: key); return }
        if !Self.inCells.contains(key), !key.hasPrefix("custom_") || ["custom_magnesium", "custom_zinc"].contains(key), LabReportWords.wholeBlood.contains(where: { phrase in
            let all = line.words.map(\.word)
            return all.count >= phrase.count && (0...(all.count - phrase.count)).contains { Array(all[$0..<($0 + phrase.count)]) == phrase }
        }) { refuse(.kind, line, key: key); return }
        guard parts.gap.isEmpty else {
            // "(1,2)" behind words is a footnote; a sentence that starts with a name is not listed.
            if names.filter({ $0.first.map(LabReport.isHan) == false }).count <= 8 { refuse(.kind, line, key: key) }
            return
        }

        if !columns.isEmpty {
            guard parts.values.count == columns.count, !parts.hollow else { refuse(.several, line, key: key); return }
            let unit = parts.before
            for (value, column) in zip(parts.values, columns) {
                var one = value
                one.unit = unit
                place(one, hit, parts, line, day: column.day, fromColumn: true)
            }
            return
        }
        if let previousDay = line.earlierDay ?? previousDay, parts.values.count <= 2, parts.values.count == 1 || parts.values[1].unit == nil {
            // Text recognition drops empty cells, so a single value can be today's or the earlier one.
            let alone = parts.values.count == 1 && line.earlierDay == nil
            let taken = Set(dates.filter { $0.role == .collected }.compactMap(\.day)), unit = parts.values[0].unit ?? parts.before
            for (value, day) in zip(parts.values, [taken.count == 1 ? taken.first : nil, previousDay]) {
                var one = value
                one.unit = unit
                place(one, hit, parts, line, day: day, fromColumn: true, torn: alone)
            }
            return
        }
        // "Neutrophils 54.2 % 3.21 G/L (1.80 - 7.50)": the share and the count, the range belongs to what stands before it.
        if parts.values.count == 2, let first = parts.values[0].unit, let second = parts.values[1].unit, first.ids.contains("%"), !second.ids.contains("%"), LabUnits.specs[key + "_pct"] != nil, parts.gap.isEmpty {
            var share = parts
            share.ranges = []
            let ranges = line.items.filter { if case .range = $0.token { return true }; if case .limit = $0.token { return true }; return false }
            let end = line.items.last { if case .number(_, let text) = $0.token { return text == parts.values[1].text }; return false }?.start ?? 0
            if ranges.allSatisfy({ $0.start > end }) {
                place(parts.values[0], hit, share, line, day: line.day, fromColumn: false)
                place(parts.values[1], hit, parts, line, day: line.day, fromColumn: false)
                return
            }
        }
        var value = parts.values[0]
        if parts.values.count > 1 {
            // One result in two units, or the column of an earlier visit behind it.
            let same = parts.values.allSatisfy { $0.unit != nil } && {
                let stored = parts.values.compactMap { Self.stored(key, $0)?.value }
                return stored.count == parts.values.count && stored.allSatisfy { abs($0 - stored[0]) <= 0.02 * abs(stored[0]) }
            }()
            guard same || (earlier && parts.values[0].unit != nil && parts.values.dropFirst().allSatisfy { $0.unit == nil }) else { refuse(.several, line, key: key); return }
        }
        if value.unit == nil { value.unit = parts.before }
        place(value, hit, parts, line, day: line.day, fromColumn: false)
    }

    /// Values under dates: everything but the reference range, which stands before or behind them.
    private func byColumn(_ items: [LabLexer.Item], _ count: Int, rangeFirst: Bool?) -> Parts {
        var out = self.parts(items)
        if out.before == nil { out.before = out.values.compactMap(\.unit).first }
        out.values = []; out.ranges = out.ranges.filter { if case .range = $0 { return true } else { return false } }
        var all: [(value: Value, token: LabToken)] = []
        for item in items {
            switch item.token {
            case .number(let value, let text): all.append((Value(value: value, bound: nil, text: text), item.token))
            case .limit(let bound, let value, let text, let worded):
                if worded { out.ranges.append(item.token) } else { all.append((Value(value: value, bound: bound, text: text), item.token)) }
            case .flag(let flag, let minus): if !all.isEmpty { all[all.count - 1].value.flag = flag; all[all.count - 1].value.minus = minus }
            default: break
            }
        }
        if all.count == count + 1, out.ranges.isEmpty {
            if rangeFirst != false, all[0].value.bound != nil { out.ranges = [all.removeFirst().token] }
            else if rangeFirst != true, all[count].value.bound != nil { out.ranges = [all.removeLast().token] }
        }
        if all.count == count, count > 1, out.ranges.isEmpty, all.filter({ $0.value.bound != nil }).count == 1 {
            out.hollow = (rangeFirst != false && all[0].value.bound != nil) || (rangeFirst != true && all[count - 1].value.bound != nil)
        }
        out.values = all.map(\.value)
        return out
    }

    /// The marker a value belongs to and its value in the stored unit.
    private static func stored(_ name: String, _ value: Value) -> (key: String, id: String, value: Double)? {
        let ids = value.unit?.ids ?? []
        if name == "custom_inr", value.unit == nil { return (name, "", value.value) }
        // Cells per microlitre are whole numbers: "3.400 /µl" are thousands whatever the rest of the sheet writes.
        let cells = value.text.range(of: #"^\d{1,3}[.,]\d{3}$"#, options: .regularExpression) != nil && value.value < 1000
        for id in ids {
            var key = name, value = value
            if id == "/ul", cells { value.value *= 1000 }
            if id == "%", LabUnits.specs[name + "_pct"] != nil { key += "_pct" }
            if name == "bun" {
                // Urea nitrogen: 28.01 g of nitrogen in a mole of urea; in mmol/L both are the same number.
                key = "custom_urea"
                if id == "mg/dl" { return (key, id, value.value / 2.801) }
                if id != "mmol/l" { continue }
            }
            if let result = LabUnits.canonical(key, value.value, from: id) { return (key, id, result) }
        }
        return nil
    }

    private mutating func place(_ value: Value, _ hit: Hit, _ parts: Parts, _ line: Line, day: String?, fromColumn: Bool, torn: Bool = false) {
        guard let name = hit.key else { return }
        guard let (key, id, amount) = Self.stored(name, value), let definition = MarkerCatalog.definition(for: key), let spec = LabUnits.specs[key] else {
            // "Bilirubina diretta/totale 0,21": two names and no unit are a ratio.
            let isRatio = value.unit == nil && line.characters[..<(line.items.first?.start ?? 0)].contains("/")
            refuse(isRatio ? .kind : .unit, line, key: name); return
        }
        guard spec.plausible.contains(amount) else { refuse(.value, line, key: key); return }
        var doubts: [LabReport.Doubt] = []
        if hit.vague, !(key == "fasting_glucose" && hit.fasting) { doubts.append(key == "fasting_glucose" ? .fasting : .name) }
        if line.weak, !doubts.contains(.name) { doubts.append(.name) }
        if torn || line.torn { doubts.append(.columns) }
        let converted = id != spec.canonical && amount != value.value
        var reference: String?, flag = value.flag
        let texts = parts.ranges.map(Self.text)
        if texts.isEmpty, line.lost { doubts.append(.range) }
        if Set(texts).count > 1 { doubts.append(.range) } else if let text = texts.first {
            reference = converted && value.unit != nil ? text + " " + value.unit!.text : text
            // The flag against the printed range, both in the printed unit.
            var low: Double?, high: Double?
            switch parts.ranges[0] {
            case .range(let a, let b, _): (low, high) = (a, b)
            case .limit(.below, let limit, _, _): high = limit
            case .limit(.above, let limit, _, _): low = limit
            default: break
            }
            let isHigh = high.map { value.value > $0 } ?? false, isLow = low.map { value.value < $0 } ?? false
            if value.bound == nil, (flag == .high && !isHigh) || (flag == .low && !isLow) {
                // A lone "-" is also how a laboratory prints "nothing to remark".
                if value.minus { flag = nil } else { doubts.append(.flag) }
            }
        } else if value.minus { flag = nil }
        findings.append(.init(markerKey: key, category: definition.category, value: amount, unit: definition.canonicalUnit, bound: value.bound, printedValue: value.text,
                              printedUnit: value.unit?.text ?? "", converted: converted, referenceText: reference, flag: flag, day: day, doubts: doubts, line: line.shown ?? line.text))
    }

    private static func text(_ token: LabToken) -> String {
        switch token { case .range(_, _, let text), .limit(_, _, let text, _): return text; default: return "" }
    }

    private mutating func bloodPressure(_ line: Line) {
        let text = String(line.characters)
        guard let match = text.range(of: #"\d{2,3}\s*/\s*\d{2,3}"#, options: .regularExpression),
              let pair = LabMarkerCsvImport.bloodPressurePair(String(text[match]).filter { !$0.isWhitespace }), (60...280).contains(pair.systolic), (30...180).contains(pair.diastolic),
              pair.systolic > pair.diastolic else { return }
        for (key, value) in [("bp_systolic", pair.systolic), ("bp_diastolic", pair.diastolic)] {
            findings.append(.init(markerKey: key, category: .bloodPressure, value: value, unit: "mmHg", bound: nil, printedValue: String(text[match]), printedUnit: "mmHg", converted: false,
                                  referenceText: nil, flag: nil, day: line.day, doubts: [], line: line.text))
        }
    }

    // MARK: - Torn columns

    /// First all names, then all values, all units and perhaps all ranges. Paired by order only when the counts agree and every
    /// single pair makes sense; otherwise none of them is.
    private mutating func torn(_ names: [Line], _ data: [Line], urine: Bool) {
        var values: [Value] = [], units: [(ids: [String], text: String)] = [], ranges: [LabToken] = []
        for item in data.flatMap(\.items) {
            switch item.token {
            case .number(let value, let text): values.append(Value(value: value, bound: nil, text: text))
            case .limit(let bound, let value, let text, let worded):
                if !worded, units.isEmpty, ranges.isEmpty, values.count < names.count { values.append(Value(value: value, bound: bound, text: text)) } else { ranges.append(item.token) }
            case .range: ranges.append(item.token)
            case .unit(let ids, let text): units.append((ids, text))
            default: break
            }
        }
        let before = findings.count, left = unassigned.count
        if values.count == names.count, units.count == names.count, ranges.isEmpty || ranges.count == names.count, !urine {
            for index in names.indices {
                var value = values[index], parts = Parts()
                value.unit = units[index]
                if !ranges.isEmpty { parts.ranges = [ranges[index]] }
                var line = names[index]
                line.text = ([line.text, value.text, units[index].text] + parts.ranges.map(Self.text)).joined(separator: " ")
                place(value, line.hit!, parts, line, day: nil, fromColumn: false, torn: true)
            }
            if findings.count == before + names.count { return }
        }
        findings.removeSubrange(before...); unassigned.removeSubrange(left...)
        for name in names { refuse(urine ? .specimen : .columns, name, key: name.hit?.key) }
    }

    // MARK: - The answer

    private func finished() -> LabReport.Answer {
        var kept: [LabReport.Finding] = [], left = unassigned
        var groups: [String: [LabReport.Finding]] = [:], order: [String] = []
        for finding in findings {
            let id = finding.markerKey + "\u{1}" + (finding.day ?? "")
            if groups[id] == nil { order.append(id) }
            groups[id, default: []].append(finding)
        }
        for id in order {
            let group = groups[id]!
            // The same value twice (two pages, two units) is one reading.
            if group.allSatisfy({ $0.bound == group[0].bound && abs($0.value - group[0].value) <= 0.02 * abs(group[0].value) }) {
                kept.append(group.first { $0.referenceText != nil } ?? group[0])
            } else { left += group.map { .init(reason: .twice, line: $0.line, markerKey: $0.markerKey) } }
        }
        // Where most lines hold two results that no header tells apart, a line with one of them holds either.
        let double = Set(left.filter { $0.reason == .several }.compactMap(\.markerKey)).count
        if double >= 3, double * 2 >= kept.count {
            for index in kept.indices where kept[index].day == nil && !kept[index].doubts.contains(.columns) { kept[index].doubts.append(.columns) }
        }
        var seen: [LabReport.SheetDate] = []
        // A single old date beside a name is a birthday, unless the sheet calls it its date.
        let year = Calendar(identifier: .gregorian).component(.year, from: now)
        func isBirthday(_ date: LabReport.SheetDate) -> Bool {
            guard date.role == .unknown, let day = date.day else { return false }
            let newest = dates.filter { $0.day != nil && $0.day! > day }.compactMap { $0.day.flatMap { Int($0.prefix(4)) } }.max()
            return births.contains(day) || (!ownDates.contains(day) && (newest ?? year) - (Int(day.prefix(4)) ?? year) >= 18)
        }
        for date in dates where !(date.day == nil && date.alternatives.isEmpty) && !isBirthday(date) && !seen.contains(where: { $0.day == date.day && $0.role == date.role && $0.alternatives == date.alternatives }) { seen.append(date) }
        left += endless.map { .init(reason: .several, line: $0, markerKey: nil) }
        let names = ["pt": "pt-PT", "zh": "zh"]
        return .init(findings: kept, unassigned: left, dates: seen, language: language.map { names[$0] ?? $0 }, textTooLarge: false, severalPeople: births.count > 1)
    }
}
