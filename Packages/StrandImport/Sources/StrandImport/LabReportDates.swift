import Foundation

/// The dates of a sheet and what they are the date of.
struct LabReportDates {
    struct Found { var start: Int, end: Int, text: String, day: String?, alternatives: [String] }

    /// What the sheet proves about "03/04/2026": true when the day stands first.
    var dayFirst: Bool?
    /// Tomorrow, so that no time zone makes today a day to come.
    private let latest: String
    private let year: Int

    private static func regex(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }
    private static let iso = regex(#"(?<!\d)(\d{4})\s*[-/.年]\s*(\d{1,2})\s*[-/.月]\s*(\d{1,2})(?!\d)日?"#)
    /// Taiwan counts years from 1911.
    private static let taiwan = regex(#"民國\s*(\d{2,3})\s*[年./-]\s*(\d{1,2})\s*[月./-]\s*(\d{1,2})(?!\d)\s*日?"#)
    private static let numeric = regex(#"(?<![\d.,])(\d{1,2})([./-])(\d{1,2})\2(\d{4}|\d{2})(?![\d])"#)
    private static let named = regex(#"(?<!\d)(\d{1,2})(?:st|nd|rd|th)?[.\s-]*(?:de\s+)?(\p{L}{3,12})\.?[\s,-]*(?:de\s+)?(\d{4})(?!\d)"#)
    /// 14-Nov-25 and 10/Feb/2026.
    private static let short = regex(#"(?<!\d)(\d{1,2})([-/])(\p{L}{3,9})\2(\d{4}|\d{2})(?!\d)"#)
    private static let american = regex(#"(?<!\p{L})(\p{L}{3,9})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})(?!\d)"#)

    private static func matches(_ regex: NSRegularExpression, _ text: String) -> [(range: Range<String.Index>, groups: [String])] {
        regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            return (range, (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" })
        }
    }

    private static func day(_ year: Int, _ month: Int, _ day: Int) -> String? {
        guard (1900...2100).contains(year) else { return nil }
        return LabMarkerCsvImport.validDay(year: year, month: month, day: day)
    }

    /// - Parameter english: whether a sheet in this language may put the month first.
    init(_ text: String, english: Bool, now: Date) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let end = calendar.dateComponents([.year, .month, .day], from: now.addingTimeInterval(86_400))
        year = end.year ?? 2100
        latest = String(format: "%04d-%02d-%02d", year, end.month ?? 12, end.day ?? 31)
        guard english else { dayFirst = true; return }
        var first = false, second = false
        for match in Self.matches(Self.numeric, text) where match.groups[1] != "." {
            guard let a = Int(match.groups[0]), let b = Int(match.groups[2]) else { continue }
            if a > 12, b <= 12 { first = true } else if b > 12, a <= 12 { second = true }
        }
        dayFirst = first == second ? nil : first
    }

    func find(_ line: String) -> [Found] {
        var out: [Found] = []
        func add(_ range: Range<String.Index>, _ day: String?, _ alternatives: [String] = []) {
            let start = line.distance(from: line.startIndex, to: range.lowerBound), end = line.distance(from: line.startIndex, to: range.upperBound)
            guard !out.contains(where: { $0.start < end && start < $0.end }) else { return }
            // A day still to come was misread: its digits are taken off the line, but it is the date of nothing.
            let known = ([day].compactMap { $0 } + alternatives).filter { $0 <= latest }
            out.append(Found(start: start, end: end, text: String(line[range]).trimmingCharacters(in: .whitespaces), day: known.count == 1 ? known[0] : nil, alternatives: known.count > 1 ? known : []))
        }
        for match in Self.matches(Self.iso, line) {
            let n = match.groups.compactMap(Int.init)
            if n.count == 3, let day = Self.day(n[0], n[1], n[2]) { add(match.range, day) }
        }
        for match in Self.matches(Self.taiwan, line) {
            let n = match.groups.compactMap(Int.init)
            if n.count == 3, let day = Self.day(n[0] + 1911, n[1], n[2]) { add(match.range, day) }
        }
        for match in Self.matches(Self.numeric, line) {
            guard let a = Int(match.groups[0]), let b = Int(match.groups[2]), var year = Int(match.groups[3]) else { continue }
            if match.groups[3].count == 2 {
                guard match.groups[0].count == 2, match.groups[2].count == 2 else { continue }
                // "17.06.71" is 1971.
                year += year + 2000 > self.year ? 1900 : 2000
            }
            let european = Self.day(year, b, a), american = Self.day(year, a, b)
            if match.groups[1] == "." { if let european { add(match.range, european) }; continue }
            switch (european, american) {
            case (let day?, nil), (nil, let day?): add(match.range, day)
            case (let x?, let y?):
                if x == y || dayFirst == true { add(match.range, x) } else if dayFirst == false { add(match.range, y) } else { add(match.range, nil, [x, y].sorted()) }
            default: break
            }
        }
        for match in Self.matches(Self.named, line) {
            guard let d = Int(match.groups[0]), let month = LabReportWords.months[LabReport.fold(match.groups[1])], let year = Int(match.groups[2]), let day = Self.day(year, month, d) else { continue }
            add(match.range, day)
        }
        for match in Self.matches(Self.short, line) {
            guard let d = Int(match.groups[0]), let month = LabReportWords.months[LabReport.fold(match.groups[2])], let year = Int(match.groups[3]),
                  let day = Self.day(year < 100 ? (year + 2000 > self.year ? year + 1900 : year + 2000) : year, month, d) else { continue }
            add(match.range, day)
        }
        for match in Self.matches(Self.american, line) {
            guard let month = LabReportWords.months[LabReport.fold(match.groups[0])], let d = Int(match.groups[1]), let year = Int(match.groups[2]), let day = Self.day(year, month, d) else { continue }
            add(match.range, day)
        }
        return out.sorted { $0.start < $1.start }
    }

    enum Label { case collected, reported, born }

    /// Every label of a line in its order, for the dates that stand under them.
    static func labels(_ text: String) -> [Label] {
        let words = LabReport.words(text).map(\.word)
        var out: [Label] = [], at = 0
        while at < words.count {
            var best: (Label, Int)?
            for (label, list) in [(Label.collected, LabReportWords.collected), (.reported, LabReportWords.reported), (.born, LabReportWords.born)] {
                for phrase in list where at + phrase.count <= words.count && phrase.count > (best?.1 ?? 0) && Array(words[at..<(at + phrase.count)]) == phrase { best = (label, phrase.count) }
            }
            if let (label, count) = best { out.append(label); at += count } else { at += 1 }
        }
        return out
    }

    /// The label nearest before a date.
    static func label(_ text: String) -> Label? {
        // "* 17.06.1971" is how German sheets write a birthday.
        if text.trimmingCharacters(in: .whitespaces).hasSuffix("*") { return .born }
        let words = LabReport.words(text).map(\.word)
        var best: (Label, end: Int, length: Int)?
        for (label, list) in [(Label.collected, LabReportWords.collected), (.reported, LabReportWords.reported), (.born, LabReportWords.born)] {
            for phrase in list where phrase.count <= words.count {
                for from in 0...(words.count - phrase.count) where Array(words[from..<(from + phrase.count)]) == phrase {
                    let end = from + phrase.count
                    if best == nil || end > best!.end || (end == best!.end && phrase.count > best!.length) { best = (label, end, phrase.count) }
                }
            }
        }
        return best?.0
    }
}
