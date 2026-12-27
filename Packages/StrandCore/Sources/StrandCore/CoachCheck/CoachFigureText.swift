import Foundation

/// Reads a text into tokens for `CoachFigureCheck`: numbers in the ways the ten app languages write them, the phrases of
/// `CoachFigureWords`, and the marks that divide sentences. Positions are kept so a figure can be marked where it stands.
struct CoachFigureText {
    enum Kind {
        case number([Double], decimals: Int, spelled: Bool, sign: Int)
        case hourMinute(Int, Int)
        case date(year: Int?, month: Int, day: Int)
        case term
        case word
        case mark(UInt32)
        case line
    }
    struct Token {
        var kind: Kind, start: Int, end: Int
        var tags: [CoachFigureWords.Tag] = []
        /// 0 for exact number words that are also articles ("eine", "a"): only a number in front of a unit.
        var article = false
        func has(_ tag: CoachFigureWords.Tag) -> Bool { tags.contains(tag) }
        func hasAny(_ list: Set<CoachFigureWords.Tag>) -> Bool { tags.contains { list.contains($0) } }
    }

    let scalars: [UInt32]
    /// UTF-16 offset of each scalar in the text as given, plus the end.
    let offsets: [Int]
    let upper: [Bool]
    private(set) var tokens: [Token] = []
    let language: String

    static func fold(_ text: String) -> [UInt32] { text.unicodeScalars.map { foldScalar($0) } }

    static func foldScalar(_ s: Unicode.Scalar) -> UInt32 {
        let v = s.value
        if v < 128 { return v >= 65 && v <= 90 ? v + 32 : v }
        switch v {
        case 0x2019, 0x2018, 0x02BC: return 39
        case 0xA0, 0x202F, 0x2009, 0x3000, 0x2007: return 32
        case 0xFF01...0xFF5E: return foldScalar(Unicode.Scalar(v - 0xFEE0)!)
        case 0x451, 0x401: return 0x435
        case 0x3BC: return 0xB5
        case 0x2212: return 45
        default: break
        }
        let lower = s.properties.lowercaseMapping.unicodeScalars
        return lower.count == 1 ? lower.first!.value : v
    }

    static func isDigit(_ v: UInt32) -> Bool { v >= 48 && v <= 57 }
    static func isHan(_ v: UInt32) -> Bool { (v >= 0x4E00 && v <= 0x9FFF) || v == 0x3007 }
    static func isLetter(_ v: UInt32) -> Bool {
        if v < 128 { return v >= 97 && v <= 122 }
        if isHan(v) { return false }
        return (v >= 0xC0 && v <= 0x24F && v != 0xD7 && v != 0xF7) || (v >= 0x370 && v <= 0x52F) || v == 0xB5
    }
    private static func isSpace(_ v: UInt32) -> Bool { v == 32 || v == 9 }

    init(_ text: String, language: String) {
        let code = CoachFigureWords.code(language)
        self.language = code
        var scalars: [UInt32] = [], offsets: [Int] = [], upper: [Bool] = [], at = 0
        scalars.reserveCapacity(text.utf16.count + 1)
        var previous: UInt32 = 10
        for s in text.unicodeScalars {
            let width = s.value > 0xFFFF ? 2 : 1
            // Markdown emphasis is not part of what the reader sees.
            if s.value == 42 || s.value == 96 || (s.value == 95) { at += width; continue }
            let v = Self.foldScalar(s)
            scalars.append(v); offsets.append(at); upper.append(v != s.value && s.value != 0x451 && Self.isLetter(v))
            previous = v; at += width
        }
        _ = previous
        offsets.append(at)
        self.scalars = scalars; self.offsets = offsets; self.upper = upper
        scan(CoachFigureWords.trie(code))
    }

    // MARK: Scanning

    private var commaDecimal: Bool { language != "en" && language != "zh" }

    private mutating func scan(_ trie: CoachFigureWords.Trie) {
        let n = scalars.count
        var i = 0
        while i < n {
            let v = scalars[i]
            if v == 10 || v == 13 { tokens.append(Token(kind: .line, start: i, end: i + 1)); i += 1; continue }
            if Self.isSpace(v) { i += 1; continue }
            if Self.isDigit(v) { i = number(at: i); continue }
            if (v == 43 || v == 45), i + 1 < n, Self.isDigit(scalars[i + 1]), i == 0 || !(Self.isDigit(scalars[i - 1]) || Self.isLetter(scalars[i - 1])) {
                let before = tokens.count
                let end = number(at: i + 1)
                if tokens.count > before, case .number(let values, let decimals, let spelled, _) = tokens[before].kind {
                    tokens[before].kind = .number(values, decimals: decimals, spelled: spelled, sign: v == 43 ? 1 : -1)
                }
                i = end; continue
            }
            if language == "zh", let end = idiom(at: i) { tokens.append(Token(kind: .word, start: i, end: end)); i = end; continue }
            if let (end, tags, value) = phrase(trie, at: i) {
                if let value {
                    let article = value == 1
                    tokens.append(Token(kind: .number([value], decimals: value == value.rounded() ? 0 : 1, spelled: true, sign: 0), start: i, end: end, tags: tags, article: article))
                } else {
                    tokens.append(Token(kind: .term, start: i, end: end, tags: tags))
                }
                i = end; continue
            }
            if Self.isHan(v) {
                if let (end, value, percent) = hanNumber(at: i) {
                    tokens.append(Token(kind: .number([value], decimals: value == value.rounded() ? 0 : 1, spelled: true, sign: 0), start: i, end: end,
                                        tags: percent ? [.uPct] : [], article: value == 1))
                    i = end; continue
                }
                tokens.append(Token(kind: .word, start: i, end: i + 1)); i += 1; continue
            }
            if Self.isLetter(v) {
                var j = i + 1
                while j < n, Self.isLetter(scalars[j]) || Self.isDigit(scalars[j]) { j += 1 }
                tokens.append(Token(kind: .word, start: i, end: j)); i = j; continue
            }
            tokens.append(Token(kind: .mark(v), start: i, end: i + 1)); i += 1
        }
        mergeDates()
    }

    private func phrase(_ trie: CoachFigureWords.Trie, at start: Int) -> (Int, [CoachFigureWords.Tag], Double?)? {
        let n = scalars.count
        var node = 0, i = start
        var best: (Int, [CoachFigureWords.Tag], Double?)?
        if start > 0, Self.isLetter(scalars[start]), Self.isLetter(scalars[start - 1]) { return nil }
        while i < n, let next = trie.nodes[node].next[scalars[i]] {
            node = Int(next); i += 1
            let here = trie.nodes[node]
            let boundary = i >= n || !Self.isLetter(scalars[i - 1]) || !Self.isLetter(scalars[i])
            if boundary, !(here.tags.isEmpty && here.number == nil) {
                if best?.0 == i { best!.1 += here.tags.filter { !best!.1.contains($0) } } else { best = (i, here.tags, here.number) }
            }
            if !here.open.isEmpty {
                var end = i
                while end < n, Self.isLetter(scalars[end]) { end += 1 }
                if best == nil || end > best!.0 { best = (end, here.open, nil) }
                else if end == best!.0 { best!.1 += here.open.filter { !best!.1.contains($0) } }
            }
        }
        return best
    }

    /// 一下, 一些, 一起 count nothing, and 一点 is "a little" unless a time of day stands around it.
    private func idiom(at i: Int) -> Int? {
        guard scalars[i] == 0x4E00, i + 1 < scalars.count, let next = Unicode.Scalar(scalars[i + 1]) else { return nil }
        if "下些直起定样般旦致切边并向律".unicodeScalars.contains(next) { return i + 2 }
        guard next == "点" || next == "點" else { return nil }
        if i + 2 < scalars.count, let after = Unicode.Scalar(scalars[i + 2]), "半钟整多十二三四五".unicodeScalars.contains(after) || Self.isDigit(scalars[i + 2]) { return nil }
        if let last = tokens.last, last.end == i, last.hasAny([.am, .pm, .today, .lastNight, .tomorrow, .yesterday, .bed, .wake]) { return nil }
        return i + 2
    }

    /// 十点半, 三十五, 两, 一百二十, 百分之九; nil when it is one digit in front of nothing that counts.
    private func hanNumber(at start: Int) -> (Int, Double, Bool)? {
        let digits: [Unicode.Scalar: Double] = ["〇": 0, "零": 0, "一": 1, "二": 2, "两": 2, "兩": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
        var i = start, percent = false
        let head = "百分之".unicodeScalars.map(\.value)
        if i + 3 < scalars.count, Array(scalars[i..<i + 3]) == head { i += 3; percent = true
            if Self.isDigit(scalars[i]) { return nil } }
        var total = 0.0, current: Double?, seen = false
        loop: while i < scalars.count, let s = Unicode.Scalar(scalars[i]) {
            switch s {
            case "十": total += (current ?? 1) * 10; current = nil; seen = true
            case "百": guard let c = current else { break loop }; total += c * 100; current = nil
            case "千": guard let c = current else { break loop }; total += c * 1000; current = nil
            case "点", "點":
                guard percent || false else { break loop }
                break loop
            default:
                guard let d = digits[s] else { break loop }
                if current != nil { break loop }
                current = d; seen = true
            }
            i += 1
        }
        guard seen, i > start else { return nil }
        return (i, total + (current ?? 0), percent)
    }

    /// Reads the number at `start` and appends its token.
    private mutating func number(at start: Int) -> Int {
        let n = scalars.count
        func run(_ from: Int) -> Int { var j = from; while j < n, Self.isDigit(scalars[j]) { j += 1 }; return j }
        func value(_ a: Int, _ b: Int) -> Int { var out = 0; for k in a..<b where out < 100_000_000 { out = out * 10 + Int(scalars[k] - 48) }; return out }
        let first = run(start), whole = value(start, first)
        func at(_ i: Int) -> UInt32 { i < n ? scalars[i] : 0 }

        // 2026-12-24
        if first - start == 4, at(first) == 45, run(first + 1) == first + 3, at(first + 3) == 45, run(first + 4) == first + 6 {
            tokens.append(Token(kind: .date(year: whole, month: value(first + 1, first + 3), day: value(first + 4, first + 6)), start: start, end: first + 6))
            return first + 6
        }
        // 12月24日, 12 月 24 日
        func skip(_ i: Int) -> Int { at(i) == 32 ? i + 1 : i }
        if language == "zh", at(skip(first)) == 0x6708, first - start <= 2 { // 月
            let from = skip(skip(first) + 1), second = run(from), day = skip(second)
            if second > from, second - from <= 2, at(day) == 0x65E5 || at(day) == 0x865F || at(day) == 0x53F7 {
                tokens.append(Token(kind: .date(year: nil, month: whole, day: value(from, second)), start: start, end: day + 1))
                return day + 1
            }
        }
        // 23:53
        if at(first) == 58, first - start <= 2, run(first + 1) == first + 3 {
            var end = first + 3
            if at(end) == 58, run(end + 1) == end + 3 { end += 3 }
            tokens.append(Token(kind: .hourMinute(whole, value(first + 1, first + 3)), start: start, end: end))
            return end
        }
        // 24.12. and 24.12.2026, 24/12 and 12/24
        if (at(first) == 46 || at(first) == 47), first - start <= 2 {
            let second = run(first + 1), sep = at(first)
            if second - first >= 2, second - first <= 3 {
                let b = value(first + 1, second)
                var year: Int?, end = second, dated = false
                if at(second) == sep, run(second + 1) - second - 1 == 4 || (sep == 47 && run(second + 1) - second - 1 == 2) {
                    let last = run(second + 1); year = value(second + 1, last); if year! < 100 { year! += 2000 }; end = last; dated = true
                } else if sep == 46, commaDecimal, at(second) == 46, second - first == 3 || b <= 12 { end = second + 1; dated = true
                } else if sep == 46, commaDecimal, second - first == 3, endsCell(second) { dated = true
                } else if sep == 47 { dated = b != 10 && (b != 21 || language == "zh") && b != 100 && !(whole == 1 && b < 10) }
                let monthFirst = sep == 47 && (language == "en" || language == "zh")
                let month = monthFirst ? whole : b, day = monthFirst ? b : whole
                if dated, (1...12).contains(month), (1...31).contains(day) {
                    tokens.append(Token(kind: .date(year: year, month: month, day: day), start: start, end: end))
                    return end
                }
            }
        }
        // Grouped and decimal parts
        var end = first, digits = Double(whole), decimals = 0, other: Double?
        while true {
            let sep = at(end), next = run(end + 1), length = next - end - 1
            guard length > 0 else { break }
            let group = Double(value(end + 1, next))
            if sep == 32 || sep == 39, length == 3, commaDecimal || sep == 39, first - start <= 3, whole > 0, decimals == 0 {
                digits = digits * 1000 + group; end = next; continue
            }
            guard sep == 44 || sep == 46 else { break }
            let isDecimal = (sep == 44) == commaDecimal
            if length == 3, !isDecimal || end != first, first - start <= 3, whole > 0 {
                if end == first, sep == 46 { other = Double(whole) + group / 1000 }
                digits = digits * 1000 + group; end = next; continue
            }
            if length <= 3 {
                if length == 3, end == first, whole > 0, first - start <= 3 { other = digits * 1000 + group }
                digits += group / pow(10, Double(length)); decimals = length; end = next
            }
            break
        }
        tokens.append(Token(kind: .number([digits] + (other.map { [$0] } ?? []), decimals: decimals, spelled: false, sign: 0), start: start, end: end))
        return end
    }

    /// Nothing but the end of a table cell, a line or a list head follows: "24.12 |", "24.12:".
    private func endsCell(_ i: Int) -> Bool {
        var j = i
        while j < scalars.count, Self.isSpace(scalars[j]) { j += 1 }
        return j >= scalars.count || [124, 10, 58, 41].contains(scalars[j])
    }

    private static let months: [CoachFigureWords.Tag] = [.m1, .m2, .m3, .m4, .m5, .m6, .m7, .m8, .m9, .m10, .m11, .m12]
    static func month(_ token: Token) -> Int? { token.tags.lazy.compactMap { months.firstIndex(of: $0) }.first.map { $0 + 1 } }

    /// "24. Dezember", "24 de diciembre de 2026", "1er février", "December 24th, 2026".
    private mutating func mergeDates() {
        guard tokens.contains(where: { Self.month($0) != nil }) else { return }
        var out: [Token] = [], i = 0
        func day(_ t: Token) -> Int? {
            if case .number(let v, 0, _, 0) = t.kind, let d = v.first, d >= 1, d <= 31, !(t.article && t.tags.isEmpty && t.end - t.start > 1) { return Int(d) }
            return nil
        }
        func filler(_ t: Token) -> Bool {
            switch t.kind {
            case .mark(46): return true
            case .word, .term: let text = String(String.UnicodeScalarView(scalars[t.start..<t.end].compactMap(Unicode.Scalar.init)))
                return ["de", "er", "ème", "of", "st", "nd", "rd", "th", "º", "°"].contains(text)
            case .mark(0xBA), .mark(0xB0): return true
            default: return false
            }
        }
        while i < tokens.count {
            if let d = day(tokens[i]) {
                var j = i + 1, steps = 0
                while j < tokens.count, steps < 2, filler(tokens[j]) { j += 1; steps += 1 }
                if j < tokens.count, let m = Self.month(tokens[j]), !tokens[j].has(.uMonth) || j == i + 1 {
                    out.append(Token(kind: .date(year: nil, month: m, day: d), start: tokens[i].start, end: tokens[j].end)); i = j + 1; continue
                }
            }
            if let m = Self.month(tokens[i]), i + 1 < tokens.count, language == "en", let d = day(tokens[i + 1]), !tokens[i + 1].article {
                var j = i + 2
                if j < tokens.count, filler(tokens[j]), case .word = tokens[j].kind { j += 1 }
                out.append(Token(kind: .date(year: nil, month: m, day: d), start: tokens[i].start, end: tokens[j - 1].end)); i = j; continue
            }
            out.append(tokens[i]); i += 1
        }
        tokens = out
    }
}
