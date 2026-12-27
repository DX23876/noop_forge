import Foundation

/// One word a recogniser found on a photo or a drawn page, with its place.
///
/// Both phones hand over the same: Android the words of Tesseract, the iPhone the pieces of Vision (a piece may hold several
/// words). Any measure will do as long as it is one for the whole page; y grows downwards.
public struct LabScanWord: Sendable, Codable, Equatable {
    public var text: String
    public var x: Double, y: Double, width: Double, height: Double
    /// 0 to 100 as the recogniser gives it; nil when it gives none.
    public var confidence: Double?
    public var page: Int

    public init(text: String, x: Double, y: Double, width: Double, height: Double, confidence: Double? = nil, page: Int = 0) {
        self.text = text; self.x = x; self.y = y; self.width = width; self.height = height; self.confidence = confidence; self.page = page
    }
}

extension LabReport {
    /// Reads a photographed or scanned sheet. The words are put back into the lines and columns of the paper first. A recogniser
    /// takes an 11 for a 14 without hesitating, and nothing in one reading shows it, so every value carries `Doubt.recognition`.
    public static func read(scan words: [LabScanWord], language: String = "en", now: Date = Date()) -> Answer {
        read(scans: [words], language: language, now: now)
    }
}

extension LabReport {
    /// Reads the same pages recognised twice, which is worth it: laid out as one block the recogniser keeps faint and small signs
    /// that it loses when it looks for single words, and the other way round in a shadow. What both agree on stands unless the
    /// recogniser hesitated or the value does not fit its row; where they differ, the better supported value is offered with
    /// `Doubt.recognition`. The same reading handed over twice is one reading.
    public static func read(scans: [[LabScanWord]], language: String = "en", now: Date = Date()) -> Answer {
        var different: [[LabScanWord]] = []
        for scan in scans.prefix(3) where !different.contains(scan) { different.append(scan) }
        let sheets = different.map { LabScan($0) }
        var answers = sheets.indices.map { index -> Answer in
            var answer = read(sheets[index].text, language: language, now: now)
            sheets[index].mark(&answer)
            // The same number has to stand at the same place of the paper in the other reading.
            for k in answer.findings.indices where !answer.findings[k].doubts.contains(.recognition) {
                let word = sheets[index].place(of: answer.findings[k])?.word
                if word.map({ word in sheets.count < 2 || sheets.indices.contains { $0 != index && !sheets[$0].confirms(word) } }) ?? true { answer.findings[k].doubts.append(.recognition) }
            }
            return answer
        }
        guard var out = answers.first else { return read("", language: language, now: now) }
        answers.removeFirst()
        for next in answers { out = merged(out, next) }
        return out
    }

    private static func merged(_ a: Answer, _ b: Answer) -> Answer {
        var out = a
        func place(_ answer: Answer, _ finding: Finding) -> String { finding.markerKey + "|" + (finding.day ?? answer.suggestedDay ?? "") }
        let first = Dictionary(grouping: a.findings.indices, by: { place(a, a.findings[$0]) })
        let markers = Set(a.findings.map(\.markerKey))
        for finding in b.findings {
            guard let index = first[place(b, finding)]?.first else {
                // The other reading put this marker under another day, so one of them took the dates wrongly.
                if markers.contains(finding.markerKey) {
                    for k in out.findings.indices where out.findings[k].markerKey == finding.markerKey && !out.findings[k].doubts.contains(.recognition) { out.findings[k].doubts.append(.recognition) }
                } else { out.findings.append(finding) }
                continue
            }
            let mine = out.findings[index], unsure = mine.doubts.contains(.recognition)
            if mine.value == finding.value, mine.bound == finding.bound, mine.unit == finding.unit {
                // The one with fewer doubts has seen more of the line.
                if finding.doubts.count < mine.doubts.count || (finding.doubts.count == mine.doubts.count && mine.referenceText == nil) { out.findings[index] = finding; out.findings[index].day = mine.day }
            } else {
                if unsure, !finding.doubts.contains(.recognition) { out.findings[index] = finding; out.findings[index].day = mine.day }
                if !out.findings[index].doubts.contains(.recognition) { out.findings[index].doubts.append(.recognition) }
            }
        }
        let found = Set(out.findings.map(\.markerKey))
        out.unassigned.removeAll { $0.markerKey.map(found.contains) ?? false && !markers.contains($0.markerKey!) }
        let told = Set(out.unassigned.compactMap(\.markerKey))
        out.unassigned += b.unassigned.filter { line in line.markerKey.map { !found.contains($0) && !told.contains($0) } ?? false }
        if a.suggestedDay == nil, b.suggestedDay != nil { out.dates = b.dates }
        out.language = a.language ?? b.language
        out.severalPeople = a.severalPeople || b.severalPeople
        return out
    }
}

/// The lines of a scanned page.
struct LabScan {
    /// `guessed`: a unit was put right in a way that could have been another one.
    /// `unitGuessed`: only the spelling of a unit was, which the usual range of the marker can bear out.
    struct Line { var text: String; var words: [LabScanWord]; var guessed = false; var unitGuessed = false }
    private(set) var lines: [Line] = []

    var text: String { lines.map(\.text).joined(separator: "\n") }

    /// A sheet has a few hundred words; more than this is no sheet.
    private static let maxWords = 20_000

    init(_ words: [LabScanWord]) {
        guard words.count <= Self.maxWords else { return }
        let usable = words.filter { !$0.text.allSatisfy(\.isWhitespace) && $0.width > 0 && $0.height > 0 && [$0.x, $0.y, $0.width, $0.height].allSatisfy(\.isFinite) }
        for page in Dictionary(grouping: usable, by: \.page).sorted(by: { $0.key < $1.key }) { lines += Self.lines(page.value) }
    }

    // MARK: - Lines

    private static func median(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.sorted()[values.count / 2] }

    private static func lines(_ words: [LabScanWord]) -> [Line] {
        // Signs like "-" and "," are low; the height of print is that of words with letters or digits.
        let print = median(words.filter { $0.text.contains { $0.isLetter || $0.isNumber } }.map(\.height))
        guard print > 0 else { return [] }
        func middle(_ word: LabScanWord) -> Double { word.y + word.height / 2 }
        let lean = Self.lean(words, print: print)

        // From left to right every word joins the line that runs towards it.
        struct Open { var words: [LabScanWord]; var y: Double; var x: Double }
        var open: [Open] = []
        for word in words.sorted(by: { ($0.x, $0.y) < ($1.x, $1.y) }) {
            var best: Int?, least = print * 0.55
            for (index, line) in open.enumerated() {
                let off = abs(middle(word) - (line.y + (word.x - line.x) * lean))
                // Two words cannot stand in the same place.
                let end = line.words.last.map { $0.x + $0.width * 0.4 } ?? -.infinity
                if word.x > end, off < least { least = off; best = index }
            }
            if let best {
                // A low sign says little about where the line runs.
                let weight = word.height >= print * 0.6 ? 0.5 : 0.1
                let expected = open[best].y + (word.x - open[best].x) * lean
                open[best].y = expected + (middle(word) - expected) * weight
                open[best].x = word.x; open[best].words.append(word)
            } else { open.append(Open(words: [word], y: middle(word), x: word.x)) }
        }
        var rows = open.map { (words: $0.words, y: $0.y - $0.x * lean) }.sorted { $0.y < $1.y }
        // A word whose box is a little off opens a line of its own; there is no print half a line below the last one.
        let pitch = median(zip(rows.dropFirst(), rows).map { $0.y - $1.y }.filter { $0 > print * 0.9 })
        var k = 1
        while k < rows.count {
            let above = rows[k - 1].words, below = rows[k].words
            let apart = !above.contains { a in below.contains { a.x < $0.x + $0.width * 0.8 && $0.x < a.x + a.width * 0.8 } }
            if rows[k].y - rows[k - 1].y < min(pitch * 0.5, print), apart {
                rows[k - 1].words = (above + below).sorted { $0.x < $1.x }
                if below.count > above.count { rows[k - 1].y = rows[k].y }
                rows.remove(at: k)
            } else { k += 1 }
        }
        let lines = rows.map { line -> Line in
            var text = "", guessed = false, unitGuessed = false
            let cyrillic = line.words.contains { $0.text.unicodeScalars.filter { (0x400...0x4FF).contains($0.value) }.count >= 3 }
            for (index, var word) in line.words.enumerated() {
                // The white between two Chinese columns is taken for a quotation mark.
                let quoted = word.text.first.map { "”“„".contains($0) } ?? false
                word.text = word.text.trimmingCharacters(in: CharacterSet(charactersIn: "”“„"))
                if word.text.isEmpty { continue }
                if quoted, !text.isEmpty { text += "   " } else if index > 0 {
                    let before = line.words[index - 1], gap = word.x - before.x - before.width
                    let left = before.text.last.map(LabReport.isHan) ?? false, right = word.text.first.map(LabReport.isHan) ?? false
                    // Chinese has no spaces between words, so a smaller gap is a column there.
                    text += gap > print * (left || right ? 0.6 : 0.85) ? "   " : left && right ? "" : " "
                }
                let before = index > 0 ? line.words[index - 1] : nil
                let alone = before.map { word.x - $0.x - $0.width > print * 0.85 || $0.text.contains(where: \.isNumber) } ?? false
                if cyrillic { word.text = Self.cyrillic(word.text) }
                let printed = mended(word, alone: alone)
                text += printed.text
                if printed.guessed { if LabUnits.ids(printed.text).isEmpty { guessed = true } else { unitGuessed = true } }
            }
            text = Self.dated(text)
            if let better = named(text) { text = better; guessed = true }
            if let better = sized(text) { text = better.text; guessed = guessed || better.guessed }
            return Line(text: text, words: line.words, guessed: guessed, unitGuessed: unitGuessed)
        }
        return lines.indices.map { index in
            var line = lines[index]
            line.text = twoDates(line.text, below: index > 0 ? lines[index - 1].text : "") ?? line.text
            return line
        }
    }

    /// How much the lines run down to the right: the slope at which the words fall into the fewest rows.
    private static func lean(_ words: [LabScanWord], print: Double) -> Double {
        var best = 0.0, most = -1.0
        for step in -40...40 {
            let slope = Double(step) * 0.002
            var rows: [Int: Double] = [:]
            for word in words where word.height >= print * 0.6 { rows[Int(((word.y + word.height / 2 - word.x * slope) / (print * 0.4)).rounded()), default: 0] += 1 }
            let score = rows.values.reduce(0) { $0 + $1 * $1 } - abs(slope)
            if score > most { most = score; best = slope }
        }
        return best
    }

    // MARK: - Letters a recogniser mixes up

    /// Units as sheets print them. A word that is no unit and looks like exactly one of these was that one.
    private static let printedUnits = ["g/dl", "g/l", "mg/dl", "mg/l", "ug/dl", "ug/l", "ug/ml", "ng/ml", "ng/dl", "ng/l", "pg/ml", "mmol/l", "umol/l", "nmol/l", "pmol/l", "U/l", "IU/l", "mU/l", "mIU/l",
                                       "uIU/ml", "mmol/mol", "10^9/l", "10^12/l", "x10^9/l", "x10^12/l", "10^3/ul", "10^6/ul", "Tsd/ul", "Mio/ul", "/nl", "/pl", "/ul", "mm/h", "ml/min", "mval/l", "meq/l"]

    /// Shapes instead of letters: "g/di", "gldl" and "g/d1" have the shape of "g/dl", "Hg/l" that of "µg/l".
    private static func shape(_ text: String) -> String {
        var out = ""
        for character in LabReport.fold(text).replacingOccurrences(of: "\u{3bc}", with: "u").replacingOccurrences(of: "\u{b5}", with: "u") {
            switch character {
            case "i", "l", "1", "|", "!", "/", "\\", "[", "]", "j", "t", "}", "{", ")", "(": out.append("l")
            case "0": out.append("o")
            case "\"", "*", "a", "'", "°", "”", "“", "%": out.append("^")
            case "h", "p" where out.isEmpty: out.append("u")
            case " ", ".", ",", "_", "-": break
            default: out.append(character)
            }
        }
        return out
    }

    private static let shapes: [(unit: String, shape: String)] = printedUnits.map { ($0, shape($0)) }

    /// The unit a damaged word was, and whether its size (milli, micro) is a guess.
    static func unit(_ word: String) -> (text: String, guessed: Bool)? {
        guard (2...10).contains(word.count), word.contains(where: \.isLetter), !LabUnits.looksLikeUnit(word) || LabUnits.ids(word).isEmpty else { return nil }
        // "PLT" and "Unit" have the shape of a unit too.
        guard word.contains("/") || word.contains(where: \.isLowercase) || ["UL", "UIL", "IUL"].contains(word), LabReportWords.table.names[[LabReport.fold(word)]] == nil else { return nil }
        let wanted = shape(word)
        guard wanted.contains("l") else { return nil }
        let same = shapes.filter { $0.shape == wanted }
        let ids = Set(same.map { LabUnits.ids($0.unit) })
        if ids.count == 1, let first = same.first {
            let start = LabReport.fold(String(word.prefix(1))), printed = LabReport.fold(String(first.unit.prefix(1)))
            return (first.unit, first.unit.hasPrefix("u") || first.unit.contains("/u") && !word.lowercased().contains("u") || (start != printed && !"il|1![/\\".contains(start)))
        }
        // One letter too many or too few.
        guard same.isEmpty, wanted.count >= 4, word.contains(where: { "/|[]\\".contains($0) }) else { return nil }
        let near = shapes.filter { abs($0.shape.count - wanted.count) == 1 && oneApart($0.shape, wanted) }
        guard Set(near.map { LabUnits.ids($0.unit) }).count == 1, let first = near.first else { return nil }
        return (first.unit, true)
    }

    private static func oneApart(_ a: String, _ b: String) -> Bool {
        let long = Array(a.count > b.count ? a : b), short = Array(a.count > b.count ? b : a)
        return long.indices.contains { Array(long[..<$0] + long[($0 + 1)...]) == short }
    }

    /// Short names in Latin letters as a recogniser of Cyrillic writes them.
    private static let cyrillicCodes = ["нсв": "HGB", "нвс": "HGB", "нgв": "HGB", "ввс": "RBC", "рвс": "RBC", "ргт": "PLT", "рет": "PLT", "рет.": "PLT", "рыт": "PLT", "\\м/вс": "WBC", "\\мвс": "WBC", "мвс": "WBC", "нст": "HCT",
                                        "мсу": "MCV", "мсн": "MCH", "мснс": "MCHC", "алт": "АЛТ"]

    /// Damage with a pattern of its own. What only puts a sign back (its replacement keeps a part of the word) is no guess.
    private static let damaged: [(String, String)] = [
        // "U/l" in a small font.
        (#"^\[[89][/7]?7?[\]})/]{0,2}$"#, "U/l"), (#"(?i)^U[VIl1|/]L$"#, "U/l"), (#"^T[VIl1|]L$"#, "T/L"),
        (#"^[Гг]л$"#, "г/л"), (#"^п[/г]?/мл$"#, "пг/мл"), (#"^g/d$"#, "g/dl"),
        // The small figure of a power of ten.
        (#"(?i)^([x(]*)10[/1il|^"'*°A4]?([369]|12)/([uµyh]?l)\b"#, "$110^$2/$3"), (#"(?i)^([x(]*)10[/1il|"'*°A]\^?([369]|12)/([uµyh]?l)\b"#, "$110^$2/$3"), (#"(?i)^([x(]*)107([369])/([uµyh]?l)\b"#, "$110^$2/$3"),
        (#"(?i)^([x(]*)10[1/]([369])/([1/]?)([uµyh]?l)\b"#, "$110^$2/$4"),
        // "L)" is one stroke short of "D".
        (#"^(\([\p{L}0-9^µ]+/[mdµuy]?)[LU]?D\)?$"#, "$1L)"),
        // "ь" and "ы".
        (#"(?i)^(м?к?н?п?м?мол)[ыЫ][/]?л$"#, "$1ь/л"), (#"(?i)^(млн|тыс)/м{1,2}к{0,2}л$"#, "$1/мкл"), (#"^[EЕ][aад][/l]?[nл]$"#, "Ед/л"),
        (#"(?i)^min/([uµyh]l)$"#, "mln/$1"), (#"(?i)^tys/[iluµyh]{1,2}$"#, "tys/µl"),
        // The hydroxy group is no zero.
        (#"^(25[-(]?)[0Oo]H(\)?.*)$"#, "$1OH$2"), (#"^(LDL|HDL)C$"#, "$1-C"), 
        (#"(?i)^[hµμu]mol?[M/l]?[LV]$"#, "µmol/L"), (#"(?i)^([mnp])mol?[Ml|]?[LV]$"#, "$1mol/L"), (#"^([mun]?g)[&y/]{1,2}V?L$"#, "$1/L"), (#"^U/ML$"#, "U/L"),
        // "ммоль/л" and its relatives in Latin letters.
        (#"^[MmМм]{2}[oо][nл][bь]/[nлJ]I?$"#, "ммоль/л"), (#"^[MmМм][KkКк][MmМм][oо][nл][bь]/[nл]$"#, "мкмоль/л"), (#"^[HНн][MmМм][oо][nл][bь]/[nл]$"#, "нмоль/л"), (#"^[nп][MmМм][oо][nл][bь]/[nл]$"#, "пмоль/л"),
        (#"^([xх]?)10[°?]/([лl])$"#, "$110^9/$2"),
        (#"(?i)^mmyh$"#, "mm/h"), (#"^/[I1l]?mm[°*”"'?]$"#, "/mm3"), (#"^(\d+[.,]?\d*)?f[îiíl|]L$"#, "$1fL"),
        // A capital I is the same stroke as a small l.
        (#"^l(?=(ron|onis|nsulin|nr|gg|gm|ga)[a-zé]*$)"#, "I"),
        (#"^[(]?([A-Z]{2,5})[)]$"#, "($1)"), (#"^[(]([A-Z]{2,5})[(]?$"#, "($1)"),
    ]

    // MARK: - Names

    /// Every word of the names this reader knows with seven letters or more, and whether all names with it are of things kept.
    private static let vocabulary: Set<String> = {
        var out: Set<String> = []
        for name in Array(LabReportWords.table.names.keys) + Array(LabReportWords.others) { for word in name where word.count >= 7 { out.insert(word) } }
        return out
    }()

    /// Chinese names by their length; nil for what is no marker of this app.
    private static let han: [Int: [(name: [Character], key: String?)]] = {
        var out: [Int: [(name: [Character], key: String?)]] = [:]
        func put(_ words: [String], _ key: String?) {
            let name = Array(words.joined())
            if name.count >= 3, name.allSatisfy(LabReport.isHan) { out[name.count, default: []].append((name, key)) }
        }
        for (words, name) in LabReportWords.table.names { put(words, name.key) }
        for words in LabReportWords.others { put(words, nil) }
        return out
    }()

    /// A name with one wrong character, put right where only one known name is that close.
    private static func named(_ text: String) -> String? {
        var out = Array(text), changed = false
        for word in LabReport.words(text).reversed() where word.word.count >= 7 && !word.word.contains(where: \.isNumber) && !vocabulary.contains(word.word) && !word.word.contains(where: LabReport.isHan) {
            let near = vocabulary.filter { abs($0.count - word.word.count) <= 1 && isNear($0, word.word) }
            if near.count == 1, let one = near.first { out.replaceSubrange(word.start..<word.end, with: Array(one)); changed = true }
        }
        var i = 0
        while i < out.count {
            guard LabReport.isHan(out[i]) else { i += 1; continue }
            var end = i
            while end < out.count, LabReport.isHan(out[end]) { end += 1 }
            let run = Array(out[i..<end])
            if run.count >= 3 {
                func apart(_ name: [Character]) -> Int { zip(name, run).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) } }
                let known = (han[run.count] ?? []).map { ($0, apart($0.name)) }
                if let least = known.map(\.1).min(), least > 0, least * 3 <= run.count {
                    let near = known.filter { $0.1 == least }.map(\.0)
                    // The next best has to be further away, and nothing else may be as close.
                    if Set(near.map(\.key)).count == 1, near[0].key != nil { out.replaceSubrange(i..<end, with: near[0].name); changed = true }
                }
            }
            i = end
        }
        return changed ? String(out) : nil
    }

    /// "採檢   2026/03/12   報告   期 2026/03/13": the sign for "day" is often lost, and then two dates look like two columns.
    private static func dated(_ text: String) -> String {
        text.replacingOccurrences(of: #"(出生|采样|採樣|采集|採集|采血|採血|採檢|采检|收集|报告|報告|检验|檢驗|打印|列印|送检|送檢|接收)\s*[日口曰]?\s*期?\s*[:：]?\s*(?=(19|20)\d\d\s?[-/.年])"#, with: "$1日期: ", options: .regularExpression)
    }

    private static let aDay = #"(?:(?:19|20)\d\d|民[國国]\s?\d{2,3})\s?[-/.年]\s?\d{1,2}\s?[-/.月]\s?\d{1,2}\s?日?"#

    /// "檢 期 2026/03/12 2026/03/13" under or beside "報告日期": the day of the sample and that of the report, no columns.
    private static func twoDates(_ text: String, below: String) -> String? {
        guard let search = try? NSRegularExpression(pattern: aDay), text.count < 200 else { return nil }
        let found = search.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
        guard (2...3).contains(found.count), (text + below).contains(where: { "報报".contains($0) }), !text.contains("日期: ") || text.components(separatedBy: "日期: ").count < 3 else { return nil }
        let taken = (text + below).contains { "採采檢检收".contains($0) }
        return (taken ? "採檢日期: " : "日期: ") + found[0] + (found.count == 3 ? "\n收件日期: " + found[1] : "") + "\n報告日期: " + found[found.count - 1]
    }

    private static func isNear(_ a: String, _ b: String) -> Bool {
        // "globulin" and "globuli" differ by an ending, not by a misread letter.
        if a.hasPrefix(b) || b.hasPrefix(a) { return false }
        if a.count == b.count { return zip(a, b).reduce(0) { $0 + ($1.0 == $1.1 ? 0 : 1) } == 1 }
        return oneApart(a, b)
    }

    /// The marker a line is about.
    private static func marker(_ text: String) -> String? {
        let words = LabReport.words(text).map(\.word)
        for length in stride(from: min(LabReportWords.table.longest, words.count), to: 0, by: -1) {
            for start in 0...min(words.count - length, 4) { if let name = LabReportWords.table.names[Array(words[start..<(start + length)])] { return name.key } }
        }
        return nil
    }

    /// Units only the marker can put right: cells are counted in giga per litre, which reads like grams, and nobody measures
    /// creatinine in picomoles, which is what "µ" is often taken for.
    private static func sized(_ text: String) -> (text: String, guessed: Bool)? {
        guard ["g/l", "g/L", "T/I", "mol/", "ng/l", "pg/l", "ng/L", "pg/L"].contains(where: text.contains), let key = marker(text), let spec = LabUnits.specs[key] else { return nil }
        func turned(_ from: String, _ to: String) -> String? {
            let out = text.replacingOccurrences(of: from, with: to, options: .regularExpression)
            return out == text ? nil : out
        }
        switch spec.canonical {
        case "10^9/l": return turned(#"(?<![\p{L}\d/])g/([lL])\b"#, "G/$1").map { ($0, false) }
        case "10^12/l": return turned(#"(?<![\p{L}\d/])T/I\b"#, "T/l").map { ($0, false) }
        case "umol/l": return turned(#"(?<!\p{L})pmol/"#, "µmol/").map { ($0, false) } ?? turned(#"(?<!\p{L})mol/"#, "µmol/").map { ($0, true) }
        case "ug/l" where key == "ferritin": return turned(#"(?<!\p{L})[np]g/([lL])\b"#, "µg/$1").map { ($0, true) }
        default: return nil
        }
    }

    private static let twins: [Character: Character] = ["A": "А", "B": "В", "C": "С", "E": "Е", "H": "Н", "K": "К", "M": "М", "O": "О", "P": "Р", "T": "Т", "X": "Х", "a": "а", "c": "с", "e": "е", "n": "л", "o": "о", "p": "р", "x": "х"]

    /// "AcAT" in a Russian line: every letter has a twin in the other alphabet.
    private static func cyrillic(_ text: String) -> String {
        guard text.count >= 3, text.contains(where: { twins[$0] != nil }), LabReportWords.table.names[[LabReport.fold(text)]] == nil,
              text.allSatisfy({ twins[$0] != nil || !$0.isLetter || $0.unicodeScalars.allSatisfy { (0x400...0x4FF).contains($0.value) } }) else { return text }
        let out = String(text.map { twins[$0] ?? $0 })
        return LabReportWords.table.names[[LabReport.fold(out)]] != nil ? out : text
    }

    /// A word as it was printed, and whether that is a guess about its size.
    private static func mended(_ word: LabScanWord, alone: Bool) -> (text: String, guessed: Bool) {
        var text = word.text
        // "HbAlc": one and l are the same stroke.
        text = text.replacingOccurrences(of: #"(?i)\b(hb)?a[il|!t]c\b"#, with: "$1A1c", options: .regularExpression)
        // "4.0.10.0" is a range whose dash was taken for a point; a date has two points.
        text = text.replacingOccurrences(of: #"^([(\[]?\d{1,3}\.\d{1,2})\.(\d{1,3}\.\d{1,2}[)\]]?)$"#, with: "$1-$2", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?<=\d)[-\x{2010}-\x{2015}一~]{1,3}(?=\d)"#, with: "-", options: .regularExpression)
        if text == "O" || text == "О" { text = "0" }
        if ["一", "—-", "-—", "--", "——", "--"].contains(text) { text = "-" }
        let open = text.hasPrefix("("), core = text.trimmingCharacters(in: CharacterSet(charactersIn: "(),"))
        if open, let code = cyrillicCodes[core.lowercased()] { return ("(" + code + ")" + (text.hasSuffix(",") ? "," : ""), false) }
        if alone, ["un", "u", "ul", "Ul", "UA", "UI"].contains(text) { return ("U/l", true) }
        if text == "Het" { text = "Hct" }
        // An arrow.
        if alone, text == "T" || text == "Т" { return ("↑", true) }
        // "≥" and "≤" both turn into "=", so this range is not known.
        if text.first == "=", text.count > 1, text.dropFirst().first?.isNumber ?? false { return ("", true) }
        for (from, to) in Self.damaged {
            let better = text.replacingOccurrences(of: from, with: to, options: .regularExpression)
            if better != text { return (better, !to.contains("$")) }
        }
        if let unit = unit(text) { return (unit.text, unit.guessed) }
        return (text, false)
    }

    // MARK: - Doubts

    private static let sure = 80.0

    /// What a number that was read a little wrongly gives away: the recogniser hesitated, or the value does not fit what else
    /// stands in its row or what the marker usually is.
    func mark(_ answer: inout LabReport.Answer) {
        for index in answer.findings.indices {
            let finding = answer.findings[index]
            if !isSound(finding), !finding.doubts.contains(.recognition) { answer.findings[index].doubts.append(.recognition) }
        }
    }

    /// The word a value was read from: the surest one with its digits in its line.
    func place(of finding: LabReport.Finding) -> (line: Line, word: LabScanWord)? {
        let digits = finding.printedValue.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }
        let rows = lines.filter { $0.text == finding.line }
        let places = (rows.isEmpty ? lines : rows).flatMap { line in line.words.filter { $0.text.filter(\.isNumber).contains(digits) }.map { (line, $0) } }
        return places.first { ($0.1.confidence ?? 100) >= Self.sure }
    }

    /// The digits of a word and where its decimal sign is.
    private static func number(_ text: String) -> String {
        text.filter { $0.isNumber || $0 == "." || $0 == "," }.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    /// Whether this reading has the number of a word at its place.
    func confirms(_ word: LabScanWord) -> Bool {
        let number = Self.number(word.text)
        return lines.contains { line in
            line.words.contains { other in
                other.page == word.page && Self.number(other.text) == number && abs(other.y + other.height / 2 - word.y - word.height / 2) < max(word.height, other.height) * 0.7
                    && other.x < word.x + word.width && word.x < other.x + other.width
            }
        }
    }

    private func isSound(_ finding: LabReport.Finding) -> Bool {
        guard let place = place(of: finding), !place.line.guessed else { return false }
        // The own range of the sheet is the best witness: a lost point or a wrong first digit lands outside. A flag explains that.
        let printed = finding.referenceText.flatMap { LabReferenceRanges.range(markerKey: finding.markerKey, unit: finding.unit, referenceText: $0) }
        let general = LabReferenceRanges.range(markerKey: finding.markerKey, unit: finding.unit, referenceText: nil)
        guard let range = printed ?? general else { return false }
        // The next unit is ten or a thousand times away, and the value would not be a usual one in it.
        if place.line.unitGuessed { guard let general, general.status(of: finding.value) == .inRange else { return false } }
        if finding.bound != nil, printed == nil { return false }
        if finding.day != nil, printed == nil { return false }
        // "72" beside "13.0 - 150.0": this laboratory prints the decimals.
        if let reference = finding.referenceText, !finding.printedValue.contains(where: { ".,".contains($0) }) {
            let bounds = reference.split { !$0.isNumber && $0 != "." && $0 != "," }.filter { $0.contains(where: \.isNumber) }
            if !bounds.isEmpty, bounds.allSatisfy({ $0.dropFirst().dropLast().contains { $0 == "." || $0 == "," } }) { return false }
        }
        // "pmol" for "µmol": a unit a thousand times away from the usual one of this marker.
        if let ids = LabUnits.ids(finding.printedUnit).first, let step = LabUnits.canonical(finding.markerKey, 1, from: ids), let spec = LabUnits.specs[finding.markerKey], ids != spec.cross?.unit,
           finding.markerKey != "hba1c", spec.extra[ids] == nil, step < 0.002 || step > 500 { return false }
        let status = range.status(of: finding.value)
        guard status == .inRange || (status == .high && finding.flag == .high) || (status == .low && finding.flag == .low) else { return false }
        // Value and range can lose their points together.
        if printed != nil, let general, let usual = general.upper ?? general.lower, usual > 0, finding.value > 0, finding.bound == nil {
            guard abs(log10(finding.value / usual)) < 0.95 else { return false }
        }
        return true
    }
}
