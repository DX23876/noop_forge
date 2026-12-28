import Foundation

/// Cuts what somebody said or typed into numbers, known phrases and other words. The one reader behind the spoken set
/// (`SpokenSet`) and the line that logs anything (`QuickLine` in StrandCore), so "zweiundachtzig Komma fünf" is the
/// same number in both.
///
/// Digits with a decimal comma or point, number words, halves and Chinese numerals become numbers. Phrases come from
/// the caller's table and win over numbers of the same length ("last one" is not a one). Every piece knows where it
/// stood, so what was not understood can be handed back in the words it was said in.
///
/// Analysis migration required: no. Pure text, nothing stored.
public enum SpokenText {
    public enum Kind<Tag: Sendable>: Sendable {
        /// `weak` is a word that is also an article ("ein", "una"): it counts only where a unit follows.
        case number(Double, weak: Bool, spelled: Bool)
        /// "and a half" that stood neither behind a number nor behind its unit.
        case half
        case tag(Tag)
        case word(String)
        /// Punctuation that can matter: , + - / : % and x for a times sign.
        case mark(Character)
    }

    public struct Piece<Tag: Sendable>: Sendable {
        public var kind: Kind<Tag>
        /// Character offsets in the text as it was given.
        public var start: Int
        public var end: Int
        /// The folded word or words.
        public var key: String
    }

    /// Phrases a caller knows, folded once.
    public struct Phrases<Tag: Sendable>: Sendable {
        var table: [String: Tag] = [:]
        var longest = 1
        /// Every folded phrase with its tag.
        public var all: [String: Tag] { table }

        /// Phrases separated by `|`. The first tag to claim a phrase keeps it.
        public init(_ lists: [(Tag, String)]) {
            for (tag, list) in lists {
                for phrase in list.split(separator: "|") {
                    let key = SpokenText.foldPhrase(String(phrase))
                    guard !key.isEmpty, table[key] == nil else { continue }
                    table[key] = tag
                    longest = max(longest, key.split(separator: " ").count)
                }
            }
        }
    }

    /// "de" for "de-AT", "zh" for both Chinese scripts, "pt" for "pt-PT".
    public static func code(_ language: String) -> String {
        String(language.lowercased().prefix { $0 != "-" && $0 != "_" })
    }

    /// The text with slips of the finger mended ("eigthy", "wieght"): a word nobody knows, of five letters or more, one
    /// slip away from exactly one known word with the same first letter. Nil when there is none. What is read from it is
    /// a guess and has to be asked.
    public static func mended<Tag: Sendable>(_ text: String, language: String, phrases: Phrases<Tag>, isName: (String) -> Bool = { _ in false }) -> String? {
        guard code(language) != "zh" else { return nil }
        let numbers = SpokenNumberWords.words(language)
        var parts = Set<String>()
        for key in [Array(phrases.table.keys), Array(numbers.phrases.keys), Array(numbers.hundreds.keys), Array(numbers.halves), Array(numbers.thousands)].joined() {
            for part in key.split(separator: " ") { parts.insert(String(part)) }
        }
        var out = Array(text), changed = false
        for raw in raw(text).reversed() {
            guard case .word(let word) = raw.kind, word.count >= 5, !parts.contains(word), !isName(word) else { continue }
            let near = parts.filter { $0.count >= 5 && $0.first == word.first && isOneSlip(word, $0) }
            guard near.count == 1 else { continue }
            out.replaceSubrange(raw.start..<raw.end, with: Array(near.first!))
            changed = true
        }
        return changed ? String(out) : nil
    }

    /// One letter too many, too few, wrong, or two in the wrong order.
    static func isOneSlip(_ a: String, _ b: String) -> Bool {
        let short = Array(a.count <= b.count ? a : b), long = Array(a.count <= b.count ? b : a)
        guard long.count - short.count <= 1 else { return false }
        let head = zip(short, long).prefix { $0 == $1 }.count
        if short.count == long.count {
            if head == short.count { return false }
            if short[(head + 1)...].elementsEqual(long[(head + 1)...]) { return true }
            return head + 1 < short.count && short[head] == long[head + 1] && short[head + 1] == long[head] && short[(head + 2)...].elementsEqual(long[(head + 2)...])
        }
        return short[head...].elementsEqual(long[(head + 1)...])
    }

    /// Whether a language tag means the traditional script.
    public static func isTraditional(_ language: String) -> Bool {
        let tag = language.lowercased()
        return ["hant", "tw", "hk", "mo"].contains { part in tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).contains { $0 == part } }
    }

    /// Lowercase, without accents, one form per letter.
    public static func fold(_ text: String) -> String {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: "ł", with: "l").replacingOccurrences(of: "ß", with: "ss")
            .replacingOccurrences(of: "ø", with: "o").replacingOccurrences(of: "œ", with: "oe")
    }

    /// A phrase as the reader looks it up: folded words with one space between, Chinese characters one by one.
    public static func foldPhrase(_ text: String) -> String {
        raw(text).compactMap { if case .word(let word) = $0.kind { return word } else { return nil } }.joined(separator: " ")
    }

    // MARK: - Characters to words

    struct Raw {
        enum Kind: Equatable { case digits(Double), word(String), mark(Character) }
        var kind: Kind, start: Int, end: Int
    }

    static func isHan(_ character: Character) -> Bool {
        character.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) || $0.value == 0x3007 }
    }

    /// Words, digit groups and the marks that can matter. `grouping` is the language's thousands separator.
    static func raw(_ text: String, grouping: Character? = nil) -> [Raw] {
        // A soft hyphen is invisible in the text it came from, but would cut a word in two; it is skipped inside one.
        let all = Array(text)
        var out: [Raw] = [], i = 0
        func digit(_ index: Int) -> Int? {
            guard index >= 0, index < all.count, all[index].isWholeNumber, !isHan(all[index]), let value = all[index].wholeNumberValue,
                  (0...9).contains(value) else { return nil }
            return value
        }
        while i < all.count {
            let character = all[i], start = i
            if digit(i) != nil {
                var value = 0.0, digits = 0
                while let next = digit(i) { value = value * 10 + Double(next); i += 1; digits += 1 }
                while i + 1 < all.count, digit(i + 1) != nil {
                    let mark = all[i]
                    var run = 0
                    while digit(i + 1 + run) != nil { run += 1 }
                    let groups = run == 3 && digits <= 3 && value > 0
                    if groups, mark == grouping || mark == "\u{00A0}" || mark == "\u{202F}" || mark == "'" || mark == "\u{2019}" {
                        for k in 0..<3 { value = value * 10 + Double(digit(i + 1 + k)!) }
                        i += 4
                        continue
                    }
                    guard mark == "." || mark == "," || mark == "，" || mark == "．" else { break }
                    // A second separator ("24.12.2026") is a date or a list, not a decimal.
                    let after = i + 1 + run
                    if after + 1 < all.count, all[after] == mark, digit(after + 1) != nil { break }
                    var place = 1.0, fraction = 0.0
                    for k in 0..<run { fraction = fraction * 10 + Double(digit(i + 1 + k)!); place *= 10 }
                    value += fraction / place
                    i = after
                    break
                }
                out.append(Raw(kind: .digits(value), start: start, end: i))
            } else if character == "½" {
                i += 1
                out.append(Raw(kind: .word("½"), start: start, end: i))
            } else if isHan(character) {
                i += 1
                out.append(Raw(kind: .word(String(character)), start: start, end: i))
            } else if character.isLetter {
                while i < all.count, all[i].isLetter || all[i] == "\u{00AD}", !isHan(all[i]) { i += 1 }
                let word = String(all[start..<i]).replacingOccurrences(of: "\u{00AD}", with: "")
                out.append(Raw(kind: .word(fold(word)), start: start, end: i))
            } else {
                i += 1
                let nextIsDigit = digit(i) != nil, previousIsDigit = digit(start - 1) != nil
                switch character {
                case "×", "*", "✕": out.append(Raw(kind: .mark("x"), start: start, end: i))
                case "+", "＋": out.append(Raw(kind: .mark("+"), start: start, end: i))
                case "-", "−", "–": if nextIsDigit { out.append(Raw(kind: .mark("-"), start: start, end: i)) }
                case "/": if nextIsDigit || previousIsDigit { out.append(Raw(kind: .mark("/"), start: start, end: i)) }
                case ":", "：": out.append(Raw(kind: .mark(nextIsDigit && previousIsDigit ? ":" : ","), start: start, end: i))
                case "%", "％": out.append(Raw(kind: .mark("%"), start: start, end: i))
                case "?", "？", "¿": out.append(Raw(kind: .mark("?"), start: start, end: i))
                case ",", ".", ";", "!", "\n", "，", "。", "、", "；", "！", "…", "&": out.append(Raw(kind: .mark(","), start: start, end: i))
                default: break
                }
            }
        }
        return out
    }

    /// The thousands separator people of a language type.
    static func grouping(_ language: String) -> Character? {
        switch code(language) {
        case "en", "zh": return ","
        case "de", "es", "it", "pt": return "."
        default: return nil
        }
    }

    // MARK: - Words to pieces

    /// - Parameter gymHundreds: reads "two twenty five" as 225, as weights are said in English. Off for text where the
    ///   same words can be a time of day.
    /// - Parameter halfBefore: whether a half in front of this tag starts an amount of its own ("20 minutes and half a
    ///   litre") instead of ending the one before it.
    public static func pieces<Tag: Sendable>(_ text: String, language: String, phrases: Phrases<Tag>, gymHundreds: Bool = false,
                                             halfBefore: (Tag) -> Bool = { _ in false }) -> [Piece<Tag>] {
        let raws = raw(text, grouping: grouping(language))
        let table = SpokenNumberWords.words(language), chinese = code(language) == "zh"
        let words: [String?] = raws.map { if case .word(let word) = $0.kind { return word } else { return nil } }
        func phrase(_ from: Int, _ count: Int) -> String? {
            guard from + count <= words.count else { return nil }
            var parts: [String] = []
            for k in from..<(from + count) { guard let word = words[k] else { return nil }; parts.append(word) }
            return parts.joined(separator: " ")
        }
        func longest(_ from: Int, _ limit: Int, _ find: (String) -> Double?) -> (Double, Int)? {
            for count in stride(from: limit, through: 1, by: -1) {
                if let key = phrase(from, count), let value = find(key) { return (value, count) }
            }
            return nil
        }
        /// A number written out, below one thousand and with thousands.
        func spelled(_ from: Int) -> (Double, Int)? {
            if chinese {
                let characters = words[from...].prefix { $0?.count == 1 }.compactMap { $0?.first }
                return SpokenNumberWords.han(characters[...]).map { ($0.value, $0.length) }
            }
            func small(_ at: Int) -> (Double, Int)? {
                guard at < words.count else { return nil }
                // "A buck eighty five" is 185 among people who lift in pounds.
                if gymHundreds, code(language) == "en", let word = words[at], word == "buck" || (word == "a" && phrase(at, 2) == "a buck") {
                    let next = at + (word == "a" ? 2 : 1)
                    if next < words.count, let (rest, more) = longest(next, table.longest, { table.phrases[$0] }), (10..<100).contains(rest) { return (100 + rest, next + more - at) }
                    return nil
                }
                if let (hundred, used) = longest(at, table.longest, { table.hundreds[$0] }) {
                    var next = at + used
                    if let word = next < words.count ? words[next] : nil, table.joiners.contains(word) { next += 1 }
                    if next < words.count, let (rest, more) = longest(next, table.longest, { table.phrases[$0] }), rest < 100, rest > 0 {
                        return (hundred + rest, next + more - at)
                    }
                    if next < words.count, let word = words[next], table.weakOnes.contains(word) { return (hundred + 1, next + 1 - at) }
                    return (hundred, used)
                }
                guard let (value, used) = longest(at, table.longest, { table.phrases[$0] }) else { return nil }
                if gymHundreds, code(language) == "en", used == 1, (1...4).contains(value),
                   let (rest, more) = longest(at + 1, table.longest, { table.phrases[$0] }), (10..<100).contains(rest),
                   rest == rest.rounded() {
                    return (value * 100 + rest, used + more)
                }
                return (value, used)
            }
            var value: Double, used: Int
            if let word = words[from], table.thousands.contains(word) { (value, used) = (1000, 1) }
            else if let (first, count) = small(from) {
                (value, used) = (first, count)
                guard from + used < words.count, let word = words[from + used], table.thousands.contains(word) else { return (value, used) }
                value *= 1000; used += 1
            } else { return nil }
            if let (rest, count) = small(from + used), rest < 1000 { value += rest; used += count }
            return (value, used)
        }

        var out: [Piece<Tag>] = [], i = 0
        while i < raws.count {
            func add(_ kind: Kind<Tag>, _ count: Int, _ key: String = "") {
                out.append(Piece(kind: kind, start: raws[i].start, end: raws[i + count - 1].end, key: key))
                i += count
            }
            switch raws[i].kind {
            case .mark(let mark): add(.mark(mark), 1)
            case .digits(let value):
                // "82 1/2" and "82½".
                if i + 3 < raws.count, raws[i + 1].kind == .digits(1), raws[i + 2].kind == .mark("/"), raws[i + 3].kind == .digits(2) {
                    add(.number(value + 0.5, weak: false, spelled: false), 4)
                } else { add(.number(value, weak: false, spelled: false), 1) }
            case .word(let word):
                var known: (Tag, Int)?
                for count in stride(from: phrases.longest, through: 1, by: -1) {
                    // A lone article stays a weak one, whatever the caller calls it.
                    if count == 1, table.weakOnes.contains(word) { break }
                    if let key = phrase(i, count), let tag = phrases.table[key] { known = (tag, count); break }
                }
                let number = spelled(i)
                if let half = (1...max(1, table.longest)).reversed().first(where: { phrase(i, $0).map(table.halves.contains) ?? false }),
                   half >= (known?.1 ?? 0) {
                    add(.half, half)
                } else if word == "½" || (chinese && word == "半" && known == nil) {
                    add(.half, 1)
                } else if let (tag, count) = known, count >= (number?.1 ?? 0) {
                    add(.tag(tag), count, phrase(i, count) ?? word)
                } else if let (value, count) = number {
                    add(.number(value, weak: false, spelled: true), count, phrase(i, count) ?? word)
                } else if table.weakOnes.contains(word) {
                    add(.number(1, weak: true, spelled: true), 1, word)
                } else if table.decimals.contains(word), decimal(after: i) != nil {
                    add(.mark("."), 1, word)
                } else {
                    add(.word(word), 1, word)
                }
            }
        }
        /// Whether a number follows a spoken decimal point at `index`.
        func decimal(after index: Int) -> Int? {
            guard index > 0, index + 1 < raws.count else { return nil }
            if case .digits = raws[index + 1].kind { return index + 1 }
            return words[index + 1] != nil && spelled(index + 1) != nil ? index + 1 : nil
        }
        return joined(out, language: language, halfBefore: halfBefore)
    }

    /// Puts decimals and halves back into the number they belong to.
    private static func joined<Tag: Sendable>(_ pieces: [Piece<Tag>], language: String, halfBefore: (Tag) -> Bool) -> [Piece<Tag>] {
        var out: [Piece<Tag>] = [], i = 0
        while i < pieces.count {
            let piece = pieces[i]
            if case .number(let value, let weak, let spelled) = piece.kind, !weak, value == value.rounded() {
                // "eighty two point five", "zwei Komma zwei fünf".
                if i + 2 < pieces.count, case .mark(".") = pieces[i + 1].kind, case .number(let first, false, _) = pieces[i + 2].kind,
                   first == first.rounded(), first < 1_000_000 {
                    var digits = String(Int(first)), end = i + 2
                    while end + 1 < pieces.count, first < 10, case .number(let next, false, true) = pieces[end + 1].kind, next < 10,
                          next == next.rounded(), digits.count < 3 { digits += String(Int(next)); end += 1 }
                    out.append(Piece(kind: .number(value + (Double("0." + digits) ?? 0), weak: false, spelled: spelled),
                                     start: piece.start, end: pieces[end].end, key: ""))
                    i = end + 1
                    continue
                }
                // Russian also says "восемьдесят два и пять" for 82.5.
                if code(language) == "ru", spelled, value > 9, i + 2 < pieces.count, pieces[i + 1].key == "и",
                   case .number(let first, false, true) = pieces[i + 2].kind, first < 10, first == first.rounded() {
                    out.append(Piece(kind: .number(value + first / 10, weak: false, spelled: true), start: piece.start,
                                     end: pieces[i + 2].end, key: ""))
                    i += 3
                    continue
                }
            }
            if case .half = piece.kind {
                // Straight behind the number, or behind its unit ("82 kilos y medio").
                func raise(_ index: Int) -> Bool {
                    guard index >= 0, case .number(let value, _, let spelled) = out[index].kind, value == value.rounded() else { return false }
                    out[index].kind = .number(value + 0.5, weak: false, spelled: spelled)
                    return true
                }
                if raise(out.count - 1) { out[out.count - 1].end = piece.end; i += 1; continue }
                var starts = false
                if i + 1 < pieces.count, case .tag(let next) = pieces[i + 1].kind { starts = halfBefore(next) }
                if !starts, case .tag? = out.last?.kind, raise(out.count - 2) { out[out.count - 1].end = piece.end; i += 1; continue }
            }
            out.append(piece)
            i += 1
        }
        return out
    }
}
