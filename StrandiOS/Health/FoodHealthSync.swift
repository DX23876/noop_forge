#if os(iOS)
import Foundation
import HealthKit
import StrandCore
import WhoopStore

/// Writes the food log to Apple Health (decision 2026-11-08): one food correlation per entry, holding every
/// nutrient Health has a type for, and removes it again when the entry is deleted or replaced. A portion from a pot
/// (`FoodPot`, plan "Topf aus Zutaten" N5) is one meal in Health: one correlation with the sums of its ingredients,
/// named after the pot, whose id every ingredient entry of the portion keeps; changing or deleting the portion in
/// NOOP rewrites or removes it there. The nutrition import skips samples NOOP wrote itself
/// (`source != HKSource.default()` in `HealthKitBridge`), so a logged meal is never counted twice.
///
/// Nothing here is waited for: Health takes its time with every record, and a plate of several foods stood there until
/// the last one was written. The page shows the meal first; the writes, replacements and removals follow one after the
/// other in the order they were asked for, so a delete can never overtake the record it is meant to remove.
enum FoodHealthSync {
    /// On by default once the wearer allowed Health; Settings › Food can turn it off.
    static let enabledKey = "food.health.write.enabled"

    /// Supplements, off until the wearer turns it on: another app or a smart bottle may already write the same
    /// vitamins, and Health would then hold them twice.
    static let supplementsKey = "food.health.supplements.enabled"

    private static let store = HKHealthStore()

    /// Canonical nutrient -> Health type and unit. Water, alcohol, salt and the omega-3 split have no type
    /// of their own, or one another screen already owns (water), so they stay in NOOP.
    static let types: [(FoodNutrient, HKQuantityTypeIdentifier, HKUnit)] = [
        (.energyKcal, .dietaryEnergyConsumed, .kilocalorie()), (.proteinG, .dietaryProtein, .gram()),
        (.carbsG, .dietaryCarbohydrates, .gram()), (.fatG, .dietaryFatTotal, .gram()), (.fiberG, .dietaryFiber, .gram()),
        (.sugarG, .dietarySugar, .gram()), (.satFatG, .dietaryFatSaturated, .gram()),
        (.monoFatG, .dietaryFatMonounsaturated, .gram()), (.polyFatG, .dietaryFatPolyunsaturated, .gram()),
        (.cholesterolMg, .dietaryCholesterol, .gramUnit(with: .milli)), (.sodiumMg, .dietarySodium, .gramUnit(with: .milli)),
        (.potassiumMg, .dietaryPotassium, .gramUnit(with: .milli)), (.calciumMg, .dietaryCalcium, .gramUnit(with: .milli)),
        (.magnesiumMg, .dietaryMagnesium, .gramUnit(with: .milli)), (.phosphorusMg, .dietaryPhosphorus, .gramUnit(with: .milli)),
        (.ironMg, .dietaryIron, .gramUnit(with: .milli)), (.zincMg, .dietaryZinc, .gramUnit(with: .milli)),
        (.iodineUg, .dietaryIodine, .gramUnit(with: .micro)), (.copperMg, .dietaryCopper, .gramUnit(with: .milli)),
        (.manganeseMg, .dietaryManganese, .gramUnit(with: .milli)), (.vitaminAUg, .dietaryVitaminA, .gramUnit(with: .micro)),
        (.vitaminDUg, .dietaryVitaminD, .gramUnit(with: .micro)), (.vitaminEMg, .dietaryVitaminE, .gramUnit(with: .milli)),
        (.vitaminKUg, .dietaryVitaminK, .gramUnit(with: .micro)), (.thiaminMg, .dietaryThiamin, .gramUnit(with: .milli)),
        (.riboflavinMg, .dietaryRiboflavin, .gramUnit(with: .milli)), (.niacinMg, .dietaryNiacin, .gramUnit(with: .milli)),
        (.vitaminB6Mg, .dietaryVitaminB6, .gramUnit(with: .milli)), (.folateUg, .dietaryFolate, .gramUnit(with: .micro)),
        (.vitaminB12Ug, .dietaryVitaminB12, .gramUnit(with: .micro)), (.vitaminCMg, .dietaryVitaminC, .gramUnit(with: .milli)),
        (.pantothenicMg, .dietaryPantothenicAcid, .gramUnit(with: .milli)), (.biotinUg, .dietaryBiotin, .gramUnit(with: .micro)),
    ]

    /// The share types `HealthKitBridge` adds to its permission request.
    static var writeIds: [HKQuantityTypeIdentifier] { types.map(\.1) }

    private static var enabled: Bool {
        !HealthConnectionPolicy.isDisconnected() && (UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true)
    }

    // MARK: One after the other

    @MainActor private static var last: Task<Void, Never>?

    /// Queues `work` behind what is already waiting, with the time the system grants an app that was just left.
    @MainActor private static func queue(_ work: @escaping @Sendable () async -> Void) {
        let before = last
        let time = AppLeaveTime("noop.food.health")
        last = Task {
            await before?.value
            await work()
            time.end()
        }
    }

    /// Writes new entries and stores the record id on each: a single entry as its own meal, the entries of one pot
    /// portion together as one.
    @MainActor static func wrote(_ entries: [FoodLogEntry], store db: WhoopStore) {
        queue { await write(entries, store: db) }
    }

    /// An edited entry: the old record goes, the new one is written. An ingredient of a pot portion rewrites the
    /// portion's one meal from all its entries as stored then.
    @MainActor static func replaced(old: FoodLogEntry, new: FoodLogEntry, store db: WhoopStore) {
        queue {
            await remove([old])
            if let portion = new.portionId ?? old.portionId {
                await rewrite(portions: [portion], store: db)
            } else {
                await write([new], store: db)
            }
        }
    }

    /// The pot portions whose entries changed (a pot edited with its logged portions, N2): each one's meal in Health
    /// is removed and written again from its entries as stored then. A portion with no entries left is only removed.
    @MainActor static func rewrote(portions: Set<String>, removedEntries: [FoodLogEntry] = [], store db: WhoopStore) {
        queue {
            await remove(removedEntries)
            await rewrite(portions: portions, store: db)
        }
    }

    /// Deletes the records of removed entries, the food correlation and the samples inside it.
    @MainActor static func removed(_ entries: [FoodLogEntry]) {
        guard !entries.isEmpty else { return }
        queue { await remove(entries) }
    }

    private static func write(_ entries: [FoodLogEntry], store db: WhoopStore) async {
        guard enabled, HKHealthStore.isHealthDataAvailable() else { return }
        let portions = Dictionary(grouping: entries.filter { $0.portionId != nil }, by: { $0.portionId! })
        // A single plate's hidden recipe names its meal too.
        let potNames = portions.isEmpty ? [:] : await FoodPot.dishNames(store: db)
        var records = entries.filter { $0.portionId == nil }.map { (entries: [$0], record: correlation(for: [$0], name: $0.name, key: $0.id)) }
        for (portion, list) in portions.sorted(by: { $0.key < $1.key }) {
            let name = list.first?.recipeId.flatMap { potNames[$0] } ?? list.first?.name ?? ""
            records.append((list, correlation(for: list, name: name, key: portion)))
        }
        var written: [String: String] = [:]
        for case let (list, record?) in records {
            // Not allowed or not available: the entry stays in NOOP; nothing to undo.
            guard (try? await store.save(record)) != nil else { continue }
            for entry in list { written[entry.id] = record.uuid.uuidString }
        }
        try? await db.setFoodLogHealthIds(written)
    }

    private static func rewrite(portions: Set<String>, store db: WhoopStore) async {
        var current: [FoodLogEntry] = []
        for portion in portions.sorted() {
            current += (try? await db.foodLogEntries(portionId: portion)) ?? []
        }
        await remove(current)
        await write(current, store: db)
    }

    /// Finds the records by their id and by the entry or portion they were written for: an entry edited or deleted before
    /// its record was linked does not know the id yet. While Apple Health is disconnected nothing there is touched, so
    /// what was shared before stays.
    private static func remove(_ entries: [FoodLogEntry]) async {
        guard !entries.isEmpty, !HealthConnectionPolicy.isDisconnected(), HKHealthStore.isHealthDataAvailable() else { return }
        let ids = Set(entries.compactMap { $0.healthId.flatMap(UUID.init(uuidString:)) })
        let keys = Set(entries.map { recordKey($0.portionId ?? $0.id) })
        await delete(NSCompoundPredicate(orPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(with: ids),
            HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: Array(keys)),
        ]))
    }

    private static func recordKey(_ id: String) -> String { "noop:food:\(id)" }

    /// Deletes the food correlations `predicate` finds, with the samples inside them.
    private static func delete(_ predicate: NSPredicate) async {
        guard let type = HKObjectType.correlationType(forIdentifier: .food) else { return }
        let found: [HKSample] = await withCheckedContinuation { continuation in
            let query = HKSampleQuery(sampleType: type, predicate: predicate, limit: HKObjectQueryNoLimit,
                                      sortDescriptors: nil) { _, samples, _ in continuation.resume(returning: samples ?? []) }
            store.execute(query)
        }
        var objects: [HKObject] = []
        for case let correlation as HKCorrelation in found {
            objects.append(correlation)
            objects.append(contentsOf: correlation.objects)
        }
        guard !objects.isEmpty else { return }
        try? await store.delete(objects)
    }

    // MARK: Supplements

    private static func supplementKey(_ id: String) -> String { "noop:supplement:\(id)" }

    /// Writes what was taken, one record per intake with the amounts of the label. The record is found again by the
    /// intake's id in its metadata, so nothing about it is kept in NOOP.
    static func took(_ intakes: [SupplementIntake], store db: WhoopStore) async {
        guard !HealthConnectionPolicy.isDisconnected(), UserDefaults.standard.bool(forKey: supplementsKey),
              HKHealthStore.isHealthDataAvailable() else { return }
        for intake in intakes {
            guard let record = correlation(totals: intake.totals, at: intake.takenAt, name: intake.name, key: supplementKey(intake.id)),
                  (try? await store.save(record)) != nil else { continue }
            // Taken back while Health was still saving: the record goes again.
            if let kept = try? await db.supplementIntakes(from: intake.day, to: intake.day), !kept.contains(where: { $0.id == intake.id }) {
                await tookBack([intake.id])
            }
        }
    }

    /// Removes the records of intakes taken back, whether or not the switch is still on.
    static func tookBack(_ ids: [String]) async {
        guard !HealthConnectionPolicy.isDisconnected(), HKHealthStore.isHealthDataAvailable(), !ids.isEmpty else { return }
        await delete(HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID, allowedValues: ids.map(supplementKey)))
    }

    /// One meal in Health from `entries` (one entry, or one pot portion's), named `name`; `key` is the entry's or the
    /// portion's id.
    static func correlation(for entries: [FoodLogEntry], name: String, key: String) -> HKCorrelation? {
        guard let first = entries.min(by: { $0.loggedAt < $1.loggedAt }) else { return nil }
        return correlation(NutrientAmounts.sum(entries.map { NutrientAmounts(stored: $0.totals) }), at: first.loggedAt, name: name,
                           key: recordKey(key))
    }

    /// A supplement in Health; nil when nothing on its label has a type there (fish oil).
    static func correlation(totals: FoodNutrientValues, at: Int, name: String, key: String) -> HKCorrelation? {
        correlation(NutrientAmounts(stored: totals), at: at, name: name, key: key)
    }

    private static func correlation(_ amounts: NutrientAmounts, at stamp: Int, name: String, key: String) -> HKCorrelation? {
        guard let type = HKObjectType.correlationType(forIdentifier: .food) else { return nil }
        let at = Date(timeIntervalSince1970: TimeInterval(stamp))
        let metadata: [String: Any] = [HKMetadataKeyFoodType: name,
                                       HKMetadataKeyExternalUUID: key,
                                       "com.noop.health.origin": "noop"]
        var samples = Set<HKSample>()
        for (nutrient, id, unit) in types {
            guard let value = amounts[nutrient], value > 0 || nutrient == .energyKcal,
                  let quantityType = HKQuantityType.quantityType(forIdentifier: id),
                  store.authorizationStatus(for: quantityType) == .sharingAuthorized else { continue }
            samples.insert(HKQuantitySample(type: quantityType, quantity: HKQuantity(unit: unit, doubleValue: value),
                                            start: at, end: at, metadata: metadata))
        }
        guard !samples.isEmpty else { return nil }
        return HKCorrelation(type: type, start: at, end: at, objects: samples, metadata: metadata)
    }
}
#endif
