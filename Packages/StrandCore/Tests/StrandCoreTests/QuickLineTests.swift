import StrandImport
import StrandTraining
import XCTest
@testable import StrandCore

/// "Coffee and 500 ml water" in ten languages. The phrases stand in `Phrases/`, their notation in the head of each file.
final class QuickLineTests: XCTestCase {
    /// Wednesday, 17 June 2026, 14:30 in Berlin.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }()
    private static let now = calendar.date(from: DateComponents(year: 2026, month: 6, day: 17, hour: 14, minute: 30))!

    private func read(_ text: String, _ language: String = "en", now: Date = QuickLineTests.now, pounds: Bool = false) -> QuickLine.Answer {
        QuickLine.read(text, language: language, now: now, calendar: Self.calendar, pounds: pounds)
    }

    // MARK: - Notation

    private static func number(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%g", (value * 100).rounded() / 100)
    }

    private static func shown(_ when: QuickLine.When) -> String {
        var parts: [String] = []
        if when.daysAgo == 1 { parts.append("yesterday") } else if when.daysAgo > 1 { parts.append("-\(when.daysAgo)d") }
        if let hour = when.hour, let minute = when.minute {
            if when.daysAgo == 0 { parts.append("today") }
            parts.append(String(format: "%02d:%02d", hour, minute))
        } else if let part = when.part { parts.append(part.rawValue) }
        return parts.isEmpty ? "" : " @" + parts.joined(separator: " ")
    }

    static func shown(_ answer: QuickLine.Answer) -> String {
        (answer.entries.map { entry in
            let amount = entry.amount.map(number), id = entry.id ?? ""
            var out: String
            switch entry.kind {
            case .water: out = "water " + (amount.map { $0 + "ml" } ?? "?")
            case .caffeine: out = "caffeine \(number(entry.count ?? 1)) \(id)"
            case .alcohol: out = "alcohol \(number(entry.count ?? 1)) " + (entry.id ?? "beer?")
            case .food:
                out = "food"
                if let count = entry.count, count != 1 { out += " " + number(count) }
                if let amount { out += " " + amount + (entry.unit ?? "") }
                if let kcal = entry.kcal { out += " " + number(kcal) + "kcal" }
                out += " \"\(entry.name ?? "")\""
            case .weight: out = "weight " + (amount.map { $0 + (entry.unit ?? "") } ?? "?")
            case .bodyMeasure: out = "body \(id) \(amount ?? "?")\(entry.unit ?? "")"
            case .bloodPressure: out = "bp \(amount ?? "?")/\(number(entry.second ?? 0))"
            case .pulse: out = "pulse \(amount ?? "?")"
            case .workout:
                out = "workout \(id) " + (entry.minutes.map { number($0) } ?? "?") + "min"
                if let km = entry.km { out += " \(number(km))km" }
                if let effort = entry.effort { out += " " + effort.rawValue }
            case .journal:
                if id == "caffeine", let amount { out = "caffeine \(amount)mg"; break }
                out = "journal \(id)"
                if entry.answer == false { out += " no" }
                if entry.unit == "scale", let amount { out += " \(amount)/5" } else if let amount { out += " \(amount)\(entry.unit ?? "")" }
            case .nightFeel: out = "nightfeel " + ["poor", "okay", "good"][Int(entry.amount ?? 1) - 1]
            case .fastStart: out = "fast start"
            case .fastStop: out = "fast stop"
            case .cycleStart: out = "cycle start"
            case .cannotLog: return "cannot"
            }
            return out + shown(entry.when)
        } + answer.leftover.map { "rest \"\($0)\"" }).joined(separator: " ; ")
    }

    // MARK: - Phrases

    static func phrases(_ file: String) throws -> [(language: String, said: String, expected: String)] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Phrases/\(file).txt")
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { !$0.hasPrefix("#") }.compactMap {
            let parts = $0.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            return parts.count == 3 ? (parts[0], parts[1], parts[2]) : nil
        }
    }

    private func check(_ file: String, atLeast: Int) throws {
        let phrases = try Self.phrases(file)
        XCTAssertGreaterThanOrEqual(phrases.count, atLeast)
        var right: [String: Int] = [:], all: [String: Int] = [:], wrong: [String] = []
        for phrase in phrases {
            all[phrase.language, default: 0] += 1
            let got = Self.shown(read(phrase.said, phrase.language))
            if got == phrase.expected { right[phrase.language, default: 0] += 1 } else {
                wrong.append("\(phrase.language) \"\(phrase.said)\": expected \(phrase.expected), got \(got)")
            }
        }
        print(all.keys.sorted().map { "\($0) \(right[$0] ?? 0)/\(all[$0] ?? 0)" }.joined(separator: ", "))
        XCTAssertEqual(wrong, [], "\(phrases.count - wrong.count) of \(phrases.count) right")
    }

    /// Phrases by somebody who had not seen the reader.
    func testTheBlindPhrases() throws { try check("lines-blind", atLeast: 270) }

    /// A second set, written after the reader had learned from the first.
    func testTheSecondBlindPhrases() throws { try check("lines-blind-2", atLeast: 195) }

    // MARK: - Rules

    private func shown(_ text: String, _ language: String = "en", pounds: Bool = false) -> String { Self.shown(read(text, language, pounds: pounds)) }

    func testTheExamplesOfTheTask() {
        XCTAssertEqual(shown("coffee and 500 ml water"), "caffeine 1 coffee_cup ; water 500ml")
        XCTAssertEqual(shown("weighed 81.4 this morning"), "weight 81.4kg @morning")
        XCTAssertEqual(shown("30 minutes easy bike yesterday evening"), "workout Cycling 30min easy @yesterday evening")
        XCTAssertEqual(shown("slept badly, headache"), "nightfeel poor ; journal headache")
    }

    /// A clock time is stored as said; a part of the day never becomes a clock time.
    func testTimesAreNeverMadeUp() {
        let morning = read("weighed 81.4 this morning").entries[0].when
        XCTAssertEqual(morning, .init(day: "2026-06-17", daysAgo: 0, part: .morning, precision: .part))
        XCTAssertNil(morning.at)
        let none = read("coffee").entries[0].when
        XCTAssertEqual(none.precision, .notSaid)
        XCTAssertEqual(none.at, Int(Self.now.timeIntervalSince1970))
        XCTAssertEqual(shown("coffee at 7"), "caffeine 1 coffee_cup @today 07:00")
        XCTAssertEqual(shown("coffee at 1"), "caffeine 1 coffee_cup @today 13:00")
        XCTAssertEqual(shown("coffee at 6 pm yesterday"), "caffeine 1 coffee_cup @yesterday 18:00")
        XCTAssertEqual(shown("Kaffee um halb acht", "de"), "caffeine 1 coffee_cup @today 07:30")
        XCTAssertEqual(shown("coffee two hours ago"), "caffeine 1 coffee_cup @today 12:30")
        XCTAssertEqual(shown("coffee half an hour ago"), "caffeine 1 coffee_cup @today 14:00")
        XCTAssertEqual(shown("run three days ago 30 min"), "workout Running 30min @-3d")
        XCTAssertEqual(shown("yoga on monday 45 min"), "workout Yoga 45min @-2d")
    }

    /// Nothing is logged that has not happened yet.
    func testPlansAndQuestionsAreHandedBack() {
        for line in ["coffee at 18:00", "wine this evening", "run tomorrow", "remind me to drink water", "how much water should I drink", "is coffee bad for me?",
                     "book a sauna", "I want to lose 5 kilos"] {
            let answer = read(line)
            XCTAssertEqual(answer.entries, [], line)
            XCTAssertEqual(answer.leftover, [line])
        }
        XCTAssertEqual(shown("coffee, remind me to call mum"), "caffeine 1 coffee_cup ; rest \"remind me to call mum\"")
    }

    /// After midnight it is still the evening before, as everywhere in the app.
    func testAfterMidnight() {
        let night = Self.calendar.date(from: DateComponents(year: 2026, month: 6, day: 18, hour: 0, minute: 40))!
        let beer = read("beer at 23:00", now: night).entries[0].when
        XCTAssertEqual(beer.day, "2026-06-17"); XCTAssertEqual(beer.hour, 23); XCTAssertEqual(beer.daysAgo, 0)
        XCTAssertEqual(read("wine this evening", now: night).entries[0].when.day, "2026-06-17")
        XCTAssertEqual(read("beer at 0:20", now: night).entries[0].when.day, "2026-06-17")
        XCTAssertEqual(read("beer yesterday", now: night).entries[0].when.day, "2026-06-16")
    }

    /// The clocks change at night: seven o'clock stays seven o'clock.
    func testSummerTime() {
        let sunday = Self.calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!
        let when = read("coffee at 7:00", now: sunday).entries[0].when
        XCTAssertEqual(when.at, Int(sunday.timeIntervalSince1970) - 5 * 3600)
        XCTAssertEqual(read("coffee yesterday at 7:00", now: sunday).entries[0].when.at, Int(sunday.timeIntervalSince1970) - 28 * 3600)
    }

    func testMissingAmountsAreAskedForNotFilledIn() {
        XCTAssertEqual(read("a glass of water").entries[0].missing, [.amount])
        XCTAssertEqual(read("a glass of water").entries[0].count, 1)
        XCTAssertEqual(read("beer").entries[0].missing, [.size])
        XCTAssertEqual(read("went for a run").entries[0].missing, [.minutes])
        XCTAssertEqual(read("ate a banana").entries[0].kcal, nil)
        XCTAssertEqual(read("ate a banana").entries[0].amount, nil)
        XCTAssertEqual(read("magnesium").entries[0].missing, [.amount])
    }

    /// "A few" is not one, in any language.
    func testACountThatWasNotSaidIsAskedFor() {
        for (line, language) in [("a few coffees", "en"), ("ein paar Kaffee", "de"), ("unos cafés", "es"), ("quelques cafés", "fr"), ("qualche caffè", "it"),
                                 ("alguns cafés", "pt-PT"), ("kilka kaw", "pl"), ("несколько кофе", "ru"), ("几杯咖啡", "zh"), ("幾杯咖啡", "zh-Hant")] {
            let answer = read(line, language)
            XCTAssertEqual(answer.entries.map(\.kind), [.caffeine], line)
            XCTAssertNil(answer.entries.first?.count, line)
            XCTAssertEqual(answer.entries.first?.missing, [.amount], line)
        }
        XCTAssertEqual(read("a few beers").entries.first?.missing, [.size, .amount])
        XCTAssertEqual(shown("3 coffees"), "caffeine 3 coffee_cup")
    }

    func testQuartersAndHalvesOfAnHour() {
        for (line, language) in [("an hour and a quarter of yoga", "en"), ("una hora y cuarto de yoga", "es"), ("une heure et quart de yoga", "fr"),
                                 ("un'ora e un quarto di yoga", "it"), ("uma hora e um quarto de ioga", "pt-PT")] {
            XCTAssertEqual(read(line, language).entries.first?.minutes, 75, line)
        }
        XCTAssertEqual(read("eine Dreiviertelstunde Yoga", "de").entries.first?.minutes, 45)
        XCTAssertEqual(read("一个半小时瑜伽", "zh").entries.first?.minutes, 90)
        XCTAssertEqual(read("兩個半小時瑜伽", "zh-Hant").entries.first?.minutes, 150)
    }

    /// 斤 is half a kilogram only on the mainland.
    func testAUnitWithTwoMeaningsIsNotConverted() {
        XCTAssertEqual(shown("体重130斤", "zh"), "weight 65kg")
        XCTAssertNil(read("體重130斤", "zh-Hant").entries.first?.amount)
    }

    func testTheWordThatIsBothMorningAndTomorrow() {
        XCTAssertEqual(read("morgen laufen", "de").entries, [])
        XCTAssertEqual(read("mañana correr", "es").entries, [])
        XCTAssertEqual(read("gestern Morgen Kaffee", "de").entries.first?.when.part, .morning)
        XCTAssertEqual(read("café esta mañana", "es").entries.first?.when.part, .morning)
    }

    func testUnits() {
        XCTAssertEqual(shown("weighed 181"), "weight 181kg")
        XCTAssertEqual(shown("weighed 181", pounds: true), "weight 181lb")
        XCTAssertEqual(shown("weighed 181 lb"), "weight 181lb")
        XCTAssertEqual(shown("magnesium 0.4 g"), "journal magnesium 400mg")
        XCTAssertEqual(shown("vitamin d 25 mcg"), "journal vitamin_d 1000iu")
        // Micrograms of anything else are no international units, and nothing else turns into them.
        XCTAssertEqual(read("magnesium 400 iu").entries[0].missing, [.amount])
        XCTAssertEqual(shown("water 2 litres"), "water 2000ml")
        XCTAssertEqual(shown("run 3 miles 25 min"), "workout Running 25min 4.83km")
        XCTAssertEqual(shown("mood 7 out of 10"), "cannot")
    }

    /// Nonsense and empty lines come back as they are, and no language breaks on another one's words.
    func testNothingIsForced() {
        XCTAssertEqual(read(""), .init(entries: [], leftover: []))
        XCTAssertEqual(read("  ,, and ").entries, [])
        XCTAssertEqual(shown("weighed 3"), "rest \"weighed 3\"")
        XCTAssertEqual(shown("blood pressure 80/120"), "rest \"blood pressure 80/120\"")
        XCTAssertEqual(read(String(repeating: "coffee ", count: 400)).entries, [])
        for language in ["en", "de", "es", "fr", "it", "pt-PT", "pl", "ru", "zh", "zh-Hant", "xx"] {
            for line in ["qwertz asdf", "4 8 15 16 23 42", "🙂", "½ ½ ½", "////", "12:99", "0,0,0"] {
                XCTAssertEqual(read(line, language).entries, [], "\(language) \(line)")
            }
        }
    }

    /// Every id an entry can carry exists where it is stored, in every language's table.
    func testEveryIdExists() {
        for language in ["en", "de", "es", "fr", "it", "pt", "pl", "ru", "zh"] {
            for (key, word) in QuickWord.phrases(language).all {
                switch word {
                case .journal(let id), .scale(let id):
                    let behaviour = JournalBehaviourCatalog.behaviour(id)
                    XCTAssertNotNil(behaviour, key)
                    XCTAssertNotEqual(behaviour?.kind, .derived, "\(language) \(key)")
                case .caffeine(let id), .caffeineLoosely(let id):
                    XCTAssertTrue(JournalBehaviourCatalog.behaviour("caffeine")!.presets.contains { $0.id == id }, key)
                case .sport(let id): XCTAssertTrue(WorkoutCatalog.all.contains { $0.name == id }, "\(key) \(id)")
                case .site(let id): XCTAssertTrue(MarkerCatalog.circumferenceKeys.contains(id), key)
                default: break
                }
            }
        }
    }
}
