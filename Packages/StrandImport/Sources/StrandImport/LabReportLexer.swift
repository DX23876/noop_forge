import Foundation

/// What a laboratory line consists of behind its name.
enum LabToken: Equatable {
    case number(Double, text: String)
    /// "<0.5"; `worded` is "up to 50", which is always a range.
    case limit(LabReport.Bound, Double, text: String, worded: Bool)
    case range(Double, Double, text: String)
    /// The ids the spelling can mean, empty for a unit of something else.
    case unit([String], text: String)
    case flag(LabReport.Flag, minus: Bool)
    case word(String)
    /// Digits with letters in them ("14O").
    case broken(String)
}

struct LabLexer {
    struct Item: Equatable { var token: LabToken; var start: Int; var end: Int }

    /// The character a sheet writes decimals with, where that is known.
    var decimal: Character?

    /// Stands for the space in "254 000" (`LabReportReading.line` puts it there), so that the text keeps its length.
    static let group: Character = "\u{2007}"
    /// What may follow a number directly. Anything else ("4#", "2?.4") means that it was not read properly.
    private static let afterNumber: Set<Character> = Set("*+-\u{2013}\u{2014}\u{2212}),;|/%[](:~\u{FF5E}.°^↑↓⇑⇓▲▼<>≤≥=\"'×·")

    private static func isDigit(_ character: Character) -> Bool { character.isASCII && character.isNumber }

    /// Digits with points and commas from `index` on.
    private func digits(_ all: [Character], _ index: Int) -> (value: Double, end: Int)? {
        guard index < all.count, Self.isDigit(all[index]) else { return nil }
        var end = index
        while end < all.count, Self.isDigit(all[end]) || ((all[end] == "." || all[end] == "," || all[end] == Self.group) && end + 1 < all.count && Self.isDigit(all[end + 1])) { end += 1 }
        guard let value = value(String(all[index..<end])) else { return nil }
        return (value, end)
    }

    /// Reads "1.234,5", "4,61" and "250.000"; a single separator before exactly three digits is a decimal one only when the
    /// sheet writes decimals that way.
    func value(_ text: String) -> Double? {
        if text.contains(Self.group) { return value(text.filter { $0 != Self.group }) }
        let marks = text.filter { $0 == "." || $0 == "," }
        guard let last = marks.last else { return Double(text) }
        let parts = text.split(whereSeparator: { $0 == "." || $0 == "," }).map(String.init)
        let tail = parts.last!.count
        if marks.count == 1 {
            if tail == 3, parts[0] != "0", let decimal, decimal != last, parts[0].count <= 3 { return Double(parts.joined()) }
            return Double(parts[0] + "." + parts[1])
        }
        guard parts.dropFirst().dropLast().allSatisfy({ $0.count == 3 }) else { return nil }
        if Set(marks).count == 1 { return tail == 3 ? Double(parts.joined()) : nil }
        guard marks.dropLast().allSatisfy({ $0 != last }) else { return nil }
        return Double(parts.dropLast().joined() + "." + parts.last!)
    }

    /// The decimal sign most numbers of a text show without doubt.
    static func decimalSign(of text: String) -> Character? {
        var votes: [Character: Int] = [:]
        let all = Array(text)
        for i in all.indices.dropFirst().dropLast() where (all[i] == "." || all[i] == ",") && isDigit(all[i - 1]) && isDigit(all[i + 1]) {
            var end = i + 1
            while end < all.count, isDigit(all[end]) { end += 1 }
            var start = i
            while start > 0, isDigit(all[start - 1]) { start -= 1 }
            // Dates and grouped numbers do not count.
            if (end < all.count && (all[end] == "." || all[end] == ",") && end + 1 < all.count && isDigit(all[end + 1])) || (start > 0 && (all[start - 1] == "." || all[start - 1] == ",")) { continue }
            if end - i - 1 != 3 || (start == i - 1 && all[start] == "0") { votes[all[i], default: 0] += 1 }
        }
        guard votes.count == 2 else { return votes.keys.first }
        let (a, b) = (votes["."]!, votes[","]!)
        return a > 2 * b ? "." : b > 2 * a ? "," : nil
    }

    func items(_ all: [Character], from: Int = 0) -> [Item] {
        var out: [Item] = [], i = from
        func space(_ index: Int) -> Int { var k = index; while k < all.count, all[k].isWhitespace { k += 1 }; return k }
        func add(_ token: LabToken, _ end: Int) { out.append(Item(token: token, start: i, end: end)); i = end }
        func text(_ from: Int, _ to: Int) -> String { String(all[from..<to].map { $0 == Self.group ? " " : $0 }) }

        /// A unit at `index`: up to three chunks, longest first, as "mL / min / 1.73 m²" is torn by spaces.
        func unit(_ index: Int) -> (ids: [String], end: Int)? {
            var ends: [Int] = [], k = index
            while ends.count < 5, k < all.count {
                while k < all.count, !all[k].isWhitespace, !"()[]|;".contains(all[k]) { k += 1 }
                var end = k
                while end > index, ",:.".contains(all[end - 1]) || all[end - 1].isWhitespace { end -= 1 }
                if end > index { ends.append(end) }
                guard k < all.count, all[k].isWhitespace else { break }
                k = space(k)
            }
            let first = ends.first.map { text(index, $0) } ?? ""
            let plain = first.allSatisfy { Self.isDigit($0) || $0 == "." || $0 == "," }
            for end in ends.reversed() {
                if end != ends[0], plain { continue }
                let ids = LabUnits.ids(text(index, end))
                if !ids.isEmpty { return (ids, end) }
            }
            // "g/dL(12-16)" and "mg/dl." end at a bracket or point, which the loop above has cut off.
            if let end = ends.first, LabUnits.looksLikeUnit(first) { return ([], end) }
            return nil
        }
        func phrase(_ list: [[String]], _ index: Int) -> Int? {
            let words = LabReport.words(text(index, min(all.count, index + 40)))
            guard words.first?.start == 0 else { return nil }
            for phrase in list.sorted(by: { $0.count > $1.count }) where words.count >= phrase.count && zip(words, phrase).allSatisfy({ $0.word == $1 }) {
                return index + words[phrase.count - 1].end
            }
            return nil
        }

        while i < all.count {
            let character = all[i]
            if character.isWhitespace || "()[]|:;,.=#\"'/_".contains(character) {
                // "/nl" and "/µl" are units of their own.
                if character == "/", let found = unit(i), !found.ids.isEmpty { add(.unit(found.ids, text: text(i, found.end)), found.end) } else { i += 1 }
                continue
            }
            if "<>≤≥".contains(character) {
                var k = i + 1
                if k < all.count, all[k] == "=" { k += 1 }
                k = space(k)
                if let (value, end) = digits(all, k) {
                    add(.limit("<≤".contains(character) ? .below : .above, value, text: text(i, end), worded: false), end)
                } else { i += 1 }
                continue
            }
            if "↑↓⇑⇓▲▼".contains(character) { add(.flag("↑⇑▲".contains(character) ? .high : .low, minus: false), i + 1); continue }
            if "*+-–—−".contains(character) {
                var k = i
                while k < all.count, all[k] == character { k += 1 }
                // A flag stands alone or straight behind its number.
                if k == all.count || all[k].isWhitespace || "|)".contains(all[k]) {
                    add(.flag(character == "*" ? .marked : character == "+" ? .high : .low, minus: !"*+".contains(character)), k)
                } else if character == "*", let found = unit(i), !found.ids.isEmpty { add(.unit(found.ids, text: text(i, found.end)), found.end) }
                else { i = k }
                continue
            }
            if let found = unit(i), !(found.ids.isEmpty && Self.isDigit(character)) { add(.unit(found.ids, text: text(i, found.end)), found.end); continue }
            if Self.isDigit(character) {
                guard let (value, end) = digits(all, i) else {
                    var k = i
                    while k < all.count, Self.isDigit(all[k]) || all[k] == "." || all[k] == "," { k += 1 }
                    add(.broken(text(i, k)), k); continue
                }
                // "12,0 - 16,0", "3 bis 5".
                var k = space(end)
                var joins = false
                if k < all.count, "-–—−~～".contains(all[k]) {
                    // "3.50--9.50" is a range, "97 --- 103" two results with an empty cell between them.
                    if k == end, k + 2 < all.count, all[k + 1] == all[k], Self.isDigit(all[k + 2]) { k += 1 }
                    k = space(k + 1); joins = true
                } else if k < all.count, all[k] == ";", let open = all[..<i].last(where: { !$0.isWhitespace }), "[(]".contains(open),
                          let (_, stop) = digits(all, space(k + 1)), space(stop) < all.count, "])[".contains(all[space(stop)]) {
                    // "[136 ; 145]" on French sheets.
                    k = space(k + 1); joins = true
                }
                else if k > end, let word = LabReport.words(text(k, min(all.count, k + 5))).first, word.start == 0, LabReportWords.between.contains(word.word) { k = space(k + word.end); joins = true }
                if joins, let (high, stop) = digits(all, k), high >= value, !(stop < all.count && "-–/".contains(all[stop]) && stop + 1 < all.count && Self.isDigit(all[stop + 1])) {
                    add(.range(value, high, text: text(i, stop)), stop); continue
                }
                // "4,S" was perhaps 4,5.
                if end + 1 < all.count, ".,".contains(all[end]), all[end + 1].isLetter, !LabReport.isHan(all[end + 1]) {
                    var stop = end + 1
                    while stop < all.count, all[stop].isLetter || all[stop].isNumber { stop += 1 }
                    add(.broken(text(i, stop)), stop); continue
                }
                if end < all.count, !all[end].isLetter, !all[end].isWhitespace, !Self.afterNumber.contains(all[end]) {
                    var stop = end
                    while stop < all.count, !all[stop].isWhitespace, all[stop] != "|" { stop += 1 }
                    add(.broken(text(i, stop)), stop); continue
                }
                if end < all.count, all[end].isLetter, unit(end) == nil, !LabReport.isHan(all[end]) {
                    var stop = end
                    while stop < all.count, all[stop].isLetter || all[stop].isNumber { stop += 1 }
                    let glued = LabReport.fold(text(end, stop))
                    if LabReportWords.highFlags.contains(glued) || LabReportWords.lowFlags.contains(glued) { add(.number(value, text: text(i, end)), end) }
                    else { add(.broken(text(i, stop)), stop) }
                    continue
                }
                add(.number(value, text: text(i, end)), end)
                continue
            }
            if let after = phrase(LabReportWords.upTo, i), let (value, end) = digits(all, space(after)) { add(.limit(.below, value, text: text(i, end), worded: true), end); continue }
            if let after = phrase(LabReportWords.from, i), let (value, end) = digits(all, space(after)) { add(.limit(.above, value, text: text(i, end), worded: true), end); continue }
            if let found = LabReportWords.flagPhrases.lazy.compactMap({ entry in phrase([entry.words], i).map { (entry.flag, $0) } }).first { add(.flag(found.0, minus: false), found.1); continue }
            guard let word = LabReport.words(text(i, min(all.count, i + 60))).first, word.start == 0 else { i += 1; continue }
            let end = i + word.end
            if LabReportWords.highFlags.contains(word.word) { add(.flag(.high, minus: false), end) }
            else if LabReportWords.lowFlags.contains(word.word) { add(.flag(.low, minus: false), end) }
            // "214 A": abnormal, or "alto"; "B" is "bajo". The range says which way.
            else if word.end == 1, "AB".contains(character), case .number? = out.last?.token, !(space(end) < all.count && Self.isDigit(all[space(end)])) { add(.flag(.marked, minus: false), end) }
            else { add(.word(word.word), end) }
        }
        return out
    }
}
