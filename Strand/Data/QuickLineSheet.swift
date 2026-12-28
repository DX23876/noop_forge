import Foundation
import StrandCore
import StrandImport
import StrandTraining
import WhoopStore

/// "Type anything" as both phones draw it: one card for every entry read from the line, what a card still asks, the words
/// around it, and the storing of every kind the core can store by itself. The iPhone calls this, Android through
/// `input.cards`, `input.fill`, `input.save` and `input.undo`, so an answer means the same on both.
///
/// Nothing is stored by reading. An amount nobody said is asked, never filled in, and a time nobody said is shown as a
/// proposal the wearer can change before the yes.
///
/// Analysis migration required: no.
enum QuickLineSheet {
    // MARK: What a phone holds

    struct Units: Equatable {
        var body: UnitSystem
        var distance: UnitSystem
    }

    /// One entry with everything the wearer has added to it since. A phone keeps it and gives it back; it reads only the card.
    struct Item: Codable, Equatable {
        var entry: QuickLine.Entry
        /// The food, weighed for what was said.
        var line: FoodPhrase.Line?
        /// Foods to choose from where none was certain.
        var foods: [FoodItem] = []
        /// Unix seconds it will be stored under; nil where the store takes a day.
        var at: Int?
        /// The time was not said, so `at` is only a proposal.
        var guessedTime = false
    }

    /// Who stores it: the core here, or the phone's own function, which has more to do (Health, energy, the caffeine curve).
    enum Route: String, Codable { case core, water, caffeine, weight, food, quickFood, workout }

    struct Option: Codable, Equatable, Identifiable { var id: String; var title: String }

    struct Question: Codable, Equatable {
        /// `amount`, `size`, `minutes`, `food`.
        var field: String
        var text: String
        var options: [Option] = []
        /// The unit behind the number field; nil without a number field.
        var unit: String?
        var number = false
    }

    struct Card: Codable, Equatable {
        /// Nil for something that cannot be stored.
        var route: Route?
        var title: String
        var value: String
        /// The words it was read from.
        var from: String
        /// "Did you mean this?", or why the time is a proposal.
        var doubt: String?
        var question: Question?
        /// Why it cannot be stored.
        var refusal: String?
        /// The page that can take it instead: `medication`, `sleep`, `food`, `healthRecords`.
        var opens: String?
        /// The day it counts to, and the moment where there is one, for the phone to write in its own clock.
        var day: String
        var at: Int?
        /// No time was said: the phone writes "Now".
        var now: Bool
        /// Other foods the word can mean.
        var others: [Option] = []
        /// The private area it belongs to; while that is locked the phone shows no more than that there is an entry.
        var area: String?
        var ready: Bool { route != nil && question == nil && refusal == nil }
    }

    struct Read: Codable, Equatable { var items: [Item]; var cards: [Card]; var leftover: [String]; var words = Words() }

    /// The words around the cards, the same on both phones.
    struct Words: Codable, Equatable {
        var ask = String(localized: "What do you want to log?")
        var read = String(localized: "Read")
        var clear = String(localized: "Clear")
        var log = String(localized: "Log it")
        var leaveOut = String(localized: "Leave out")
        var when = String(localized: "When")
        var other = String(localized: "Choose another food")
        var logged = String(localized: "Logged")
        var already = String(localized: "This was logged already.")
        var undo = String(localized: "Undo")
        var failed = String(localized: "Not saved. Try again.")
        var changed = String(localized: "This entry was changed since, so it stays. Its own page can change it.")
        var endsLater = String(localized: "That workout would end in the future. Change its start.")
        var privateEntry = String(localized: "Private entry")
        var openPrivate = String(localized: "Unlock")
        var notUnderstood = String(localized: "Not understood")
        var nothing = String(localized: "Nothing here reads as something to log. Everything below can be logged by hand.")
        var askCoach = String(localized: "Ask the coach")
        /// What the button to another page says, by `Card.opens`.
        var pages = ["medication": String(localized: "Open your medicines"), "sleep": String(localized: "Add sleep"), "food": String(localized: "Search foods")]
    }

    /// The field of `fill` that takes the moment, in unix seconds, and the unit the caffeine curve counts in.
    static let timeField = "time", caffeineUnit = "mg"

    /// What a one-tap shortcut hands to the reader, in the reader's English; never shown.
    static func typed(water ml: Int) -> String { "\(ml) ml water" }
    static let typedCoffee = "1 coffee"

    /// Milligrams of a coffee or a cola whose number is known, or the ones that were said, for the caffeine curve.
    static func milligrams(_ item: Item) -> Double? {
        item.entry.kind == .journal ? item.entry.amount : preset(item.entry.id, of: "caffeine").flatMap { each in item.entry.count.map { each * $0 } }
    }

    // MARK: Reading

    static func read(_ text: String, store: WhoopStore?, language: String, units: Units, now: Date = Date(), calendar: Calendar = .current) async -> Read {
        let answer = QuickLine.read(text, language: language, now: now, calendar: calendar, pounds: units.body == .imperial)
        guard let store else {
            let items = answer.entries.map { item($0, now: now, calendar: calendar) }
            return Read(items: items, cards: items.map { card($0, units: units, language: language) }, leftover: answer.leftover)
        }
        let found = await QuickLineFood.resolve(answer, store: store, now: now, calendar: calendar)
        var items: [Item] = []
        for (index, entry) in found.answer.entries.enumerated() {
            var next = item(entry, now: now, calendar: calendar)
            next.line = found.lines[index]
            if next.line == nil { next.foods = found.foods[index] ?? [] }
            items.append(next)
        }
        var cards: [Card] = []
        for item in items { cards.append(await checked(card(item, units: units, language: language), item, store: store)) }
        return Read(items: items, cards: cards, leftover: found.answer.leftover)
    }

    /// Moves what names no time of its own to `at`, the moment tapped on the day's line (both phones). A time that was said stays.
    static func place(_ read: inout Read, at moment: Int, units: Units, language: String, now: Date = Date()) {
        for (index, item) in read.items.enumerated() where index < read.cards.count && (item.guessedTime || item.entry.when.precision == .notSaid) {
            // Something kept by the day alone moves its day; everything else gets the moment.
            if item.at == nil {
                read.items[index].entry.when.day = LogicalDay.key(Date(timeIntervalSince1970: TimeInterval(moment)))
                read.cards[index].day = read.items[index].entry.when.day
                continue
            }
            guard case .item(let next) = fill(item, field: timeField, value: String(moment), units: units, language: language, now: now) else { continue }
            read.items[index] = next
            let refusal = read.cards[index].refusal
            read.cards[index] = card(next, units: units, language: language)
            // What only the store knew still stands.
            if read.cards[index].refusal == nil { read.cards[index].refusal = refusal }
        }
    }

    /// The hour a part of the day is proposed as. Only ever shown, never stored without the wearer seeing it.
    private static let hours: [QuickLine.Part: Int] = [.morning: 8, .noon: 12, .afternoon: 15, .evening: 19, .night: 22]

    static func item(_ entry: QuickLine.Entry, now: Date, calendar: Calendar) -> Item {
        var out = Item(entry: entry, at: entry.when.at)
        // Said without a time, a workout or a sauna has just ended; what is kept is its start.
        if entry.when.precision == .notSaid, let at = entry.when.at, let minutes = span(entry) { out.at = at - Int(minutes * 60) }
        guard entry.when.at == nil, needsMoment(entry) else { return out }
        let day = StoreReader.localDay(fromKey: entry.when.day) ?? calendar.startOfDay(for: now)
        let time = calendar.dateComponents([.hour, .minute], from: now)
        let proposed = calendar.date(bySettingHour: entry.when.part.flatMap { hours[$0] } ?? time.hour ?? 12,
                                     minute: entry.when.part == nil ? time.minute ?? 0 : 0, second: 0, of: day) ?? now
        out.at = Int(min(proposed, now).timeIntervalSince1970)
        out.guessedTime = true
        return out
    }

    /// The kinds whose store wants a moment. The journal and the cycle take a day as well.
    private static func needsMoment(_ entry: QuickLine.Entry) -> Bool {
        switch entry.kind {
        case .water, .food, .weight, .bodyMeasure, .bloodPressure, .pulse, .workout, .fastStart, .fastStop: return true
        case .journal: return lasts(entry)
        case .caffeine, .alcohol, .nightFeel, .cycleStart, .cannotLog: return false
        }
    }

    /// Something with a start and a length: the journal keeps a length only behind a start.
    private static func lasts(_ entry: QuickLine.Entry) -> Bool {
        entry.kind == .workout || entry.kind == .journal && entry.id.flatMap { JournalBehaviourCatalog.behaviour($0)?.captures.contains(.duration) } == true
    }
    private static func span(_ entry: QuickLine.Entry) -> Double? {
        !lasts(entry) ? nil : entry.kind == .workout ? entry.minutes : entry.unit == "min" ? entry.amount : nil
    }

    // MARK: Answering a card

    enum Filled: Equatable { case item(Item), refused(String) }

    /// Puts what the wearer chose or typed into the entry. `field` is the question's, or `time` (unix seconds) and `other` (a
    /// food's id). A number that cannot be right comes back as a sentence.
    static func fill(_ item: Item, field: String, value: String, units: Units, language: String, now: Date = Date()) -> Filled {
        var out = item
        func outside(_ low: Double, _ high: Double, _ unit: String) -> Filled {
            .refused(String(localized: "Enter a number from \(number(low)) to \(number(high)) \(unit)."))
        }
        let typed = Double(value.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        switch (field, item.entry.kind) {
        case ("time", _):
            guard let at = typed else { return .item(item) }
            guard Int(at) <= Int(now.timeIntervalSince1970) + 60 else { return .refused(String(localized: "That moment is still to come.")) }
            out.at = Int(at); out.guessedTime = false
            out.entry.when.day = LogicalDay.key(Date(timeIntervalSince1970: at))
            out.entry.when.precision = .clock
        case ("other", .food):
            guard let line = item.line else { return .item(item) }
            out.line = line.swapped(to: value)
        case ("food", .food):
            guard let food = item.foods.first(where: { $0.id == value }) else { return .item(item) }
            out.line = FoodPhrase.Line(asking: food, word: item.entry.name ?? item.entry.text)
            out.foods = []
        case ("amount", .food):
            if let line = item.line {
                let options = FoodPortions.options(for: line.item, lastAmount: nil)
                if let index = option(value), options.indices.contains(index) {
                    out.line?.grams = options[index].amount
                    out.line?.portionLabel = portion(options[index])
                } else {
                    guard let typed, (1...5_000).contains(typed) else { return outside(1, 5_000, line.item.liquid == true ? "ml" : "g") }
                    out.line?.grams = typed; out.line?.portionLabel = nil
                }
                out.line?.assumed = false
                out.entry.missing = []
            } else {
                guard let typed, (1...10_000).contains(typed) else { return outside(1, 10_000, "kcal") }
                out.entry.kcal = typed; out.entry.missing = []
            }
        case ("amount", .water):
            let many = item.entry.count ?? 1
            let ml: Double
            if let index = option(value), waterUnits(units).quickAmounts.indices.contains(index) { ml = Double(waterUnits(units).quickAmounts[index].ml) * many }
            else {
                guard let typed else { return outside(20, 10_000, "ml") }
                ml = units.body == .imperial ? typed * WaterUnits.mlPerFluidOunce : typed
            }
            guard (20...10_000).contains(ml) else {
                return units.body == .imperial ? outside(1, 330, WaterText.unit(.fluidOunces)) : outside(20, 10_000, "ml")
            }
            out.entry.amount = ml; out.entry.unit = "ml"; out.entry.missing = []
        case ("amount", .caffeine), ("amount", .alcohol):
            guard let typed, typed > 0, typed <= 20 else { return .refused(String(localized: "Enter a number from 1 to 20.")) }
            out.entry.count = typed
            out.entry.missing.removeAll { $0 == .amount }
        case ("size", .alcohol):
            out.entry.id = value
            out.entry.missing.removeAll { $0 == .size }
        case ("amount", .weight):
            guard let typed else { return .refused(weightRange(units)) }
            let kg = units.body == .imperial ? typed / UnitFormatter.poundsPerKilogram : typed
            guard (25...400).contains(kg) else { return .refused(weightRange(units)) }
            out.entry.amount = kg; out.entry.unit = "kg"; out.entry.saidAmount = nil; out.entry.saidUnit = nil; out.entry.missing = []
        case ("minutes", _):
            guard let typed, (1...1_440).contains(typed) else { return outside(1, 1_440, "min") }
            if item.entry.kind == .workout { out.entry.minutes = typed } else { out.entry.amount = typed; out.entry.unit = "min" }
            if item.entry.when.precision == .notSaid, let at = item.entry.when.at { out.at = at - Int(typed * 60) }
            out.entry.missing.removeAll { $0 == .minutes }
        case ("amount", .journal), ("amount", .cannotLog):
            guard let id = item.entry.id, let behaviour = JournalBehaviourCatalog.behaviour(id) else { return .item(item) }
            out.entry.kind = .journal
            out.entry.answer = true
            out.entry.missing = []
            if behaviour.isFeeling {
                guard let typed, (1...5).contains(typed) else { return .item(item) }
                out.entry.amount = typed; out.entry.unit = "scale"
            } else if value != Self.noAmount {
                let many = item.entry.count ?? 1
                if let index = option(value), behaviour.presets.indices.contains(index) { out.entry.amount = behaviour.presets[index].amount * many }
                else {
                    guard let typed, typed > 0, typed <= 100_000 else { return outside(1, 100_000, behaviour.unit?.symbol ?? "") }
                    out.entry.amount = typed
                }
                out.entry.unit = behaviour.unit?.rawValue
            }
        default: return .item(item)
        }
        return .item(out)
    }

    /// "Without an amount", for a medicine or a supplement that was taken all the same.
    static let noAmount = "none"
    private static func option(_ value: String) -> Int? { value.hasPrefix("#") ? Int(value.dropFirst()) : nil }

    // MARK: The card

    static func card(_ item: Item, units: Units, language: String) -> Card {
        let entry = item.entry
        var out = Card(route: .core, title: "", value: "", from: entry.text, doubt: nil, day: entry.when.day, at: item.at,
                       now: entry.when.precision == .notSaid && item.at != nil)
        if entry.certainty == .likely { out.doubt = String(localized: "Did you mean this?") }
        else if item.guessedTime { out.doubt = String(localized: "You gave no exact time. Check it before you log.") }
        switch entry.kind {
        case .water:
            out.route = .water
            out.title = String(localized: "Water")
            if let ml = entry.amount { out.value = WaterText.drink(ml, units: waterUnits(units)) }
            else {
                out.value = entry.count.map { "\(number($0)) ×" } ?? "?"
                out.question = ask("amount", String(localized: "How much?"), waterUnits(units).quickAmounts.enumerated().map {
                    Option(id: "#\($0.offset)", title: WaterText.name($0.element.vessel) + " " + WaterText.drink(Double($0.element.ml), units: waterUnits(units)))
                }, unit: WaterText.unit(units.body == .imperial ? .fluidOunces : .millilitres), number: true)
            }
        case .caffeine:
            out.route = item.at == nil ? .core : .caffeine
            out.title = JournalBehaviourNames.name("caffeine", languageTag: language) ?? "caffeine"
            out.value = counted(entry, "caffeine", language)
            if entry.missing.contains(.amount) { out.question = ask("amount", String(localized: "How many?"), number: true) }
        case .alcohol:
            out.title = JournalBehaviourNames.name("alcohol", languageTag: language) ?? "alcohol"
            out.value = counted(entry, "alcohol", language)
            if entry.missing.contains(.size) {
                out.question = ask("size", String(localized: "Which one was it?"), (JournalBehaviourCatalog.behaviour("alcohol")?.presets ?? []).map {
                    Option(id: $0.id, title: JournalBehaviourNames.presetName($0.id, languageTag: language) ?? number($0.amount))
                })
            } else if entry.missing.contains(.amount) { out.question = ask("amount", String(localized: "How many?"), number: true) }
        case .food: food(item, &out)
        case .weight:
            out.route = .weight
            out.title = String(localized: "Weight")
            if let kg = entry.amount { out.value = UnitFormatter.massText(kg, system: units.body) }
            else { out.value = "?"; out.question = ask("amount", String(localized: "What did the scale say?"), unit: UnitFormatter.massUnit(units.body), number: true) }
        case .bodyMeasure:
            out.title = entry.id.flatMap { MarkerCatalog.definition(for: $0)?.displayName.localizedCatalogValue } ?? entry.name ?? ""
            out.value = entry.unit == "%" ? number(entry.amount ?? 0) + " %" : UnitFormatter.lengthText(entry.amount ?? 0, system: units.body)
        case .bloodPressure:
            out.title = String(localized: "Blood pressure")
            out.value = "\(number(entry.amount ?? 0))/\(number(entry.second ?? 0)) mmHg"
        case .pulse:
            out.title = String(localized: "Resting pulse")
            out.value = String(localized: "\(Int((entry.amount ?? 0).rounded())) bpm")
        case .workout:
            out.route = .workout
            out.title = WorkoutSource.localizedDisplaySport(entry.id ?? entry.name ?? "")
            let parts = [entry.minutes.map { DurationText.words($0) }, entry.km.map { UnitFormatter.distanceFromKilometers($0, system: units.distance) }]
            out.value = parts.compactMap { $0 }.joined(separator: " · ")
            if out.value.isEmpty { out.value = "?" }
            out.now = false
            if entry.missing.contains(.minutes) { out.question = ask("minutes", String(localized: "How long was it?"), unit: "min", number: true) }
        case .journal:
            journal(item, &out, language: language)
            // "80 mg caffeine at three" belongs on the curve like a coffee does.
            if entry.id == "caffeine", entry.answer != false, entry.amount != nil, entry.unit == caffeineUnit, item.at != nil { out.route = .caffeine }
        case .nightFeel:
            out.title = String(localized: "Last night")
            out.value = switch Int(entry.amount ?? 2) { case 1: String(localized: "Poorly"); case 3: String(localized: "Rested"); default: String(localized: "Okay") }
        case .fastStart: out.title = String(localized: "Start fast"); out.value = String(localized: "Fasting")
        case .fastStop: out.title = String(localized: "End fast"); out.value = String(localized: "Fasting")
        case .cycleStart:
            out.title = String(localized: "Cycle"); out.value = String(localized: "Period started")
            out.area = "cycle"
        case .cannotLog: cannot(item, &out, language: language)
        }
        // A proposal that is wrong or unasked for is no reason to doubt the time as well.
        if out.question != nil || out.refusal != nil, entry.certainty == .clear { out.doubt = nil }
        return out
    }

    private static func ask(_ field: String, _ text: String, _ options: [Option] = [], unit: String? = nil, number: Bool = false) -> Question {
        Question(field: field, text: text, options: options, unit: unit, number: number)
    }

    private static func counted(_ entry: QuickLine.Entry, _ id: String, _ language: String) -> String {
        let name = entry.id.flatMap { JournalBehaviourNames.presetName($0, languageTag: language) } ?? entry.name ?? entry.text
        guard let count = entry.count else { return name }
        let drink = abs(count - 1) < 0.001 ? name : "\(number(count)) × \(name)"
        guard id == "caffeine", let each = preset(entry.id, of: id) else { return drink }
        return drink + " · " + number(each * count) + " mg"
    }

    private static func preset(_ id: String?, of behaviour: String) -> Double? {
        JournalBehaviourCatalog.behaviour(behaviour)?.presets.first { $0.id == id }?.amount
    }

    private static func food(_ item: Item, _ out: inout Card) {
        let entry = item.entry
        out.title = String(localized: "Food")
        if let kcal = entry.kcal {
            out.route = .quickFood
            out.value = "\(entry.name ?? entry.text) · \(number(kcal)) kcal"
        } else if let line = item.line {
            out.route = .food
            out.others = line.alternatives.map { Option(id: $0.item.id, title: name($0.item)) }
            guard !line.assumed else {
                out.value = name(line.item)
                let options = FoodPortions.options(for: line.item, lastAmount: nil).prefix(6).enumerated().compactMap { index, option in
                    portion(option).map { Option(id: "#\(index)", title: $0) }
                }
                out.question = ask("amount", String(localized: "How much was it?"), options, unit: line.item.liquid == true ? "ml" : "g", number: true)
                return
            }
            let weight = number(line.grams) + (line.item.liquid == true ? " ml" : " g")
            let amount = line.portionLabel.map { $0.contains(number(line.grams)) ? $0 : "\($0) (\(weight))" } ?? weight
            out.value = "\(name(line.item)) · \(amount) · \(number((line.item.per100g.scaled(toGrams: line.grams)[.energyKcal] ?? 0).rounded())) kcal"
        } else if !item.foods.isEmpty {
            out.route = .food
            out.value = entry.name ?? entry.text
            out.question = ask("food", String(localized: "Which one was it?"), item.foods.map { Option(id: $0.id, title: name($0)) })
        } else {
            out.route = .quickFood
            out.value = entry.name ?? entry.text
            out.opens = "food"
            out.question = ask("amount", String(localized: "No food on this phone has that name. Enter its calories or search for it."), unit: "kcal", number: true)
        }
    }

    private static func name(_ food: FoodItem) -> String { food.brand.map { "\(food.name) (\($0))" } ?? food.name }

    /// A portion as the add sheet names it; nil for one that needs a word of its own.
    private static func portion(_ option: FoodPortions.Option) -> String? {
        switch option.kind {
        case .household(let label, let count): return FoodPortions.householdLabel(label, count: Double(count), grams: option.amount)
        case .serving(let label): return label.map { "\($0) (\(number(option.amount)) g)" }
        // Round amounts are typed in the field below.
        default: return nil
        }
    }

    private static func journal(_ item: Item, _ out: inout Card, language: String) {
        let entry = item.entry
        guard let id = entry.id, let behaviour = JournalBehaviourCatalog.behaviour(id) else { return }
        out.title = JournalBehaviourNames.name(id, languageTag: language) ?? entry.name ?? id
        if behaviour.category == .medication { out.area = "medication" }
        if behaviour.category == .cycle { out.area = "cycle" }
        // A plain yes belongs to the day; only what the journal keeps with a time shows one.
        if lasts(entry) { out.now = false } else if !behaviour.captures.contains(.time) { out.at = nil; out.now = false }
        if entry.answer == false { out.value = String(localized: "No") }
        else if behaviour.isFeeling { out.value = entry.amount.flatMap { JournalBehaviourNames.scaleStep(id, step: Int($0), languageTag: language) } ?? "?" }
        else if let minutes = span(entry) { out.value = DurationText.words(minutes) }
        else if let amount = entry.amount { out.value = quantity(amount, entry.unit, language) }
        else { out.value = entry.count.map { "\(number($0)) ×" } ?? String(localized: "Yes") }
        if entry.missing.contains(.minutes) { out.question = ask("minutes", String(localized: "How long was it?"), unit: "min", number: true) }
        else if entry.missing.contains(.amount) {
            out.question = ask("amount", String(localized: "How much was it?"), behaviour.presets.enumerated().map { index, preset in
                let amount = quantity(preset.amount, behaviour.unit?.rawValue, language)
                return Option(id: "#\(index)", title: JournalBehaviourNames.presetName(preset.id, languageTag: language).map { "\($0) (\(amount))" } ?? amount)
            } + [Option(id: noAmount, title: String(localized: "Without an amount"))], unit: behaviour.unit?.symbol, number: true)
        }
    }

    private static func quantity(_ amount: Double, _ unit: String?, _ language: String) -> String {
        guard let unit, let known = JournalUnit(rawValue: unit) else { return "\(number(amount)) \(unit ?? "")" }
        return "\(number(amount)) \(JournalBehaviourNames.unitName(known, count: amount, languageTag: language))"
    }

    /// Understood, and yet nothing takes it: the reason, and the page that helps.
    private static func cannot(_ item: Item, _ out: inout Card, language: String) {
        let entry = item.entry
        out.title = entry.name ?? entry.text
        out.value = entry.name ?? entry.text
        out.from = ""
        out.at = nil; out.now = false
        // A feeling named without a number: the journal's own faces are the answer.
        if let id = entry.id, JournalBehaviourCatalog.behaviour(id)?.isFeeling == true {
            out.title = JournalBehaviourNames.name(id, languageTag: language) ?? entry.name ?? id
            out.value = "?"
            out.from = entry.text
            out.question = ask("amount", String(localized: "How was it?"), JournalBook.steps(id, languageTag: language).map {
                Option(id: "\($0.value)", title: $0.emoji.isEmpty ? $0.word : "\($0.emoji) \($0.word)")
            })
            return
        }
        out.route = nil
        switch entry.id {
        case "medication":
            out.refusal = String(localized: "Forge does not know this medicine by name. Your list takes any name.")
            out.opens = "medication"; out.area = "medication"
        case "sleep_duration":
            out.refusal = String(localized: "A length alone makes no night. Add the sleep with the times you went to bed and got up.")
            out.opens = "sleep"
        case "late_meal": out.refusal = String(localized: "Late meals are read from what you eat and when. Log the food itself.")
            out.opens = "food"
        case "steps": out.refusal = String(localized: "Steps come from the strap and from Health. They cannot be typed.")
        case "temperature": out.refusal = String(localized: "The strap measures the skin at night. A temperature you took yourself has no place here yet.")
        case "calories_burned": out.refusal = String(localized: "Burned calories are worked out from your heart rate. Log the workout instead.")
        default: out.refusal = String(localized: "Forge cannot store this yet.")
        }
    }

    /// What only the store knows: a fast that already runs, a period start that is already there.
    private static func checked(_ card: Card, _ item: Item, store: WhoopStore) async -> Card {
        var out = card
        switch item.entry.kind {
        case .fastStart, .fastStop:
            let running = ((try? await store.runningFast()) ?? nil) != nil
            if running, item.entry.kind == .fastStart { out.refusal = String(localized: "A fast is already running.") }
            if !running, item.entry.kind == .fastStop { out.refusal = String(localized: "No fast is running.") }
        case .cycleStart:
            if await recentStart(store, item.entry.when.day) { out.refusal = String(localized: "A period start within ten days of that day is already logged.") }
        case .journal where out.area == "medication":
            // Ticked in one place only, or the dose stays open there and the medicine counts twice.
            let listed = (try? await MedicationJournal.covered(on: item.entry.when.day, store: store)) ?? []
            if let id = item.entry.id, listed.contains(id) {
                out.refusal = String(localized: "This is on your medicine list. Tick the dose there.")
                out.opens = "medication"
            }
        default: break
        }
        return out
    }

    private static func recentStart(_ store: WhoopStore, _ day: String) async -> Bool {
        await CycleTrackingStore.periodStarts(store: store).contains { start in CycleSnapshot.days(from: start, to: day).map { abs($0) < 10 } ?? false }
    }

    // MARK: Storing

    /// What was stored, exactly enough to take it back.
    struct Receipt: Codable, Equatable {
        var change: JournalBook.WriteChange?
        /// Millilitres added to a day, by the core (Android).
        var water: Water?
        var markers: [String] = []
        var night: Night?
        /// The fast that was started, or the one that was stopped as it ran before.
        var started: String?
        var stopped: FastingWindow?
        var period: String?
        var day: String
        /// It stood there already, so nothing was added and nothing can be taken back.
        var already = false
        struct Water: Codable, Equatable { var day: String; var ml: Double }
        struct Night: Codable, Equatable { var wakeDay: String; var before: Int? }
    }

    enum Saved: Equatable { case stored(Receipt), refused(String), failed }

    /// Stores one card the wearer said yes to. `token` is the card's own, so a second tap adds nothing. Weight, food and
    /// workouts have their own functions on each phone and are not stored here.
    static func save(_ item: Item, token: String, store: WhoopStore, deviceId: String, units: Units, language: String, now: Date = Date()) async -> Saved {
        let card = await checked(card(item, units: units, language: language), item, store: store)
        if let refusal = card.refusal { return .refused(refusal) }
        // An answer that is still open is asked, not stored without it.
        guard card.ready else { return .failed }
        let entry = item.entry, moment = item.at.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        var out = Receipt(day: entry.when.day)
        do {
            switch entry.kind {
            case .water:
                guard let ml = entry.amount, let moment else { return .failed }
                let receipt = try await QuickLog.log(store: store, id: QuickLog.water, token: token, amount: ml.rounded(), unit: "ml", at: moment)
                out.day = receipt.day; out.already = !receipt.logged
                out.water = .init(day: receipt.day, ml: ml.rounded())
            case .caffeine, .alcohol, .journal:
                return try await journalled(item, token: token, store: store, now: now)
            case .nightFeel:
                guard let feel = entry.amount else { return .failed }
                out.night = .init(wakeDay: entry.when.day, before: await SleepRating.stored(store: store, wakeDay: entry.when.day))
                try await SleepRating.save(store: store, wakeDay: entry.when.day, answer: Int(feel))
            case .bloodPressure, .pulse, .bodyMeasure:
                guard let value = entry.amount, let moment else { return .failed }
                var values = [entry.kind == .bloodPressure ? "bp_systolic" : entry.id ?? "resting_pulse": value]
                if entry.kind == .bloodPressure { values["bp_diastolic"] = entry.second }
                let rows = BodyPreparation.measurementRows(values, deviceId: deviceId, takenAt: moment, source: "manual", note: nil)
                guard !rows.isEmpty else { return .failed }
                _ = try await store.upsertLabMarkers(rows)
                out.markers = rows.map(\.id)
            case .fastStart: out.started = try await FastingTimer.start(store: store, now: item.at ?? Int(now.timeIntervalSince1970), targetMinutes: nil).id
            case .fastStop:
                guard let running = try await store.runningFast() else { return .failed }
                out.stopped = running
                _ = try await FastingTimer.stop(store: store, at: item.at ?? Int(now.timeIntervalSince1970))
            case .cycleStart:
                await CycleTrackingStore.logPeriodStart(store: store, day: entry.when.day)
                guard await CycleTrackingStore.periodStarts(store: store, from: entry.when.day, to: entry.when.day).isEmpty == false else { return .failed }
                out.period = entry.when.day
            case .weight, .food, .workout, .cannotLog: return .failed
            }
        } catch { return .failed }
        return .stored(out)
    }

    private static func journalled(_ item: Item, token: String, store: WhoopStore, now: Date) async throws -> Saved {
        let entry = item.entry
        let id = entry.kind == .caffeine ? "caffeine" : entry.kind == .alcohol ? "alcohol" : entry.id ?? ""
        let day = entry.when.day
        var amount = entry.kind == .journal ? entry.amount : preset(entry.id, of: id).flatMap { each in entry.count.map { each * $0 } }
        if entry.kind != .journal, amount == nil { return .failed }
        let scale = entry.unit == "scale" ? amount.map { Int($0) } : nil
        if scale != nil { amount = nil }
        let unit = amount == nil ? nil : entry.unit == "min" ? JournalUnit.minutes.rawValue : JournalBehaviourCatalog.behaviour(id)?.unit?.rawValue
        // A length is kept as start and end, as the journal page keeps it.
        let minutes = span(entry)
        let before = await JournalBook.ownEvents(store: store, day: day)
        let there = before.filter { $0.behaviourId == id }
        if entry.answer == false {
            // "No alcohol" after two beers were logged: the entries stay, the wearer decides.
            guard !there.contains(where: \.answer) else { return .refused(String(localized: "There is already an entry for that day. Change it in the journal.")) }
            try await JournalBook.answer(store: store, day: day, id: id, answer: false, now: now)
        } else if let at = item.at, minutes == nil {
            let receipt = try await QuickLog.log(store: store, id: id, token: token, amount: amount, unit: unit, scale: scale,
                                                 at: Date(timeIntervalSince1970: TimeInterval(at)))
            return .stored(Receipt(change: receipt.change, day: receipt.day, already: !receipt.logged))
        } else if let scale {
            try await JournalBook.answer(store: store, day: day, id: id, answer: true, scale: scale, now: now)
        } else if amount == nil, there.contains(where: \.answer) {
            return .stored(Receipt(day: day, already: true))
        } else {
            try await JournalBook.add(store: store, day: day, id: id, amount: minutes == nil ? amount : nil, unit: minutes == nil ? unit : nil,
                                      minuteOfDay: minutes == nil ? nil : minute(of: item.at, day: day), durationMinutes: minutes, now: now)
        }
        let after = await JournalBook.ownEvents(store: store, day: day)
        return .stored(Receipt(change: JournalBook.change(before: before, after: after), day: day))
    }

    /// Minutes since the day's midnight, past 1,440 for what happened after it.
    private static func minute(of at: Int?, day: String) -> Int? {
        guard let at, let midnight = StoreReader.localDay(fromKey: day) else { return nil }
        return max(0, (at - Int(midnight.timeIntervalSince1970)) / 60)
    }

    /// Takes one stored card back. False when it was changed since.
    static func undo(_ receipt: Receipt, store: WhoopStore) async -> Bool {
        do {
            if let change = receipt.change { return try await JournalBook.undo(change, store: store) }
            if let water = receipt.water {
                // Added to the day's total, so the same amount goes from it; other glasses stay.
                _ = try await store.addToMetricSeries(-water.ml, day: water.day, key: HydrationRead.manualKey, deviceId: HydrationRead.sourceId, onceFor: UUID().uuidString)
                return true
            }
            if let night = receipt.night { try await SleepRating.save(store: store, wakeDay: night.wakeDay, answer: night.before); return true }
            if let id = receipt.started { return await FastingTimer.delete(store: store, id: id) }
            if let fast = receipt.stopped {
                // Another fast may have begun since; then this one stays ended.
                guard try await store.runningFast() == nil else { return false }
                try await store.saveFastingWindow(fast)
                return true
            }
            if let day = receipt.period {
                return (try await store.deleteMetricSeriesPoint(deviceId: CycleTrackingStore.sourceId, day: day, key: CycleTrackingStore.periodStartKey)) != 0
            }
            guard !receipt.markers.isEmpty else { return false }
            var all = true
            for id in receipt.markers where try await store.deleteLabMarker(id: id) == false { all = false }
            return all
        } catch { return false }
    }

    // MARK: Words

    static func waterUnits(_ units: Units) -> WaterUnits { WaterUnits(stored: units.body.rawValue) }

    static func weightRange(_ units: Units) -> String {
        String(localized: "Enter a weight from \(UnitFormatter.massText(25, system: units.body, maxDigits: 0)) to \(UnitFormatter.massText(400, system: units.body, maxDigits: 0)).")
    }

    static func number(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1)).grouping(.never)) }
}
