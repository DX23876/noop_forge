import Foundation

// i18n: table

/// Number words of the app's languages, below one thousand and the thousands themselves. Digits are read by
/// `SpokenText`; this only knows what is written out.
///
/// Analysis migration required: no. Nothing here is stored.
struct SpokenNumberWords: Sendable {
    /// Whole phrases below one hundred, or below one thousand where the language writes them as one word.
    var phrases: [String: Double] = [:]
    /// Hundreds that can be followed by a phrase below one hundred.
    var hundreds: [String: Double] = [:]
    /// Words allowed between a hundred and what follows it.
    var joiners: Set<String> = []
    /// Words that multiply by a thousand what stands before them, or are a thousand on their own.
    var thousands: Set<String> = []
    /// Words that are "one" and also an article. They count only where a unit follows.
    var weakOnes: Set<String> = []
    /// "point", "Komma".
    var decimals: Set<String> = []
    /// "and a half", after a number or after its unit.
    var halves: Set<String> = []
    /// Longest phrase in words.
    var longest = 1

    static func words(_ language: String) -> SpokenNumberWords { tables[SpokenText.code(language)] ?? tables["en"]! }

    private static let tables: [String: SpokenNumberWords] = [
        "en": english, "de": german, "es": spanish, "fr": french, "it": italian, "pt": portuguese, "pl": polish,
        "ru": russian, "zh": SpokenNumberWords(),
    ]

    // MARK: - Building

    private static func folded(_ list: String) -> [[String]] {
        list.split(separator: " ").map { $0.split(separator: "/").map { SpokenText.fold(String($0)) } }
    }

    /// Languages that say tens, a joining word and units: `tens` starts at twenty, `low` at zero.
    private static func spaced(low: String, tens: String, between: [String], hundreds: String, joiners: [String],
                               firstTens: Int = 20) -> SpokenNumberWords {
        var out = SpokenNumberWords()
        let small = folded(low)
        for (value, ways) in small.enumerated() { for way in ways { out.phrases[way] = Double(value) } }
        for (index, ways) in folded(tens).enumerated() {
            let ten = firstTens + index * 10
            for way in ways {
                out.phrases[way] = Double(ten)
                for unit in 1...9 {
                    for unitWay in small[unit] {
                        for gap in between { out.phrases[way + gap + unitWay] = Double(ten + unit) }
                    }
                }
            }
        }
        for (index, ways) in folded(hundreds).enumerated() { for way in ways { out.hundreds[way] = Double((index + 1) * 100) } }
        out.joiners = Set(joiners)
        return out
    }

    private func finished(thousands: String, weak: String, decimals: String, halves: [String],
                          extra: [String: Double] = [:]) -> SpokenNumberWords {
        var out = self
        func set(_ text: String) -> Set<String> { Set(text.split(separator: " ").map { SpokenText.fold(String($0)) }) }
        out.thousands = set(thousands); out.weakOnes = set(weak); out.decimals = set(decimals)
        out.halves = Set(halves.map(SpokenText.foldPhrase))
        for (key, value) in extra { out.phrases[SpokenText.foldPhrase(key)] = value }
        out.longest = (Array(out.phrases.keys) + Array(out.hundreds.keys) + Array(out.halves))
            .map { $0.split(separator: " ").count }.max() ?? 1
        return out
    }

    // MARK: - Languages

    private static let english: SpokenNumberWords = {
        var out = spaced(low: "zero/oh one two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen",
                         tens: "twenty thirty forty/fourty fifty sixty seventy eighty ninety", between: [" "],
                         hundreds: "hundred", joiners: ["and"])
        out.phrases["oh"] = nil
        for (index, word) in ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine"].enumerated() {
            out.hundreds[word + " hundred"] = Double((index + 1) * 100)
        }
        out.hundreds["a hundred"] = 100
        return out.finished(thousands: "thousand", weak: "a an", decimals: "point",
                            halves: ["and a half", "and half", "and one half"])
    }()

    private static let german: SpokenNumberWords = {
        let units = ["", "ein", "zwei", "drei", "vier", "fünf", "sechs", "sieben", "acht", "neun"]
        let teens = ["zehn", "elf", "zwölf", "dreizehn", "vierzehn", "fünfzehn", "sechzehn", "siebzehn", "achtzehn", "neunzehn"]
        let tens = ["", "", "zwanzig", "dreißig", "vierzig", "fünfzig", "sechzig", "siebzig", "achtzig", "neunzig"]
        func below(_ n: Int) -> [String] {
            switch n {
            case 0: return [""]
            case 1: return ["eins", "ein"]
            case 2: return ["zwei", "zwo"]
            case 3..<10: return [units[n]]
            case 10..<20: return [teens[n - 10]]
            default:
                let ten = tens[n / 10]
                return n % 10 == 0 ? [ten] : [units[n % 10] + "und" + ten]
            }
        }
        var out = SpokenNumberWords()
        func add(_ word: String, _ value: Int) {
            let key = SpokenText.fold(word)
            guard !key.isEmpty else { return }
            out.phrases[key] = Double(value)
            // The commonest slip in writing them.
            if key.contains("achtzig") { add(word.replacingOccurrences(of: "achtzig", with: "achzig"), value) }
            // "zweiundachtzigeinhalb": the half is part of the word.
            out.phrases[SpokenText.fold((word.hasSuffix("eins") ? String(word.dropLast()) : word) + "einhalb")] = Double(value) + 0.5
        }
        for n in 0..<100 {
            for low in below(n) {
                add(low, n)
                for hundred in 1...9 {
                    let heads = hundred == 1 ? ["hundert", "einhundert"] : [units[hundred] + "hundert"]
                    for head in heads { add(head + low, hundred * 100 + n) }
                }
            }
        }
        for n in 1...9 { add(units[n] + "tausend", n * 1000) }
        for n in 1...9 { add("tausend" + units[n] + "hundert", 1000 + n * 100); add("eintausend" + units[n] + "hundert", 1000 + n * 100) }
        for n in 11...19 { add(teens[n - 10] + "hundert", n * 100) }
        out.phrases["null"] = 0
        out.phrases["anderthalb"] = 1.5
        out.phrases["ein"] = nil
        return out.finished(thousands: "tausend", weak: "ein eine einen einer einem", decimals: "komma punkt",
                            halves: ["und ein halb", "und ein halbes", "und eine halbe", "ein halb"])
    }()

    private static let spanish: SpokenNumberWords = {
        var out = spaced(low: "cero uno/una/un dos tres cuatro cinco seis siete ocho nueve diez once doce trece catorce quince dieciséis diecisiete dieciocho diecinueve veinte veintiuno/veintiún/veintiuna veintidós veintitrés veinticuatro veinticinco veintiséis veintisiete veintiocho veintinueve",
                         tens: "treinta cuarenta cincuenta sesenta setenta ochenta noventa", between: [" y ", " "],
                         hundreds: "cien/ciento doscientos/doscientas trescientos/trescientas cuatrocientos/cuatrocientas quinientos/quinientas seiscientos/seiscientas setecientos/setecientas ochocientos/ochocientas novecientos/novecientas",
                         joiners: [], firstTens: 30)
        for word in ["un", "una"] { out.phrases[word] = nil }
        return out.finished(thousands: "mil", weak: "un una", decimals: "coma punto", halves: ["y medio", "y media"])
    }()

    private static let french: SpokenNumberWords = {
        let low = "zéro un/une deux trois quatre cinq six sept huit neuf dix onze douze treize quatorze quinze seize dix_sept dix_huit dix_neuf"
        var out = spaced(low: low, tens: "vingt trente quarante cinquante soixante septante huitante/octante nonante",
                         between: [" ", " et "], hundreds: "cent", joiners: [])
        let small = folded(low).map { $0.map { $0.replacingOccurrences(of: "_", with: " ") } }
        out.phrases = out.phrases.reduce(into: [:]) { $0[$1.key.replacingOccurrences(of: "_", with: " ")] = $1.value }
        for (value, ways) in small.enumerated() where value > 0 {
            for way in ways {
                if value >= 10 { out.phrases["soixante " + way] = Double(60 + value); out.phrases["soixante et " + way] = Double(60 + value) }
                out.phrases["quatre vingt " + way] = Double(80 + value)
                out.phrases["quatre vingts " + way] = Double(80 + value)
            }
        }
        out.phrases["quatre vingt"] = 80; out.phrases["quatre vingts"] = 80
        for (index, word) in ["deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf"].enumerated() {
            out.hundreds[word + " cent"] = Double((index + 2) * 100); out.hundreds[word + " cents"] = Double((index + 2) * 100)
        }
        for word in ["un", "une"] { out.phrases[word] = nil }
        return out.finished(thousands: "mille", weak: "un une", decimals: "virgule point", halves: ["et demi", "et demie"])
    }()

    private static let italian: SpokenNumberWords = {
        let units = ["", "uno", "due", "tre", "quattro", "cinque", "sei", "sette", "otto", "nove"]
        let teens = ["dieci", "undici", "dodici", "tredici", "quattordici", "quindici", "sedici", "diciassette", "diciotto", "diciannove"]
        let tens = ["", "", "venti", "trenta", "quaranta", "cinquanta", "sessanta", "settanta", "ottanta", "novanta"]
        func below(_ n: Int) -> String {
            switch n {
            case 0..<10: return units[n]
            case 10..<20: return teens[n - 10]
            default:
                let ten = tens[n / 10], unit = units[n % 10]
                return (n % 10 == 1 || n % 10 == 8 ? String(ten.dropLast()) : ten) + unit
            }
        }
        var out = SpokenNumberWords()
        for n in 1..<100 {
            out.phrases[below(n)] = Double(n)
            if n > 20, n % 10 == 1 { out.phrases[String(below(n).dropLast())] = Double(n) }
            for hundred in 1...9 {
                let head = hundred == 1 ? "" : units[hundred]
                out.phrases[head + "cento" + below(n)] = Double(hundred * 100 + n)
                if below(n).hasPrefix("ott") { out.phrases[head + "cent" + below(n)] = Double(hundred * 100 + n) }
            }
        }
        for hundred in 1...9 { out.hundreds[(hundred == 1 ? "" : units[hundred]) + "cento"] = Double(hundred * 100) }
        for n in 2...9 { out.phrases[units[n] + "mila"] = Double(n * 1000) }
        out.phrases["zero"] = 0
        for hundred in 1...9 { out.phrases["mille" + (hundred == 1 ? "" : units[hundred]) + "cento"] = Double(1000 + hundred * 100) }
        return out.finished(thousands: "mille mila", weak: "un una", decimals: "virgola punto", halves: ["e mezzo", "e mezza"])
    }()

    private static let portuguese: SpokenNumberWords = {
        var out = spaced(low: "zero um/uma dois/duas três quatro cinco seis/meia_dúzia sete oito nove dez onze doze treze catorze/quatorze quinze dezasseis/dezesseis dezassete/dezessete dezoito dezanove/dezenove",
                         tens: "vinte trinta quarenta cinquenta sessenta setenta oitenta noventa", between: [" e ", " "],
                         hundreds: "cem/cento duzentos/duzentas trezentos/trezentas quatrocentos/quatrocentas quinhentos/quinhentas seiscentos/seiscentas setecentos/setecentas oitocentos/oitocentas novecentos/novecentas",
                         joiners: ["e"])
        for word in ["um", "uma", "meia_duzia"] { out.phrases[word] = nil }
        return out.finished(thousands: "mil", weak: "um uma", decimals: "vírgula ponto", halves: ["e meio", "e meia"],
                            extra: ["meia dúzia": 6])
    }()

    private static let polish: SpokenNumberWords = spaced(
        low: "zero jeden/jedna/jedno/jedną/jednej/jednego dwa/dwie/dwóch trzy/trzech cztery/czterech pięć/pięciu sześć/sześciu siedem/siedmiu osiem/ośmiu dziewięć/dziewięciu dziesięć/dziesięciu jedenaście/jedenastu dwanaście/dwunastu trzynaście/trzynastu czternaście/czternastu piętnaście/piętnastu szesnaście/szesnastu siedemnaście/siedemnastu osiemnaście/osiemnastu dziewiętnaście/dziewiętnastu",
        tens: "dwadzieścia/dwudziestu trzydzieści/trzydziestu czterdzieści/czterdziestu pięćdziesiąt/pięćdziesięciu sześćdziesiąt/sześćdziesięciu siedemdziesiąt/siedemdziesięciu osiemdziesiąt/osiemdziesięciu dziewięćdziesiąt/dziewięćdziesięciu",
        between: [" "], hundreds: "sto/stu dwieście/dwustu trzysta/trzystu czterysta/czterystu pięćset/pięciuset sześćset/sześciuset siedemset/siedmiuset osiemset/ośmiuset dziewięćset/dziewięciuset",
        joiners: []).finished(thousands: "tysiąc tysiące tysięcy", weak: "", decimals: "przecinek kropka", halves: ["i pół"],
                              extra: ["półtora": 1.5, "półtorej": 1.5, "setka": 100, "setkę": 100, "setki": 100, "pięćdziesiątka": 50, "pięćdziesiątkę": 50, "sześćdziesiątka": 60, "sześćdziesiątkę": 60, "siedemdziesiątka": 70, "siedemdziesiątkę": 70, "osiemdziesiątka": 80, "osiemdziesiątkę": 80, "dziewięćdziesiątka": 90, "dziewięćdziesiątkę": 90])

    private static let russian: SpokenNumberWords = spaced(
        low: "ноль/нуль один/одна/одну/одно/одного/одной два/две/двух три/трёх четыре/четырёх пять/пяти шесть/шести семь/семи восемь/восьми девять/девяти десять/десяти одиннадцать/одиннадцати двенадцать/двенадцати тринадцать/тринадцати четырнадцать/четырнадцати пятнадцать/пятнадцати шестнадцать/шестнадцати семнадцать/семнадцати восемнадцать/восемнадцати девятнадцать/девятнадцати",
        tens: "двадцать/двадцати тридцать/тридцати сорок/сорока пятьдесят/пятидесяти шестьдесят/шестидесяти семьдесят/семидесяти восемьдесят/восьмидесяти девяносто/девяноста",
        between: [" "], hundreds: "сто/ста двести/двухсот триста/трёхсот четыреста/четырёхсот пятьсот/пятисот шестьсот/шестисот семьсот/семисот восемьсот/восьмисот девятьсот/девятисот",
        joiners: []).finished(thousands: "тысяча тысячу тысячи тысяч", weak: "", decimals: "запятая точка", halves: ["с половиной"],
                              extra: ["полтора": 1.5, "полторы": 1.5, "сотка": 100, "сотку": 100, "сотки": 100, "полтинник": 50, "стольник": 100, "тройка": 3, "тройку": 3, "троечка": 3, "троечку": 3, "четвёрка": 4, "четвёрку": 4, "четвёрочку": 4, "пятёрочка": 5, "пятёрочку": 5, "пятёрка": 5, "пятёрку": 5, "шестёрка": 6, "шестёрку": 6, "семёрка": 7, "семёрку": 7, "восьмёрка": 8, "восьмёрку": 8, "девятка": 9, "девятку": 9, "десятка": 10, "десятку": 10, "двадцатка": 20, "двадцатку": 20, "тридцатка": 30, "тридцатку": 30, "стольника": 100, "полтос": 50])

    // MARK: - Chinese numerals

    static let hanDigits: [Character: Double] = ["零": 0, "〇": 0, "一": 1, "二": 2, "两": 2, "兩": 2, "三": 3, "四": 4,
                                                 "五": 5, "六": 6, "七": 7, "八": 8, "九": 9]
    static let hanScales: [Character: Double] = ["十": 10, "百": 100, "千": 1000, "万": 10_000, "萬": 10_000]

    /// The number that starts at the first character and how many characters it takes. "一百四" is 140 and "两百五" 250:
    /// a digit straight after a hundred or a thousand counts in the next lower place.
    static func han(_ characters: ArraySlice<Character>) -> (value: Double, length: Int)? {
        var total = 0.0, section = 0.0, digit: Double?, scale = 0.0, zero = false, length = 0
        for character in characters {
            if let value = hanDigits[character] {
                // Two digits in a row ("一二") are not one number, except "零" as a place holder.
                if let digit, digit > 0 { break }
                zero = value == 0 && length > 0
                digit = value
                if value > 0, scale > 0 { zero = zero || false }
            } else if let place = hanScales[character] {
                if place == 10_000 { total = (total + section + (digit ?? 0)) * place; section = 0 }
                else { section += (digit ?? 1) * place }
                scale = place; digit = nil; zero = false
            } else { break }
            length += 1
        }
        guard length > 0 else { return nil }
        var value = total + section + (digit ?? 0)
        let read = characters.prefix(length)
        if let digit, digit > 0, scale >= 100, !read.contains(where: { $0 == "零" || $0 == "〇" }) {
            value += digit * scale / 10 - digit
        }
        // Decimals: 点 and digits one by one. "八点" alone is a time of day and stays outside.
        let rest = characters.dropFirst(length)
        if let point = rest.first, point == "点" || point == "點" {
            var place = 0.1, taken = 0
            for character in rest.dropFirst() {
                guard let digit = hanDigits[character] else { break }
                value += digit * place; place /= 10; taken += 1
            }
            // "七十七点五八下" are 77.5 for eight: a second decimal right before "times" is the count.
            if taken > 1, let next = rest.dropFirst(taken + 1).first, "下个個次回".contains(next), let last = rest.dropFirst(taken).first.flatMap({ hanDigits[$0] }) {
                value -= last * place * 10; taken -= 1
            }
            if taken > 0 { value = (value * 10_000).rounded() / 10_000; length += taken + 1 }
        }
        return (value, length)
    }
}
