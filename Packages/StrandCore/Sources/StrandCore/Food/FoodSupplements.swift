import Foundation
import WhoopStore

// FoodSupplements.swift — supplements with the nutrients their labels state (2026-12-27).
//
// A supplement counts in the nutrient report and nowhere else: not in energy, not in the logged days, not in the
// nutrition score, which is about food. The report says which part came from it. Three sources, one reader
// (`entries(store:from:to:)`), so the page, the chart, the PDF and the coach's text cannot disagree:
//
// - the wearer's own products, one tap a day (`supplementIntake`);
// - the journal's magnesium, zinc, iron and vitamin D answers with an amount, for days without an own product that
//   brings the same nutrient, so one capsule kept in both places counts once.
//
// In return a product taken answers the journal's question (`JournalSources.supplementEvents`).
//
// Analysis migration required: no. The report is worked out when it is opened.

public enum FoodSupplements {
    /// What a label of a supplement can state, in the order the edit page lists it. EPA stands for EPA plus DHA, as
    /// everywhere else. Energy, protein and carbohydrate belong to food: a protein powder is logged as one.
    public static let nutrients: [FoodNutrient] = [
        .vitaminDUg, .magnesiumMg, .zincMg, .ironMg, .vitaminB12Ug, .folateUg, .epaG, .iodineUg, .calciumMg, .vitaminCMg,
        .vitaminAUg, .vitaminEMg, .vitaminKUg, .thiaminMg, .riboflavinMg, .niacinMg, .vitaminB6Mg, .pantothenicMg, .biotinUg,
        .potassiumMg, .phosphorusMg, .copperMg, .manganeseMg, .fiberG,
    ]

    /// Usual sizes offered as one tap on a new product. The amount is on the chip, so choosing one is reading the label.
    public struct Preset: Equatable, Sendable, Codable, Identifiable {
        public var nutrient: FoodNutrient
        public var amount: Double
        public var id: String { "\(nutrient.rawValue):\(amount)" }
    }
    public static let presets: [Preset] = [
        .init(nutrient: .vitaminDUg, amount: 25), .init(nutrient: .vitaminDUg, amount: 50),
        .init(nutrient: .magnesiumMg, amount: 200), .init(nutrient: .magnesiumMg, amount: 300),
        .init(nutrient: .zincMg, amount: 10), .init(nutrient: .ironMg, amount: 14),
        .init(nutrient: .iodineUg, amount: 150), .init(nutrient: .folateUg, amount: 400),
    ]

    // MARK: Typing one

    /// A unit an amount can be typed in. The first of a nutrient is the one labels use most.
    public struct Unit: Equatable, Sendable, Codable {
        public var name: String
        /// How many of it make one of the stored unit.
        public var perStored: Double
    }

    /// International units: 40 to the microgram of vitamin D, 3.33 to the microgram of retinol.
    public static func units(_ nutrient: FoodNutrient) -> [Unit] {
        let own = FoodNutrientTargets.inputUnit(nutrient)
        let plain = Unit(name: own.name, perStored: own.perStored)
        switch nutrient {
        case .vitaminDUg: return [Unit(name: "IU", perStored: 40), plain]
        case .vitaminAUg: return [plain, Unit(name: "IU", perStored: 1 / 0.3)]
        default: return [plain]
        }
    }

    /// The typed text as a stored amount, nil when it is no positive number.
    public static func amount(typed text: String, _ nutrient: FoodNutrient, unit: Int = 0) -> Double? {
        let all = units(nutrient)
        guard all.indices.contains(unit), let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              value.isFinite, value > 0 else { return nil }
        return value / all[unit].perStored
    }

    // MARK: Products and what was taken

    /// One row of the day's card.
    public struct Row: Equatable, Sendable, Codable, Identifiable {
        public var id: String
        public var name: String
        public var doseLabel: String?
        public var perDose: FoodNutrientValues
        /// Doses taken on the day, 0 for none.
        public var doses: Double
        /// False for something taken that day whose product was deleted since.
        public var listed: Bool
        /// The medication list asks for it that day, and a tick there counts here: the row asks for nothing itself.
        public var onMedicationList = false
    }

    /// The products with what was taken of each on `day`.
    public static func day(store: WhoopStore, _ day: String) async -> [Row] {
        let products = (try? await store.supplements()) ?? []
        let taken = Dictionary(grouping: (try? await store.supplementIntakes(from: day, to: day)) ?? [], by: \.supplementId)
        func doses(_ id: String) -> Double { (taken[id] ?? []).reduce(0) { $0 + $1.doses } }
        let asked = await onMedicationList(products, day: day, store: store)
        let known = Set(products.map(\.id))
        let gone = taken.filter { !known.contains($0.key) }.compactMap { $0.value.last }.sorted { $0.takenAt < $1.takenAt }
        return products.map { Row(id: $0.id, name: $0.name, doseLabel: $0.doseLabel, perDose: $0.perDose, doses: doses($0.id), listed: true,
                                  onMedicationList: asked.contains($0.id)) }
            + gone.map { last in
                Row(id: last.supplementId, name: last.name, doseLabel: nil, perDose: last.totals.mapValues { $0 / last.doses },
                    doses: doses(last.supplementId), listed: false)
            }
    }

    /// Keeps a product. `id` nil adds a new one. Only nutrients a supplement can state are kept; nil when the name or
    /// every amount is missing.
    @discardableResult
    public static func save(store: WhoopStore, id: String?, name: String, doseLabel: String?, perDose: FoodNutrientValues,
                            now: Date = Date()) async -> Supplement? {
        let stamp = Int(now.timeIntervalSince1970)
        let known = Set(nutrients.map(\.rawValue))
        let old = id == nil ? nil : ((try? await store.supplements()) ?? []).first { $0.id == id }
        let label = doseLabel?.trimmingCharacters(in: .whitespacesAndNewlines)
        let made = Supplement(id: old?.id ?? UUID().uuidString, name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                              doseLabel: label?.isEmpty == false ? label : nil, perDose: perDose.filter { known.contains($0.key) && $0.value > 0 },
                              createdAt: old?.createdAt ?? stamp, updatedAt: stamp)
        return (try? await store.saveSupplement(made)) == true ? made : nil
    }

    /// Notes `doses` of a product as taken on `day`: now on today, at midday on another day. `onlyFirst` adds nothing
    /// when something of it was taken that day. Nil when nothing was noted.
    @discardableResult
    public static func take(store: WhoopStore, id: String, day: String, doses: Double = 1, onlyFirst: Bool = false,
                            now: Date = Date()) async -> SupplementIntake? {
        guard let product = ((try? await store.supplements()) ?? []).first(where: { $0.id == id }) else { return nil }
        return await take(store: store, product, day: day, doses: doses, onlyFirst: onlyFirst, now: now)
    }

    /// One dose of every product nothing was taken of on `day`, for the card's "All taken". Answers what it added.
    @discardableResult
    public static func takeAll(store: WhoopStore, day: String, now: Date = Date()) async -> [SupplementIntake] {
        var out: [SupplementIntake] = []
        let products = (try? await store.supplements()) ?? [], asked = await onMedicationList(products, day: day, store: store)
        for product in products where !asked.contains(product.id) {
            if let intake = await take(store: store, product, day: day, doses: 1, onlyFirst: true, now: now) { out.append(intake) }
        }
        return out
    }

    private static func take(store: WhoopStore, _ product: Supplement, day: String, doses: Double, onlyFirst: Bool, now: Date) async -> SupplementIntake? {
        let at = LogicalDay.key(now) == day ? now : midday(day) ?? now
        let intake = SupplementIntake(id: UUID().uuidString, supplementId: product.id, name: product.name, day: day,
                                      takenAt: Int(at.timeIntervalSince1970), doses: doses, totals: product.perDose.mapValues { $0 * doses })
        return (try? await store.saveSupplementIntake(intake, onlyFirst: onlyFirst)) == true ? intake : nil
    }

    /// "All taken" is offered from two open products on: for one, its own box is as quick.
    public static func offersAll(_ rows: [Row]) -> Bool { rows.filter { $0.listed && !$0.onMedicationList && $0.doses == 0 }.count >= 2 }

    // MARK: Asked for once

    /// Intakes a tick in the medication list wrote (`MedicationJournal.answer`).
    static let medicationPrefix = "medication:"

    /// What a name says without its strength: "Vitamin D3 1000 IU" and "vitamin d3" are one thing.
    static func plainName(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
            .replacingOccurrences(of: #"\s*\d+([.,]\d+)?\s*(mg|g|µg|μg|mcg|iu|ie|i\.\s?e\.|ui|ml)(?![\p{L}\d]).*$"#, with: "", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// The products the medication list also holds under the same name and asks for on `day`.
    static func onMedicationList(_ products: [Supplement], day: String, store: WhoopStore) async -> Set<String> {
        guard !products.isEmpty, let listed = try? await store.medications(), !listed.isEmpty else { return [] }
        let names = Set(listed.filter { $0.startDay <= day && ($0.endDay.map { $0 >= day } ?? true) }.map { plainName($0.name) })
        return Set(products.filter { names.contains(plainName($0.name)) }.map(\.id))
    }

    /// One dose ticked in the medication list as an intake of the product with the same name, so its nutrients count; nil
    /// without such a product, or when a dose was already marked on the Nutrition page that day.
    static func intake(ticked id: String, medication: Medication, day: String, at: Int, products: [Supplement], store: WhoopStore) async -> SupplementIntake? {
        guard let product = products.first(where: { plainName($0.name) == plainName(medication.name) }) else { return nil }
        let there = (try? await store.supplementIntakes(from: day, to: day)) ?? []
        guard !there.contains(where: { $0.supplementId == product.id && !$0.id.hasPrefix(medicationPrefix) }) else { return nil }
        return SupplementIntake(id: id, supplementId: product.id, name: product.name, day: day, takenAt: at, doses: 1, totals: product.perDose)
    }

    /// The journal entries the wearer's products answer: the quick log leaves them out, as it does for the medication
    /// list. The journal page keeps them, for a day something else was taken.
    static func answered(by products: [Supplement]) -> Set<String> { Set(products.flatMap { behaviourIds($0.perDose) }) }

    /// The journal behaviours a set of nutrients stands for; five nutrients or more are the one multivitamin.
    static func behaviourIds(_ totals: FoodNutrientValues) -> [String] {
        if totals.count >= JournalSources.multivitaminNutrients { return ["multivitamin"] }
        return behaviours.filter { totals[$0.nutrient.rawValue] != nil }.map(\.id) + (totals[FoodNutrient.epaG.rawValue] == nil ? [] : ["fish_oil"])
    }

    private static func midday(_ day: String) -> Date? {
        WeightSeries.date(forDay: day).flatMap { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: $0) }
    }

    // MARK: What the report counts

    /// Journal behaviours that are a nutrient with an amount, the unit it is kept in and how many make one stored unit.
    static let behaviours: [(id: String, nutrient: FoodNutrient, unit: JournalUnit, perStored: Double)] = [
        ("vitamin_d", .vitaminDUg, .iu, 40), ("magnesium", .magnesiumMg, .mg, 1), ("zinc", .zincMg, .mg, 1), ("iron", .ironMg, .mg, 1),
    ]

    /// Folic acid is taken up better than the folate in food: one microgram counts as 1.7 of folate equivalents, the
    /// unit of the table and of the reference (EFSA). The amount kept with the product stays the label's.
    static let folicAcidFactor = 1.7

    /// In `foodId`, so nothing takes such a row for a food.
    static let idPrefix = "supplement:"

    /// Everything taken from `from` to `to` in the shape the report reads. The rows live only here: they are never saved.
    /// `forCoach` leaves out what only a tick in the medication list says, which the coach never gets.
    public static func entries(store: WhoopStore, from: String, to: String, forCoach: Bool = false) async -> [FoodLogEntry] {
        entries(intakes: ((try? await store.supplementIntakes(from: from, to: to)) ?? []).filter { !forCoach || !$0.id.hasPrefix(medicationPrefix) },
                journal: (try? await store.journalEvents(from: from, to: to)) ?? [])
    }

    static func entries(intakes: [SupplementIntake], journal: [JournalEvent], language: String = FoodCatalog.nameLanguage) -> [FoodLogEntry] {
        func row(_ id: String, _ name: String, day: String, at: Int, _ amounts: FoodNutrientValues) -> FoodLogEntry {
            var totals = amounts
            if let folic = totals[FoodNutrient.folateUg.rawValue] { totals[FoodNutrient.folateUg.rawValue] = folic * folicAcidFactor }
            // EPA and DHA are omega-3.
            if let fish = totals[FoodNutrient.epaG.rawValue] { totals[FoodNutrient.omega3G.rawValue] = fish }
            return FoodLogEntry(id: id, loggedAt: at, day: day, foodId: idPrefix + id, name: name, grams: nil, per100g: nil, totals: totals,
                                origin: .quick, createdAt: at, updatedAt: at)
        }
        var out = intakes.map { row($0.id, $0.name, day: $0.day, at: $0.takenAt, $0.totals) }
        let own = Set(intakes.flatMap { intake in intake.totals.keys.map { "\(intake.day)|\($0)" } })
        for (id, nutrient, unit, perStored) in behaviours {
            var kept: [JournalEvent] = []
            for event in journal where event.behaviourId == id && event.answer == true && event.source != JournalEvent.Source.foodLog
                && event.unit == unit.rawValue && !own.contains("\(event.day)|\(nutrient.rawValue)") {
                guard let amount = event.amount, amount.isFinite, amount > 0,
                      !kept.contains(where: { $0.day == event.day && JournalObservations.isDuplicate($0, event) }) else { continue }
                kept.append(event)
                out.append(row(event.id, JournalBehaviourNames.name(id, languageTag: language) ?? id, day: event.day,
                               at: event.ts ?? event.createdTs, [nutrient.rawValue: amount / perStored]))
            }
        }
        return out
    }

    // MARK: Upper levels

    /// The most a day should bring over a long time, from everything or from supplements alone (EFSA tolerable upper
    /// intake levels and, for iron and EPA with DHA, its safe levels of intake, adults). Retinol, folic acid and
    /// magnesium are limited only as supplements: what food holds of them is not the problem.
    public struct Upper: Equatable, Sendable, Codable {
        public var amount: Double
        public var supplementsOnly: Bool
    }
    public static let uppers: [FoodNutrient: Upper] = [
        .vitaminDUg: .init(amount: 100, supplementsOnly: false), .zincMg: .init(amount: 25, supplementsOnly: false),
        .ironMg: .init(amount: 40, supplementsOnly: false), .copperMg: .init(amount: 5, supplementsOnly: false),
        .iodineUg: .init(amount: 600, supplementsOnly: false), .calciumMg: .init(amount: 2_500, supplementsOnly: false),
        .vitaminEMg: .init(amount: 300, supplementsOnly: false), .vitaminB6Mg: .init(amount: 12, supplementsOnly: false),
        .epaG: .init(amount: 5, supplementsOnly: true), .magnesiumMg: .init(amount: 250, supplementsOnly: true),
        .vitaminAUg: .init(amount: 3_000, supplementsOnly: true),
        // 1,000 µg of folic acid, in the folate equivalents the report counts.
        .folateUg: .init(amount: 1_000 * folicAcidFactor, supplementsOnly: true),
    ]

    /// The level a daily average goes over, nil when it does not or when no supplement has a part in it.
    static func exceeded(_ nutrient: FoodNutrient, average: Double, fromSupplements: Double) -> Upper? {
        guard fromSupplements > 0, let upper = uppers[nutrient] else { return nil }
        return (upper.supplementsOnly ? fromSupplements : average) > upper.amount ? upper : nil
    }
}
