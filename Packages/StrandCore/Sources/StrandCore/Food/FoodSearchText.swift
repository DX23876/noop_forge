import Foundation

/// The one text normalisation the food search uses, for the index and for the query alike, so a word typed
/// matches the word stored on both platforms. Deliberately not `folding(options:)`: Foundation on Android is
/// not guaranteed to fold the same way, and a fold table written out here is.
public enum FoodSearchText {
    /// Shortest token kept. One letter matches too much to be a useful search.
    public static let minTokenLength = 2
    /// Shortest compound tail indexed ("brot" in "vollkornbrot").
    public static let minSuffixLength = 4

    /// Lower case, accents removed, ß as ss, everything that is not a letter or digit a separator.
    public static func normalised(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.utf8.count)
        for scalar in text.lowercased().unicodeScalars {
            if let folded = fold[scalar] {
                out += folded
            } else if CharacterSet.alphanumerics.contains(scalar) {
                out.unicodeScalars.append(scalar)
            } else {
                out += " "
            }
        }
        return out
    }

    /// The words of a text, in order, duplicates removed.
    public static func tokens(_ text: String) -> [String] {
        var seen = Set<String>()
        return normalised(text).split(separator: " ").map(String.init).filter {
            ($0.count >= minTokenLength || isHan($0)) && seen.insert($0).inserted
        }
    }

    /// One Chinese character is a whole word ("蛋", egg).
    private static func isHan(_ token: String) -> Bool {
        token.unicodeScalars.first.map { (0x4E00...0x9FFF).contains($0.value) } ?? false
    }

    /// Neighbouring words written together ("hafer flocken" also as "haferflocken"), because a catalogue may
    /// spell a compound apart that the wearer types as one word, or the other way round.
    public static func joinedPairs(_ text: String) -> [String] {
        let words = normalised(text).split(separator: " ").map(String.init).filter { $0.count >= minTokenLength }
        guard words.count > 1 else { return [] }
        return (0..<(words.count - 1)).map { words[$0] + words[$0 + 1] }
    }

    /// The tails of a word worth indexing for compounds, longest first, the word itself excluded.
    public static func suffixes(_ token: String) -> [String] {
        let chars = Array(token)
        guard chars.count > minSuffixLength else { return [] }
        return (1...(chars.count - minSuffixLength)).map { String(chars[$0...]) }
    }

    /// The other forms a typed word may have in the catalogue: its everyday synonym (`FoodEveryday.synonyms`) and
    /// the word without a German or English ending ("bananen", "gekochter", "eggs"), so the plural a wearer types
    /// finds the singular the catalogue holds. The word itself is not among them.
    static func variants(_ word: String) -> [String] {
        var out: [String] = []
        func add(_ next: String) { if next != word, !out.contains(next) { out.append(next) } }
        FoodEveryday.synonyms[word]?.forEach(add)
        for ending in ["en", "er", "es", "em", "n", "e", "s"] where word.hasSuffix(ending) && word.count - ending.count >= 4 {
            let stem = String(word.dropLast(ending.count))
            add(stem)
            FoodEveryday.synonyms[stem]?.forEach(add)
        }
        return out
    }

    /// Typing errors a word of this length may have and still be the same word. Short words are other words.
    static func allowedErrors(_ word: String) -> Int { word.count < 5 ? 0 : word.count < 9 ? 1 : 2 }

    /// The fewest insertions, deletions, changes and swapped neighbours that turn `word` into the beginning of
    /// `token`, so a word still being typed counts too.
    static func prefixDistance(_ word: String, _ token: String) -> Int {
        let a = Array(word.utf16), b = Array(token.utf16.prefix(word.utf16.count + 2))
        guard !a.isEmpty else { return 0 }
        var before: [Int] = [], previous = Array(0...b.count)
        for i in 1...a.count {
            var row = [i]
            row.reserveCapacity(b.count + 1)
            for j in stride(from: 1, through: b.count, by: 1) {
                var best = min(previous[j] + 1, row[j - 1] + 1, previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] { best = min(best, before[j - 2] + 1) }
                row.append(best)
            }
            before = previous
            previous = row
        }
        return previous.min() ?? a.count
    }

    /// Letters with marks, to their base letters. Covers the languages Open Food Facts has most
    /// products in; any other letter is kept as it is.
    static let fold: [Unicode.Scalar: String] = {
        let pairs: [(String, String)] = [
            ("àáâãäåāăą", "a"), ("æ", "ae"), ("çćĉċč", "c"), ("ďđ", "d"), ("èéêëēĕėęě", "e"),
            ("ĝğġģ", "g"), ("ĥħ", "h"), ("ìíîïĩīĭįı", "i"), ("ĵ", "j"), ("ķ", "k"), ("ĺļľŀł", "l"),
            ("ñńņňŉ", "n"), ("òóôõöøōŏő", "o"), ("œ", "oe"), ("ŕŗř", "r"), ("śŝşšș", "s"), ("ß", "ss"),
            ("ţťŧț", "t"), ("ùúûüũūŭůűų", "u"), ("ŵ", "w"), ("ýÿŷ", "y"), ("źżž", "z"), ("þ", "th"), ("ð", "d"), ("ё", "е"),
        ]
        var table: [Unicode.Scalar: String] = [:]
        for (letters, base) in pairs {
            for scalar in letters.unicodeScalars { table[scalar] = base }
        }
        return table
    }()
}
