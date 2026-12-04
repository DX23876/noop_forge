import Foundation
import GRDB

/// Fork (DX23876): opens a store written by Aura (gdorgian/aura) with the data only Aura keeps.
///
/// Aura grew out of upstream NOOP, so its `.noopbak` is a GRDB store this fork already opens: the
/// shared tables (strap history, sleep, workouts, journal, strength log, metric series) are read as they
/// are, and `UpstreamMigrationBridge` maps the upstream steps Aura carries. What the bridge cannot reach
/// is the data Aura stores in tables of its own (its v50–v55). Opened plain, those tables stay inert and
/// the wearer's food log, weigh-ins, day log and workout efforts disappear from view. This step copies
/// them once into this store's own tables:
///
/// - `foodLog` (joined to its `logEntry` for the day and time) → `foodLogEntry`, totals banked per day;
///   `foodItem` with a known serving weight → `foodCustom`, its favourites → `foodFavourite`.
/// - `bodyMeasurement` weights, and `logEntry` weights on days without one → `bodyWeightEntry`.
/// - `logEntry` rows the wearer logged in Aura → `journal` under the native journal source. Rows Aura
///   itself derived from the journal (`source` journal or migration) are already in `journal` and are
///   skipped, as are the water and coffee mirrors of stores kept elsewhere.
/// - `workoutFeel` (Aura's 1–10 effort after a workout) → `trainingSessionRating`.
///
/// Body fat, circumferences, progress photos, recipe ingredients and coach messages have no table here;
/// they stay in Aura's tables, untouched. Nothing is ever deleted, an existing row always wins, and the
/// analysis recipe starts over so every derived value is scored again under this fork's rules.
public enum AuraStoreAdoption {
    /// What one adoption copied, by destination.
    public struct Report: Sendable, Equatable {
        public var foodEntries = 0
        public var customFoods = 0
        public var favourites = 0
        public var weighIns = 0
        public var journalAnswers = 0
        public var effortRatings = 0
        public init() {}
    }

    /// Migration identifiers only Aura records. Upstream and this fork use other names for every one.
    static let auraMigrations = ["v50-body-log", "v51-workout-feel", "v52-log-entry", "v53-food"]

    /// Set once the copy finished, so a later open never runs it again.
    static let doneCursor = "noopai:auraAdoption"

    /// The journal source the fork's own logging card writes under.
    static let journalDeviceId = "noop-journal"

    /// Aura log items that mirror a store Aura keeps elsewhere (hydration totals already travel in
    /// `metricSeries`; caffeine lives in app settings), or that this step maps itself.
    static let skippedItems: Set<String> = ["water", "coffee", "weight", "food"]

    /// Aura log sources whose rows were derived from the journal table that came along unchanged.
    static let derivedSources: Set<String> = ["journal", "migration"]

    /// Whether the store at hand was written by Aura.
    static func isAura(_ db: Database) throws -> Bool {
        guard try db.tableExists("grdb_migrations") else { return false }
        let marks = databaseQuestionMarks(count: auraMigrations.count)
        return try Bool.fetchOne(db, sql: """
            SELECT EXISTS(SELECT 1 FROM grdb_migrations WHERE identifier IN (\(marks)))
            """, arguments: StatementArguments(auraMigrations)) ?? false
    }

    /// The journal question an Aura log item answers: the WHOOP journal wording where Aura borrowed one,
    /// its own name otherwise. A wearer's own item (`q:<question>`) keeps its question.
    static func journalQuestion(forItem item: String) -> String {
        if item.hasPrefix("q:") { return String(item.dropFirst(2)) }
        return itemQuestions[item] ?? item
    }

    /// Aura nutrient name → this fork's key. Both use kcal, g, mg and µg; Aura's water ml is taken as g.
    /// Nutrients this fork does not track (added and trans sugars, chloride, selenium, chromium,
    /// molybdenum, caffeine) are left out.
    static let nutrientKeys: [String: String] = [
        "energy": "energy_kcal", "protein": "protein_g", "carbs": "carbs_g", "fat": "fat_g",
        "fiber": "fiber_g", "sugar": "sugar_g", "saturatedFat": "sat_fat_g", "monoFat": "mono_fat_g",
        "polyFat": "poly_fat_g", "cholesterol": "cholesterol_mg", "sodium": "sodium_mg",
        "potassium": "potassium_mg", "calcium": "calcium_mg", "iron": "iron_mg", "magnesium": "magnesium_mg",
        "zinc": "zinc_mg", "phosphorus": "phosphorus_mg", "copper": "copper_mg", "manganese": "manganese_mg",
        "iodine": "iodine_ug", "vitaminA": "vitamin_a_ug", "vitaminC": "vitamin_c_mg", "vitaminD": "vitamin_d_ug",
        "vitaminE": "vitamin_e_mg", "vitaminK": "vitamin_k_ug", "thiamin": "thiamin_mg",
        "riboflavin": "riboflavin_mg", "niacin": "niacin_mg", "pantothenicAcid": "pantothenic_mg",
        "vitaminB6": "vitamin_b6_mg", "biotin": "biotin_ug", "folate": "folate_ug",
        "vitaminB12": "vitamin_b12_ug", "alcohol": "alcohol_g", "water": "water_g",
    ]

    /// Aura's nutrient JSON (`{"energy": 120, …}`) as this fork's values. Nil when it does not parse.
    static func nutrients(fromAuraJSON json: String?) -> FoodNutrientValues? {
        guard let data = json?.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        var out: FoodNutrientValues = [:]
        for (name, value) in raw {
            guard let key = nutrientKeys[name], let number = (value as? NSNumber)?.doubleValue,
                  number.isFinite, number >= 0 else { continue }
            out[key] = number
        }
        return out
    }

    /// Scales whole-portion values to 100 g, when the portion's weight is known.
    static func per100g(_ values: FoodNutrientValues, grams: Double?) -> FoodNutrientValues? {
        guard let grams, grams.isFinite, grams > 0 else { return nil }
        return values.mapValues { $0 * 100 / grams }
    }

    /// How an Aura food source reads as this fork's logging origin.
    static func entryOrigin(_ source: String, hasGrams: Bool) -> FoodLogEntry.Origin {
        switch source {
        case "barcode": return .barcode
        case "label": return .label
        case "recipe": return .recipe
        case "off", "usda", "online": return .online
        case "svea", "ai", "coach", "photo": return .coach
        default: return hasGrams ? .search : .quick
        }
    }

    static func customOrigin(_ source: String) -> CustomFood.Origin {
        switch source {
        case "label": return .label
        case "off", "usda", "online": return .online
        case "svea", "ai", "coach", "photo": return .coach
        default: return .own
        }
    }

    /// Noon of a `yyyy-MM-dd` day in the current time zone, for a log row Aura kept without a time.
    static func noon(of day: String) -> Int? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var components = DateComponents()
        components.year = parts[0]; components.month = parts[1]; components.day = parts[2]; components.hour = 12
        return Calendar.current.date(from: components).map { Int($0.timeIntervalSince1970) }
    }

    /// The local day of an epoch second, as the fork keys weigh-ins and food entries.
    static func localDay(_ ts: Int) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}

extension WhoopStore {
    /// Copies Aura's own data into this store's tables, once. A no-op for every store Aura did not
    /// write and for an Aura store already adopted. Returns what was copied, or nil when nothing ran.
    @discardableResult
    public func adoptAuraDataIfNeeded() async throws -> AuraStoreAdoption.Report? {
        let pending = try syncRead { db -> Bool in
            guard try AuraStoreAdoption.isAura(db) else { return false }
            let done = try Int.fetchOne(db, sql: "SELECT value FROM cursors WHERE name = ?",
                                        arguments: [AuraStoreAdoption.doneCursor])
            return done == nil
        }
        guard pending else { return nil }

        var report = AuraStoreAdoption.Report()
        let now = Int(Date().timeIntervalSince1970)
        let tables = try syncRead { db in
            Set(try String.fetchAll(db, sql: "SELECT name FROM sqlite_master WHERE type = 'table'"))
        }

        // Food: an Aura entry is a foodLog row plus the logEntry row of the same id that dates it.
        if tables.contains("foodLog"), tables.contains("logEntry") {
            let rows = try syncRead { db in
                try Row.fetchAll(db, sql: """
                    SELECT f.*, e.day AS entryDay, e.start AS entryStart, e.note AS entryNote
                    FROM foodLog f JOIN logEntry e ON e.id = f.id
                    """)
            }
            var entries: [FoodLogEntry] = []
            for row in rows {
                guard let totals = AuraStoreAdoption.nutrients(fromAuraJSON: row["nutrients"]),
                      let day: String = row["entryDay"] else { continue }
                let start: Int? = row["entryStart"]
                guard let loggedAt = start ?? AuraStoreAdoption.noon(of: day) else { continue }
                let grams: Double? = row["grams"]
                let source: String = row["source"] ?? ""
                let createdAt: Int = row["createdAt"] ?? now
                let entry = FoodLogEntry(
                    id: "aura-\(row["id"] as String)", loggedAt: loggedAt, day: day, foodId: nil,
                    name: row["name"], brand: row["brand"], grams: grams, portionLabel: row["serving"],
                    per100g: AuraStoreAdoption.per100g(totals, grams: grams), totals: totals,
                    origin: AuraStoreAdoption.entryOrigin(source, hasGrams: grams != nil),
                    createdAt: createdAt, updatedAt: createdAt)
                if Self.isValid(entry) { entries.append(entry) }
            }
            if !entries.isEmpty, try await saveFoodLogEntries(entries) { report.foodEntries = entries.count }
        }

        if tables.contains("foodItem") {
            let rows = try syncRead { try Row.fetchAll($0, sql: "SELECT * FROM foodItem") }
            for row in rows {
                guard let values = AuraStoreAdoption.nutrients(fromAuraJSON: row["nutrients"]) else { continue }
                let serving = Self.firstAuraServing(row["servings"])
                // A food is stored per 100 g here; without a serving weight there is nothing to scale by.
                guard let per100g = AuraStoreAdoption.per100g(values, grams: serving?.grams) else { continue }
                let id = "aura-\(row["id"] as String)"
                let createdAt: Int = row["createdAt"] ?? now
                let food = CustomFood(
                    id: id, name: row["name"], brand: row["brand"], barcode: row["barcode"],
                    servingG: serving?.grams, servingLabel: serving?.label, per100g: per100g,
                    origin: AuraStoreAdoption.customOrigin(row["source"] ?? ""),
                    createdAt: createdAt, updatedAt: createdAt)
                guard try await saveCustomFood(food) else { continue }
                report.customFoods += 1
                if (row["favorite"] as Int?) == 1 {
                    try await setFoodFavourite(FoodFavourite(foodId: id, name: food.name, addedAt: createdAt), on: true)
                    report.favourites += 1
                }
            }
        }

        // Weigh-ins: the body log first; a day-log weight only on a day the body log has none.
        var weights: [BodyWeightRow] = []
        var weighedDays = Set<String>()
        if tables.contains("bodyMeasurement") {
            let rows = try syncRead { db in
                try Row.fetchAll(db, sql: "SELECT * FROM bodyMeasurement WHERE kind = 'weight' ORDER BY ts")
            }
            for row in rows {
                let ts: Int = row["ts"], kg: Double = row["value"]
                guard kg.isFinite, kg > 0 else { continue }
                let day = AuraStoreAdoption.localDay(ts)
                weighedDays.insert(day)
                weights.append(BodyWeightRow(id: "aura-\(row["id"] as String)", deviceId: Self.noopWeightSourceId,
                                             day: day, takenAt: ts, weightKg: kg,
                                             source: BodyWeightRow.Source.imported.rawValue, note: row["note"]))
            }
        }
        if tables.contains("logEntry") {
            let rows = try syncRead { db in
                try Row.fetchAll(db, sql: "SELECT * FROM logEntry WHERE item = 'weight' AND amount > 0 ORDER BY day")
            }
            for row in rows {
                let day: String = row["day"], kg: Double = row["amount"]
                guard !weighedDays.contains(day), kg.isFinite,
                      let takenAt = (row["start"] as Int?) ?? AuraStoreAdoption.noon(of: day) else { continue }
                weighedDays.insert(day)
                weights.append(BodyWeightRow(id: "aura-\(row["id"] as String)", deviceId: Self.noopWeightSourceId,
                                             day: day, takenAt: takenAt, weightKg: kg,
                                             source: BodyWeightRow.Source.imported.rawValue, note: row["note"]))
            }
        }
        if !weights.isEmpty { report.weighIns = try await upsertBodyWeights(weights) }

        // The day log: one journal answer per item and day, counts and amounts summed.
        if tables.contains("logEntry") {
            let rows = try syncRead { try Row.fetchAll($0, sql: "SELECT * FROM logEntry ORDER BY day, createdAt") }
            struct Key: Hashable { let day: String; let question: String }
            var answers: [Key: (yes: Bool, amount: Double?, notes: [String])] = [:]
            var order: [Key] = []
            for row in rows {
                let item: String = row["item"], source: String = row["source"] ?? ""
                guard !AuraStoreAdoption.skippedItems.contains(item),
                      !AuraStoreAdoption.derivedSources.contains(source) else { continue }
                let key = Key(day: row["day"], question: AuraStoreAdoption.journalQuestion(forItem: item))
                let answer: Int? = row["answer"]
                let amount: Double? = row["amount"]
                var current = answers[key] ?? (yes: false, amount: nil, notes: [])
                if answers[key] == nil { order.append(key) }
                current.yes = current.yes || answer.map { $0 != 0 } ?? true
                if let amount, amount.isFinite { current.amount = (current.amount ?? 0) + amount }
                if let note: String = row["note"], !note.isEmpty { current.notes.append(note) }
                answers[key] = current
            }
            if !order.isEmpty {
                report.journalAnswers = try syncWrite { db in
                    var written = 0
                    for key in order {
                        guard let answer = answers[key] else { continue }
                        try db.execute(sql: """
                            INSERT OR IGNORE INTO journal (deviceId, day, question, answeredYes, notes, numericValue)
                            VALUES (?, ?, ?, ?, ?, ?)
                            """, arguments: [AuraStoreAdoption.journalDeviceId, key.day, key.question,
                                             answer.yes ? 1 : 0,
                                             answer.notes.isEmpty ? nil : answer.notes.joined(separator: "\n"),
                                             answer.amount])
                        written += db.changesCount
                    }
                    return written
                }
            }
        }

        if tables.contains("workoutFeel") {
            let rows = try syncRead { try Row.fetchAll($0, sql: "SELECT * FROM workoutFeel ORDER BY startTs") }
            for row in rows {
                let startTs: Int = row["startTs"], rating: Double = row["rating"]
                guard rating.isFinite, (1...10).contains(rating) else { continue }
                let exists = try syncRead { db in
                    try Bool.fetchOne(db, sql: "SELECT EXISTS(SELECT 1 FROM trainingSessionRating WHERE workoutStartTs = ?)",
                                      arguments: [startTs]) ?? false
                }
                guard !exists else { continue }
                try await upsertTrainingSessionRating(TrainingSessionRating(
                    id: "session-rpe-\(startTs)", sessionId: nil, workoutStartTs: startTs, ratedAtTs: row["ts"],
                    rpe: rating, sport: nil, source: TrainingSessionRating.manualSource))
                report.effortRatings += 1
            }
        }

        // Aura scored its derived rows under its own rules: the recipe starts over, as for a Room store.
        try syncWrite { db in
            try db.execute(sql: """
                INSERT INTO cursors (name, value) VALUES ('noopai:analysisRecipeVersion', 0)
                ON CONFLICT(name) DO UPDATE SET value = 0
                """)
            try db.execute(sql: "DELETE FROM cursors WHERE name = 'noopai:analysisRebuildPosition'")
            try db.execute(sql: """
                INSERT INTO cursors (name, value) VALUES (?, ?)
                ON CONFLICT(name) DO UPDATE SET value = excluded.value
                """, arguments: [AuraStoreAdoption.doneCursor, now])
        }
        return report
    }

    /// The first serving of an Aura food item (`[{"label": "1 cup", "grams": 240}]`).
    static func firstAuraServing(_ json: String?) -> (label: String, grams: Double?)? {
        guard let data = json?.data(using: .utf8),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              let first = list.first, let label = first["label"] as? String else { return nil }
        return (label, (first["grams"] as? NSNumber)?.doubleValue)
    }
}

extension AuraStoreAdoption {
    /// Aura's day-log catalogue (12.2), item id → the question its journal answer is filed under.
    static let itemQuestions: [String: String] = [
        "lateCaffeine": "Did you have caffeine late in the day?", "tea": "Tea", "energyDrink": "Energy drink",
        "alcohol": "Alcohol", "electrolytes": "Electrolytes", "addedSugar": "Added sugar", "dairy": "Dairy",
        "meal": "Meal", "lateMeal": "Did you eat close to bedtime?", "vegetarian": "Vegetarian", "vegan": "Vegan",
        "keto": "Keto", "lowCarb": "Low carb", "glutenFree": "Gluten-free", "dairyFree": "Dairy-free",
        "magnesium": "Did you take magnesium?", "melatonin": "Melatonin", "creatine": "Creatine",
        "fishOil": "Fish oil", "zinc": "Zinc", "calcium": "Calcium", "ashwagandha": "Ashwagandha",
        "turmeric": "Turmeric", "probiotics": "Probiotics", "vitaminA": "Vitamin A", "vitaminB6": "Vitamin B6",
        "vitaminB12": "Vitamin B12", "vitaminC": "Vitamin C", "vitaminD": "Vitamin D", "vitaminE": "Vitamin E",
        "vitaminK": "Vitamin K", "multivitamin": "Multivitamin", "iron": "Iron", "collagen": "Collagen",
        "protein": "Protein", "sauna": "Did you use a sauna?", "iceBath": "Ice bath", "coldShower": "Cold shower",
        "hotTub": "Hot tub", "massage": "Massage", "percussion": "Massage gun", "compression": "Compression",
        "redLight": "Red light", "acupuncture": "Acupuncture", "cupping": "Cupping", "physio": "Physical therapy",
        "stretching": "Stretching", "breathing": "Breathing", "mindfulness": "Mindfulness",
        "talkTherapy": "Talk therapy", "footBath": "Foot bath", "mouthTape": "Mouth tape", "eyeMask": "Eye mask",
        "earPlugs": "Ear plugs", "whiteNoise": "White noise", "nasalStrip": "Nasal strip",
        "coolingMattress": "Cooling mattress", "weightedBlanket": "Weighted blanket", "humidifier": "Humidifier",
        "petInBedroom": "Pet in bedroom", "sharedBed": "Did you share your bed?",
        "deviceInBed": "Did you view a screen in bed?", "readingInBed": "Did you read before bed?", "cpap": "CPAP",
        "blueLightGlasses": "Blue-light glasses", "mood": "Mood", "stress": "Did you feel stressed?",
        "sick": "Did you feel sick or ill?", "fever": "Fever", "injury": "Injury", "allergies": "Seasonal allergies",
        "sleepInterruption": "Woken in the night", "cramps": "Cramps", "pms": "PMS", "pregnant": "Pregnant",
        "travelling": "Travelling", "painMeds": "Pain medicine", "sleepMeds": "Sleep medicine",
        "antiAnxiety": "Anti-anxiety", "adhdMeds": "ADHD medicine", "birthControl": "Birth control",
        "weightLossMeds": "Weight-loss medicine", "tobacco": "Tobacco", "cannabis": "Cannabis", "cbd": "CBD",
        "morningSun": "Morning sunlight", "daylight": "Daylight 20+ min", "naturalWake": "Woke with daylight",
        "artificialWake": "Woke with artificial light", "nap": "Nap", "intimacy": "Intimacy",
    ]
}
