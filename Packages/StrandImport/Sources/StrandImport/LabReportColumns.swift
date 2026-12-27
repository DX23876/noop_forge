import Foundation

/// The columns of a sheet, brought into one order before its lines are read.
///
/// A table says itself what its columns are: with header words ("Test, Unit, Previous, Result, Low, High"), or by what every
/// row repeats at the same place. Rows are turned into "name value flag unit range", the order `LabReportReading` reads, and
/// keep their original line for showing. Where a number could belong to two columns the row is handed back instead of read.
struct LabReportColumns {
    enum Kind: Hashable { case name, value, unit, range, low, high, flag, previous, other, code, index, day }

    struct Row {
        /// What is read.
        var text: String
        /// The line as printed, when `text` is an arranged one.
        var shown: String?
        /// Names and values stood in separate columns.
        var torn = false
        /// A range was printed that could not be told apart.
        var lost = false
        /// Not to be read: more than one number could be the result, or torn columns do not fit together.
        var refused: LabReport.Reason?
    }

    struct Column { var kinds: [Kind]; var date: String?
        var kind: Kind { kinds[0] }
        var isNumber: Bool { [.value, .previous, .low, .high, .day].contains(kind) }
    }

    let lexer: LabLexer, calendar: LabReportDates
    private var out: [Row] = []

    static func arranged(_ texts: [String], lexer: LabLexer, calendar: LabReportDates) -> [Row] {
        var columns = LabReportColumns(lexer: lexer, calendar: calendar)
        columns.run(texts)
        return columns.out
    }

    private init(lexer: LabLexer, calendar: LabReportDates) { self.lexer = lexer; self.calendar = calendar }

    // MARK: - Header words

    /// The columns a piece of a header names, nil when it holds more than header words.
    private func kinds(_ text: String) -> (columns: [Column], strange: Int, known: Int)? {
        let dates = calendar.find(text)
        var characters = Array(text)
        for date in dates { for k in date.start..<min(date.end, characters.count) { characters[k] = " " } }
        let words = LabReport.words(String(characters))
        var found: [(start: Int, column: Column)] = dates.map { ($0.start, Column(kinds: [.day], date: $0.text)) }
        var i = 0, strange = 0, known = 0
        scan: while i < words.count {
            for count in stride(from: min(LabReportWords.headers.longest, words.count - i), through: 1, by: -1) {
                guard let kind = LabReportWords.headers.kinds[words[i..<(i + count)].map(\.word)] else { continue }
                if let last = found.last, last.column.kind == kind, last.column.date == nil, [.range, .name, .unit, .value].contains(kind) {} else { found.append((words[i].start, Column(kinds: [kind]))) }
                known += count; i += count
                continue scan
            }
            if words[i].word.contains(where: \.isNumber) { return nil }
            strange += 1; i += 1
        }
        guard !found.isEmpty else { return nil }
        // "Result 12.03.2026" is one column.
        var columns: [Column] = []
        for (_, column) in found.sorted(by: { $0.start < $1.start }) {
            if let last = columns.last {
                if column.kind == .day, [.value, .previous].contains(last.kind), last.date == nil { columns[columns.count - 1].date = column.date; continue }
                if [.value, .previous].contains(column.kind), last.kind == .day { columns[columns.count - 1] = Column(kinds: column.kinds, date: last.date); continue }
            }
            columns.append(column)
        }
        return (columns, strange, known)
    }

    /// The cells of a line, where the text still shows them.
    private static func cells(_ text: String) -> [String]? {
        var parts: [String]
        if text.contains("|") {
            parts = text.components(separatedBy: "|")
            if parts.first?.allSatisfy(\.isWhitespace) == true, text.hasPrefix("|") { parts.removeFirst() }
            if parts.last?.allSatisfy(\.isWhitespace) == true, text.hasSuffix("|") { parts.removeLast() }
        } else if text.contains("\t") { parts = text.components(separatedBy: "\t") }
        else {
            parts = text.replacingOccurrences(of: #" {2,}"#, with: "\u{1}", options: .regularExpression).components(separatedBy: "\u{1}")
        }
        return parts.count > 1 ? parts.map { $0.trimmingCharacters(in: .whitespaces) } : nil
    }

    private func header(_ text: String) -> [Column]? {
        guard text.count <= 200 else { return nil }
        if let cells = Self.cells(text), cells.count >= 3 {
            let read = cells.map { cell -> [Column]? in
                if cell.isEmpty { return [] }
                guard var found = kinds(cell) else { return nil }
                // "Ref. low" is the lower end of the range.
                if found.columns.count == 2, found.columns[0].kind == .range, [.low, .high].contains(found.columns[1].kind) { found.columns.removeFirst() }
                return found.strange <= found.known + (found.columns.contains { $0.kind == .day } ? 1 : 0) ? found.columns : nil
            }
            let known = read.compactMap { $0 }.filter { !$0.isEmpty }
            // Words nobody knows are a column of something else.
            if known.count >= 2, known.count * 2 >= cells.count, !cells.contains(where: { cell in cell.contains(where: \.isNumber) && calendar.find(cell).isEmpty && kinds(cell) == nil }) {
                var columns: [Column] = []
                for (index, cell) in read.enumerated() {
                    if let cell, !cell.isEmpty { columns.append(cell.count == 1 ? cell[0] : Column(kinds: cell.map(\.kind), date: cell.compactMap(\.date).first)) }
                    else { columns.append(Column(kinds: [index == 0 && !known.contains { $0.contains { $0.kind == .name } } ? .name : .other])) }
                }
                if let done = Self.complete(columns) { return done }
            }
        }
        guard let found = kinds(text), found.strange * 2 <= found.known, found.columns.count >= 3 || (found.columns.count == 2 && found.columns[0].kind == .name) else { return nil }
        return Self.complete(found.columns)
    }

    /// A header is one only with a column of results; the names often stand under an empty one.
    private static func complete(_ columns: [Column]) -> [Column]? {
        var columns = columns
        // "Result (Unit)" is one column, "Previous (12.03.2025)" too.
        guard columns.contains(where: { $0.kind == .value || $0.kind == .day }) else { return nil }
        guard columns.contains(where: { [.unit, .range, .name, .flag].contains($0.kind) || $0.kinds.contains(.unit) }) else { return nil }
        if !columns.contains(where: { $0.kind == .name }) { columns.insert(Column(kinds: [.name]), at: columns.prefix { [.code, .index].contains($0.kind) }.count) }
        // "Ref. low   high": the word for the range stands over its two ends.
        if let low = columns.firstIndex(where: { $0.kind == .low }), low > 0, columns[low - 1].kind == .range, columns.contains(where: { $0.kind == .high }) { columns.remove(at: low - 1) }
        // "Result ... 25-08-2025": a dated column behind today's result holds the earlier one.
        let days = columns.indices.filter { columns[$0].kind == .day }
        if days.count == 1, let value = columns.firstIndex(where: { $0.kind == .value }), columns[value].date == nil, value < days[0], !columns.contains(where: { $0.kind == .previous }) {
            columns[days[0]] = Column(kinds: [.previous], date: columns[days[0]].date)
        }
        // Two tables side by side are not one.
        for kind in [Kind.name, .value, .low, .high] where columns.filter({ $0.kind == kind }).count > 1 { return nil }
        // Dates without the word "result" are results; with it, the value column holds one of them.
        if columns.contains(where: { $0.kind == .day }), columns.contains(where: { $0.kind == .value && $0.date == nil }) { return nil }
        return columns
    }

    // MARK: - The sheet

    private mutating func run(_ texts: [String]) {
        var columns: [Column]?, isPlain = false, i = 0
        while i < texts.count {
            if let (found, used) = tornHeader(texts, i) {
                // The header stands cell by cell; what follows does too, or in lines.
                let next = i + used
                if next < texts.count, let taken = tornTable(texts, next, found, header: Array(texts[i..<next])) { i = taken; columns = nil; continue }
                for text in texts[i..<next] { out.append(Row(text: text)) }
                emitDates(found); columns = found; isPlain = false; i = next
                continue
            }
            if let next = tornColumns(texts, i) { i = next; columns = nil; continue }
            if var found = header(texts[i]) {
                if Self.isPlain(found, texts[i]) { columns = found.contains { $0.kind == .previous } ? found : nil; isPlain = true; out.append(Row(text: texts[i])); i += 1; continue }
                var used = 1
                // The dates of the columns may stand on the line below.
                let numbers = found.indices.filter { [.value, .previous].contains(found[$0].kind) && found[$0].date == nil }
                if i + 1 < texts.count, !numbers.isEmpty {
                    let dates = calendar.find(texts[i + 1])
                    if dates.count == numbers.count, LabReport.words(texts[i + 1]).filter({ word in !dates.contains { word.start >= $0.start && word.end <= $0.end } }).allSatisfy({ !$0.word.contains(where: \.isLetter) }) {
                        for (index, date) in zip(numbers, dates) { found[index].date = date.text }
                        used = 2
                    }
                }
                let dated = found.filter { [.value, .previous, .day].contains($0.kind) && $0.date != nil }.count
                if dated < 2 { for text in texts[i..<(i + used)] { out.append(Row(text: text)) } }
                emitDates(found); columns = found; isPlain = false; i += used
                continue
            }
            guard let table = columns else { out.append(Row(text: texts[i])); i += 1; continue }
            // "HDL-" above "Cholesterin 49 mg/dl" is put together by the reader.
            let isTorn = i > 0 && (texts[i - 1].hasSuffix("-") || texts[i].hasPrefix("(")) && !elements(texts[i - 1]).contains { $0.piece == .number }
            var read = isTorn ? [Row(text: texts[i])] : row(texts[i], table)
            // Of a plain table only what is certainly no result of today is taken out.
            if isPlain, !isTorn { read = [Row(text: texts[i], refused: read[0].refused)] }
            out += read; i += 1
        }
        withoutHeader()
    }

    /// Name, value, unit, range, perhaps a flag and the earlier result behind them: the order the lines are read in anyway, so
    /// they are left as they are.
    private static func isPlain(_ columns: [Column], _ text: String) -> Bool {
        let order: [Kind] = [.name, .value, .unit, .range, .previous]
        let kinds = columns.map(\.kind).filter { $0 != .flag }
        let places = kinds.compactMap(order.firstIndex(of:))
        if kinds.contains(.previous), Set(LabReport.words(text).map(\.word)).isDisjoint(with: LabReportWords.previous) { return false }
        return places.count == kinds.count && zip(places, places.dropFirst()).allSatisfy { $0 < $1 } && columns[0].kind == .name && !columns.contains { $0.date != nil }
    }

    /// Two or more dated columns: their days in the order the arranged rows have them.
    private mutating func emitDates(_ columns: [Column]) {
        let dated = Self.dated(columns)
        if !dated.isEmpty { out.append(Row(text: dated.map { columns[$0].date! }.joined(separator: "   "))) }
        else if let previous = columns.first(where: { $0.kind == .previous && $0.date != nil }) { out.append(Row(text: LabReportWords.previousHeading + " " + previous.date!)) }
    }

    private static func dated(_ columns: [Column]) -> [Int] {
        let all = columns.indices.filter { [.value, .previous, .day].contains(columns[$0].kind) }
        let with = all.filter { columns[$0].date != nil }
        return with.count >= 2 && with.count == all.count ? with : []
    }

    // MARK: - Rows under a header

    private enum Piece: Equatable { case name, number, limit, range, unit, flag, word, none }
    private struct Element { var piece: Piece; var text: String; var end: Int = 0; var start: Int = 0 }

    private func elements(_ text: String, from: Int = 0) -> [Element] {
        let characters = Array(text)
        return lexer.items(characters, from: from).map { item in
            let piece: Piece
            switch item.token {
            case .number: piece = .number
            case .limit(_, _, _, let worded): piece = worded ? .range : .limit
            case .range: piece = .range
            case .unit: piece = .unit
            case .flag: piece = .flag
            case .word, .broken: piece = .word
            }
            let text = String(characters[item.start..<item.end])
            // "---" is a cell with nothing in it.
            return Element(piece: text.count > 1 && text.allSatisfy { "-–—".contains($0) } ? .none : piece, text: text, end: item.end, start: item.start)
        }
    }

    /// Where the marker's name stands, when words before it can only be a code, a number or another column.
    private static func name(_ text: String) -> (start: Int, end: Int)? {
        let words = LabReport.words(text)
        for index in words.indices {
            guard let hit = LabReportReading.hit(words, from: index), hit.key != nil || hit.other else { continue }
            return (words[index].start, hit.end)
        }
        return nil
    }

    /// An arranged row; several results under dates with an empty cell among them stand one below the other.
    private static func rows(_ text: String, shown: String, torn: Bool = false, lost: Bool = false, refused: LabReport.Reason?) -> [Row] {
        text.components(separatedBy: "\n").map { Row(text: $0, shown: shown, torn: torn, lost: lost, refused: refused) }
    }

    private func row(_ text: String, _ columns: [Column]) -> [Row] {
        // The number of the test in a last column ("718-7") is nothing to read.
        var text = text, columns = columns
        let printed = text
        if columns.last?.kind == .code, columns.count > 3 {
            columns.removeLast()
            if let end = text.range(of: #"[\s|]+[A-Za-z]{0,5}\d[\w.]*(-\d)?[\s|]*$"#, options: .regularExpression) { text = String(text[..<end.lowerBound]) }
        }
        let plain = Row(text: text)
        if let cells = Self.cells(text), cells.count == columns.count, let done = byCell(cells, columns) { return done.text.isEmpty ? [plain] : Self.rows(done.text, shown: printed, refused: done.refused) }
        guard let done = byOrder(text, columns) else { return [plain] }
        return done.text.isEmpty ? [plain] : Self.rows(done.text, shown: printed, torn: done.unsure, lost: done.lost, refused: done.refused)
    }

    /// Every cell under its header.
    private func byCell(_ cells: [String], _ columns: [Column]) -> (text: String, refused: LabReport.Reason?)? {
        var slots: [Int: String] = [:]
        for (index, column) in columns.enumerated() {
            let cell = cells[index], parts = elements(cell)
            guard !cell.isEmpty, !cell.allSatisfy({ "-–—./".contains($0) }) else { continue }
            func only(_ pieces: Set<Piece>) -> Bool { parts.allSatisfy { pieces.contains($0.piece) } }
            let numbers = parts.filter { $0.piece == .number || $0.piece == .limit }.count
            switch column.kind {
            case .value, .previous, .day:
                if numbers > 1 || parts.contains(where: { $0.piece == .range }) { return nil }
            case .low, .high: if numbers != 1 || !only([.number, .limit, .unit]) { return nil }
            case .unit: if numbers > 0 || !parts.contains(where: { $0.piece == .unit }) && !parts.allSatisfy({ $0.piece == .word }) { return nil }
            case .range: if !column.kinds.contains(.unit), parts.contains(where: { $0.piece == .unit }) && !parts.contains(where: { [.range, .limit, .number].contains($0.piece) }) { return nil }
            case .name: if !cell.contains(where: \.isLetter) { return nil }
            case .flag: if numbers > 0 { return nil }
            default: break
            }
            slots[index] = cell
        }
        return arranged(slots, columns)
    }

    /// The columns by order alone: every way to lay the pieces of a line over the header, and only what all of them agree on.
    private func byOrder(_ text: String, _ columns: [Column]) -> (text: String, refused: LabReport.Reason?, unsure: Bool, lost: Bool)? {
        let characters = Array(text)
        var pieces: [Element] = []
        let lead = columns.prefix { [.code, .index].contains($0.kind) }.count
        var from = 0
        if let name = Self.name(text) {
            // In front of the name stand the columns in front of it, a code possibly of several signs.
            let before = columns.prefix { $0.kind != .name }
            if before.allSatisfy({ [.code, .index].contains($0.kind) }) {
                pieces = [Element(piece: .name, text: String(characters[name.start..<name.end]))]
            } else {
                pieces = elements(String(characters[..<name.start])) + [Element(piece: .name, text: String(characters[name.start..<name.end]))]
            }
            from = name.end
            // "Neutrophils %   71.0 %": the first sign belongs to the name.
            let behind = elements(text, from: from)
            if behind.count >= 2, behind[0].text == "%", [.number, .limit, .flag].contains(behind[1].piece) { pieces[pieces.count - 1].text += " %"; from = behind[0].end }
        } else {
            // An unknown name: everything up to the first piece that is no word.
            var start = 0
            for _ in 0..<lead { while start < characters.count, !characters[start].isWhitespace, characters[start] != "|" { start += 1 }; while start < characters.count, characters[start].isWhitespace || characters[start] == "|" { start += 1 } }
            guard columns.prefix(while: { $0.kind != .name }).count == lead, start < characters.count else { return nil }
            let parts = elements(text, from: start)
            guard let first = parts.first, first.piece == .word || first.piece == .unit, let end = parts.first(where: { $0.piece != .word && $0.start > first.start }) else { return nil }
            pieces = [Element(piece: .name, text: String(characters[start..<end.start]).trimmingCharacters(in: .whitespaces))]
            from = end.start
        }
        pieces += elements(text, from: from)
        return align(pieces, columns)
    }

    /// Lays pieces over columns in their order; what not all of the fullest ways agree on is left out, or refused if it is a result.
    /// `unsure` when the only result could be the earlier one.
    private func align(_ pieces: [Element], _ columns: [Column]) -> (text: String, refused: LabReport.Reason?, unsure: Bool, lost: Bool)? {
        guard pieces.count <= 16, pieces.contains(where: { $0.piece == .number || $0.piece == .limit }) else { return nil }

        var best = 0, found: [[Int: [Int]]] = [], most = 0, withoutResult: [[Int: [Int]]] = []
        func fits(_ piece: Element, _ column: Column, _ held: [Int]) -> Bool {
            let numbers = held.contains { [.number, .limit].contains(pieces[$0].piece) }
            if piece.piece == .none { return held.isEmpty && column.kind != .name }
            if held.contains(where: { pieces[$0].piece == .none }) { return false }
            switch column.kind {
            case .name: return piece.piece == .name || (piece.piece == .word && !held.isEmpty && columns.contains { $0.kind == .other } == false)
            case .value, .previous, .day:
                switch piece.piece {
                case .number, .limit: return !numbers
                case .flag: return true
                case .unit: return numbers && (column.kinds.contains(.unit) || !columns.contains { $0.kind == .unit })
                default: return false
                }
            case .low, .high: return (piece.piece == .number || piece.piece == .limit) && held.isEmpty
            case .unit: return piece.piece == .unit && held.isEmpty
            case .range: return [.range, .limit].contains(piece.piece) || (!held.isEmpty && [.word, .unit].contains(piece.piece))
            case .flag: return piece.piece == .flag && held.isEmpty
            case .other, .code: return piece.piece == .word || (piece.piece == .number && !held.isEmpty)
            case .index: return piece.piece == .number && held.isEmpty
            }
        }
        var steps = 0
        func lay(_ index: Int, _ column: Int, _ laid: [Int: [Int]]) {
            steps += 1
            guard steps < 20_000 else { return }
            if index == pieces.count {
                if laid.count > most { most = laid.count; withoutResult = [] }
                if laid.count == most, !laid.contains(where: { columns[$0.key].kind == .value }) { withoutResult.append(laid) }
                // A flag with a column of its own belongs there.
                // A limit is a range rather than an earlier result.
                let limits = laid.contains { columns[$0.key].kind == .previous && $0.value.contains { pieces[$0].piece == .limit } }
                let score = laid.count * 4 + (laid.contains { columns[$0.key].kind == .value } ? 2 : 0) - (limits ? 1 : 0)
                if score > best { best = score; found = [laid] } else if score == best { found.append(laid) }
                return
            }
            for next in column..<columns.count where fits(pieces[index], columns[next], laid[next] ?? []) {
                var more = laid
                more[next, default: []].append(index)
                lay(index + 1, next, more)
            }
        }
        lay(0, 0, [:])
        guard steps < 20_000, !found.isEmpty else { return nil }
        var slots: [Int: String] = [:], unsure = false, lost = false
        func number(_ held: [Int]?) -> [Int] { (held ?? []).filter { [.number, .limit].contains(pieces[$0].piece) } }
        for (index, column) in columns.enumerated() {
            let ways = Set(found.map { column.isNumber ? number($0[index]) : $0[index] ?? [] })
            if ways.count > 1 {
                // The end of a range nobody can tell apart is left out, a result is not.
                if [.value, .previous, .day].contains(column.kind) { unsure = true }
                else if [.range, .low, .high].contains(column.kind) { lost = true }
                continue
            }
            let held = (found[0][index] ?? []).filter { pieces[$0].piece != .none }
            guard !held.isEmpty else { continue }
            slots[index] = held.map { pieces[$0].text }.joined(separator: " ")
        }
        guard var done = arranged(slots, columns) else { return nil }
        // "15 150" under "Result Low High" may be the two ends of the range, a single number the earlier result.
        let hasResult = columns.contains { $0.kind == .value } && slots.keys.contains { columns[$0].kind == .value }
        if hasResult, withoutResult.contains(where: { laid in !laid.contains { columns[$0.key].kind == .previous } }) { unsure = true }
        if unsure { done.refused = .several }
        return (done.text, done.refused, hasResult && !withoutResult.isEmpty, lost)
    }

    /// "name value flag unit range" from the cells of a row; for several dated columns "name unit value value range".
    private func arranged(_ slots: [Int: String], _ columns: [Column]) -> (text: String, refused: LabReport.Reason?)? {
        func slot(_ kind: Kind) -> String? { columns.firstIndex { $0.kind == kind }.flatMap { slots[$0] } }
        guard let name = slot(.name) else { return nil }
        var range = slot(.range)
        // In brackets, so that a "-" for low in front of it never becomes part of it.
        let low = slot(.low).flatMap(Self.bare), high = slot(.high).flatMap(Self.bare)
        // A limit with its own sign is the whole range, whatever its column seemed to be called.
        let signed = [slot(.low), slot(.high)].compactMap { $0 }.filter { $0.contains { "<>≤≥".contains($0) } }
        if range == nil, signed.count == 1, slot(.low) == nil || slot(.high) == nil { range = signed[0] }
        if range == nil {
            if let low, let high { range = low + " - " + high } else if let high { range = "≤ " + high } else if let low { range = "≥ " + low }
        }
        if let text = range, !text.contains(where: { "()[]".contains($0) }) { range = "[" + text + "]" }
        let unit = slot(.unit), dated = Self.dated(columns)
        if !dated.isEmpty {
            let values = dated.map { slots[$0] }
            if values.allSatisfy({ $0 != nil }) { return Self.joined([name, unit ?? ""] + values.map { $0! } + [range ?? ""]) }
            let one = dated.filter { slots[$0] != nil }
            guard !one.isEmpty else { return nil }
            return (one.map { Self.joined([name, slots[$0]!, unit ?? "", range ?? "", "(" + columns[$0].date! + ")"]).text }.joined(separator: "\n"), nil)
        }
        guard let value = slot(.value) else {
            // Only an earlier result: nothing was measured this time.
            guard let old = slot(.previous) ?? slot(.day) else { return ("", nil) }
            return Self.joined([name, old, unit ?? ""], .several)
        }
        var cells = [name, value, unit ?? "", slot(.flag) ?? "", range ?? ""]
        if let index = columns.firstIndex(where: { $0.kind == .previous }), columns[index].date != nil, let previous = slots[index] { cells.append(previous) }
        return Self.joined(cells)
    }

    private static func joined(_ cells: [String], _ refused: LabReport.Reason? = nil) -> (text: String, refused: LabReport.Reason?) {
        (cells.filter { !$0.isEmpty }.joined(separator: "  "), refused)
    }

    /// "<12" in a column of limits is the limit.
    private static func bare(_ text: String) -> String? {
        let number = text.trimmingCharacters(in: CharacterSet(charactersIn: "<>≤≥= "))
        return number.isEmpty ? nil : number
    }

    // MARK: - Torn tables

    /// One header word per line, three lines or more: the columns, and how many lines they took.
    private func tornHeader(_ texts: [String], _ i: Int) -> (columns: [Column], used: Int)? {
        var columns: [Column] = [], k = i, lines = 0
        while k < texts.count, k - i < 14, texts[k].count <= 48, let found = kinds(texts[k]), found.strange == 0, found.columns.count <= 2 {
            for column in found.columns {
                if let last = columns.last, last.kind == column.kind, last.date == nil, column.date == nil { continue }
                if let last = columns.last, column.kind == .day, [.value, .previous].contains(last.kind), last.date == nil { columns[columns.count - 1].date = column.date; continue }
                columns.append(column)
            }
            k += 1; lines += 1
        }
        guard lines >= 3, Set(columns.map(\.kind)).subtracting([.day]).count >= 2, let done = Self.complete(columns) else { return nil }
        return (done, lines)
    }

    /// Whether a line can stand in a column as one cell.
    private func fits(cell: String, _ column: Column) -> Bool {
        let parts = elements(cell), numbers = parts.filter { $0.piece == .number || $0.piece == .limit }.count
        guard let first = parts.first else { return false }
        func only(_ pieces: Set<Piece>) -> Bool { parts.allSatisfy { pieces.contains($0.piece) } }
        switch column.kind {
        case .name: return Self.name(cell)?.start == 0 || (first.piece == .word && first.start == 0 && numbers == 0 && cell.count >= 2)
        case .value, .previous, .day: return numbers == 1 && only([.number, .limit, .flag, .unit])
        case .low, .high: return numbers == 1 && only([.number, .limit])
        case .unit: return only([.unit])
        case .range: return only([.range, .limit, .word, .unit]) && parts.contains { $0.piece == .range || $0.piece == .limit }
        case .flag: return only([.flag])
        case .index: return numbers == 1 && parts.count == 1 && first.piece == .number
        case .code: return cell.count <= 12 && !cell.contains(" ") && first.piece != .flag
        case .other: return only([.word]) || LabReportWords.methods.contains(LabReport.words(cell).map(\.word)) || LabReportWords.materials.contains(LabReport.words(cell).map(\.word))
        }
    }

    private static func isHeading(_ cell: String) -> Bool {
        let words = LabReport.words(cell).map(\.word)
        return !words.isEmpty && words.count <= 4 && LabReportReading.hit(LabReport.words(cell)) == nil
            && (!Set(words).isDisjoint(with: LabReportWords.bloodHeadings) || !Set(words).isDisjoint(with: LabReportWords.specimens))
    }

    /// What follows a header that stands cell by cell: rows cell by cell, or whole columns one after the other.
    private mutating func tornTable(_ texts: [String], _ start: Int, _ columns: [Column], header: [String]) -> Int? {
        // Whole rows as lines: not torn.
        if elements(texts[start]).contains(where: { $0.piece == .number }), Self.name(texts[start]) != nil, elements(texts[start]).count > 3 { return nil }
        if let (rows, end) = blocks(texts, start, columns) { write(rows, header, columns); return end }
        // Cell by cell: a new row starts where a cell fits no later column.
        var rows: [Row] = [], cells: [(text: String, column: Int)] = [], k = start, good = 0
        func finish() {
            guard !cells.isEmpty else { return }
            var pieces: [Element] = []
            for cell in cells {
                if columns[cell.column].kind == .name { pieces.append(Element(piece: .name, text: cell.text)) }
                else if [.code, .index].contains(columns[cell.column].kind) { continue }
                else if columns[cell.column].kind == .other { pieces.append(Element(piece: .word, text: cell.text)) }
                else { pieces += elements(cell.text) }
            }
            let shown = cells.map(\.text).joined(separator: " ")
            if let done = align(pieces, columns.filter { ![.code, .index].contains($0.kind) }), !done.text.isEmpty { rows += Self.rows(done.text, shown: shown, torn: done.unsure, lost: done.lost, refused: done.refused); good += 1 }
            else { rows.append(Row(text: shown)) }
            cells = []
        }
        var strange = 0
        while k < texts.count {
            let text = texts[k]
            if tornHeader(texts, k) != nil || self.header(text) != nil { break }
            // "Serum" under "Material" is a cell, not a heading.
            let isMaterial = cells.last.map { last in columns.indices.contains { $0 > last.column && columns[$0].kind == .other } } ?? false
            if !isMaterial, Self.isHeading(text) { finish(); rows.append(Row(text: text)); k += 1; continue }
            let from = (cells.last?.column ?? -1) + 1
            if let next = columns.indices.first(where: { $0 >= from && fits(cell: text, columns[$0]) }) { cells.append((text, next)); strange = 0 }
            else if let next = columns.indices.first(where: { fits(cell: text, columns[$0]) }) { finish(); cells.append((text, next)); strange = 0 }
            else {
                finish(); strange += 1
                if strange > 2 { rows.removeLast(strange - 1); k -= strange - 1; break }
                rows.append(Row(text: text))
            }
            k += 1
        }
        finish()
        guard good >= 2 else { return nil }
        write(rows, header, columns)
        return k
    }

    private mutating func write(_ rows: [Row], _ header: [String], _ columns: [Column]) {
        if Self.dated(columns).isEmpty { for text in header { out.append(Row(text: text)) } }
        emitDates(columns)
        out += rows
    }

    /// Every column as a block of its own under a header that came before all of them.
    private func blocks(_ texts: [String], _ start: Int, _ columns: [Column]) -> (rows: [Row], end: Int)? {
        let first = columns.prefix { [.code, .index].contains($0.kind) }.count
        guard start + 1 < texts.count, fits(cell: texts[start], columns[0]), fits(cell: texts[start + 1], columns[0]) else { return nil }
        var run = start
        while run < texts.count, fits(cell: texts[run], columns[0]) || Self.isHeading(texts[run]) { run += 1 }
        let sizes = first > 0 && columns[0].kind == .code ? Array((3...max(3, run - start)).reversed()) : [run - start]
        for size in sizes where size >= 3 {
            var p = start, held: [Int: [String]] = [:], length: Int?, headings: [(Int, String)] = []
            var works = true
            for (index, column) in columns.enumerated() {
                var cells: [String] = []
                while p < texts.count, cells.count < (length ?? size), fits(cell: texts[p], column) || (column.kind == .name && Self.isHeading(texts[p])) {
                    if column.kind == .name, Self.isHeading(texts[p]) { headings.append((cells.count, texts[p])) } else { cells.append(texts[p]) }
                    p += 1
                }
                if length == nil { length = cells.count }
                if cells.count == length { held[index] = cells } else if [.name, .value, .unit, .day, .previous].contains(column.kind) { works = false; break }
            }
            guard works, let length, length >= 3 else { continue }
            return (paired(held, columns, length, headings), p)
        }
        return nil
    }

    /// Rows from columns of the same length.
    private func paired(_ held: [Int: [String]], _ columns: [Column], _ length: Int, _ headings: [(Int, String)]) -> [Row] {
        var rows: [Row] = []
        for k in 0..<length {
            for heading in headings where heading.0 == k { rows.append(Row(text: heading.1)) }
            let slots = held.mapValues { $0[k] }
            let shown = held.keys.sorted().map { held[$0]![k] }.joined(separator: " ")
            guard let done = arranged(slots, columns), !done.text.isEmpty else { rows.append(Row(text: shown)); continue }
            rows += Self.rows(done.text, shown: shown, torn: true, refused: done.refused)
        }
        return rows
    }

    /// Each column under its own header word: "Test", all names, "Result", all values, "Unit", all units.
    private mutating func tornColumns(_ texts: [String], _ i: Int) -> Int? {
        func single(_ k: Int) -> Column? {
            guard k < texts.count, texts[k].count <= 48, let found = kinds(texts[k]), found.strange == 0, found.columns.count == 1 else { return nil }
            return found.columns[0]
        }
        guard let first = single(i), [.name, .code, .index].contains(first.kind), i + 3 < texts.count, single(i + 1) == nil else { return nil }
        var columns: [Column] = [], held: [Int: [String]] = [:], headings: [(Int, String)] = [], k = i, names = 0, seen: Set<Kind> = []
        while let column = single(k) {
            if seen.contains(column.kind), column.kind != .day { break }
            seen.insert(column.kind)
            var cells: [String] = [], at = k + 1
            while at < texts.count, single(at) == nil {
                if column.kind == .name, Self.isHeading(texts[at]) { headings.append((cells.count, texts[at])) }
                else if fits(cell: texts[at], column), names == 0 || cells.count < names { cells.append(texts[at]) }
                else { break }
                at += 1
            }
            if column.kind == .name { names = cells.count }
            held[columns.count] = cells; columns.append(column); k = at
        }
        guard names >= 3, columns.count >= 3, let value = columns.firstIndex(where: { $0.kind == .value || $0.kind == .day }) else { return nil }
        let unit = columns.firstIndex { $0.kind == .unit }
        let whole = held.filter { $0.value.count == names }
        let table = Self.complete(columns)
        if table != nil, whole[value] != nil, unit == nil || whole[unit!] != nil {
            emitDates(columns)
            out += paired(whole, columns, names, headings)
        } else {
            for name in held[columns.firstIndex { $0.kind == .name }!]! { out.append(Row(text: name, shown: name, refused: .columns)) }
        }
        return k
    }

    // MARK: - Without a header

    /// What a table shows without header words, by what its rows repeat: something in front of the names, a method or a material
    /// between name and value, the two ends of the range as numbers of their own.
    private mutating func withoutHeader() {
        struct Seen { var row: Int, pieces: [Element], name: (start: Int, end: Int), key: String?, text: String }
        var seen: [Seen] = []
        for index in out.indices where out[index].shown == nil && calendar.find(out[index].text).isEmpty {
            let text = out[index].text
            guard let name = Self.name(text) else { continue }
            seen.append(Seen(row: index, pieces: elements(text, from: name.end), name: name, key: LabReportReading.hit(LabReport.words(text), from: LabReport.words(text).firstIndex { $0.start == name.start }!)?.key, text: text))
        }
        // In front of the name.
        var fronts: [String: [Int]] = [:]
        for (k, one) in seen.enumerated() where one.name.start > 0 && LabReportReading.hit(LabReport.words(one.text)) == nil {
            let front = String(Array(one.text)[..<one.name.start]), parts = elements(front), after = one.pieces.contains { [.number, .limit].contains($0.piece) }
            guard !parts.isEmpty else { continue }
            let kinds = parts.map(\.piece), numbers = kinds.filter { $0 == .number || $0 == .limit }.count
            let kind: String
            if kinds.allSatisfy({ $0 == .flag }) { kind = "flag" }
            else if kinds.allSatisfy({ $0 == .range || $0 == .limit }), after { kind = "range" }
            else if numbers == 1, kinds.contains(.unit), !kinds.contains(.word), !after { kind = "result" }
            else if after, front.split(whereSeparator: { $0.isWhitespace || $0 == "|" }).count <= 2, !kinds.contains(.unit), !kinds.contains(.range),
                    front.allSatisfy({ $0.isASCII }), front.contains(where: \.isNumber) || front.filter(\.isLetter).allSatisfy(\.isUppercase) { kind = "code" }
            else { continue }
            fronts[kind, default: []].append(k)
        }
        for (kind, rows) in fronts where rows.count >= (kind == "flag" ? 1 : 3) {
            for k in rows {
                let one = seen[k], all = Array(one.text), front = String(all[..<one.name.start]).trimmingCharacters(in: CharacterSet(charactersIn: " |\t")), rest = String(all[one.name.start...])
                switch kind {
                case "code": out[one.row] = Row(text: rest, shown: one.text)
                case "flag":
                    // Behind the value, where a flag usually stands.
                    guard let value = one.pieces.first(where: { $0.piece == .number || $0.piece == .limit }) else { continue }
                    out[one.row] = Row(text: String(all[one.name.start..<value.end]) + " " + front + " " + String(all[value.end...]), shown: one.text)
                default: out[one.row] = Row(text: rest + "  " + front, shown: one.text)
                }
            }
        }
        // Between the name and the value.
        var gaps: [[String]: Set<String>] = [:], gapOf: [Int: (words: [String], end: Int)] = [:]
        for (k, one) in seen.enumerated() where one.name.start == 0 || out[one.row].shown == nil {
            guard let value = one.pieces.first(where: { [.number, .limit, .unit, .range, .flag].contains($0.piece) }), value.start > one.name.end else { continue }
            let words = LabReport.words(String(Array(one.text)[one.name.end..<value.start])).map(\.word)
            guard !words.isEmpty, words.count <= 5 else { continue }
            gapOf[k] = (words, value.start); gaps[words, default: []].insert(one.key ?? one.text)
        }
        for (k, gap) in gapOf {
            let known = LabReportWords.methods.contains(gap.words) || LabReportWords.materials.contains(gap.words)
            let repeats = (gaps[gap.words]?.count ?? 0) >= 4 && Set(gap.words).isDisjoint(with: LabReportWords.qualifiers) && Set(gap.words).isDisjoint(with: LabReportWords.specimens) && Set(gap.words).isDisjoint(with: LabReportWords.ratios)
            guard known || repeats else { continue }
            let one = seen[k], all = Array(one.text)
            guard out[one.row].shown == nil else { continue }
            out[one.row] = Row(text: String(all[..<one.name.end]) + "  " + String(all[gap.end...]), shown: one.text)
        }
        // "11.8 g/dL 12.0 16.0": the ends of the range as two numbers, in every row that has them.
        var ends: [(row: Int, text: String)] = [], falls = false, singles: [(row: Int, text: String)] = []
        for one in seen {
            let text = out[one.row].text
            guard let name = Self.name(text), name.start == 0 else { continue }
            let parts = elements(text, from: name.end).filter { $0.piece != .flag }
            guard parts.count >= 3, parts[0].piece == .number, parts[1].piece == .unit else { continue }
            let all = Array(text), tail = parts.dropFirst(2).filter { $0.piece != .word }
            if tail.count == 2, tail.allSatisfy({ $0.piece == .number }), let a = lexer.value(tail.first!.text), let b = lexer.value(tail.last!.text) {
                if a >= b { falls = true }
                ends.append((one.row, String(all[..<tail.first!.start]) + " " + tail.first!.text + " - " + tail.last!.text + " " + String(all[tail.last!.end...])))
            } else if tail.count == 1, tail.first!.piece == .number { singles.append((one.row, String(all[..<tail.first!.start]) + " " + String(all[tail.first!.end...]))) }
        }
        if ends.count >= 4, !falls { for (row, text) in ends + singles { out[row] = Row(text: text, shown: out[row].shown ?? out[row].text) } }
    }
}
