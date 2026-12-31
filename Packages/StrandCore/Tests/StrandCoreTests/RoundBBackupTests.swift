import XCTest
import GRDB
import StrandCore
import WhoopStore

/// The tables of round B (sober counter, medications, medals), of the endurance package (routes) and of the everyday package (meal plan) travel in a backup and come back with the same rows, and
/// a backup from before them restores: the tables are there afterwards, empty, and the old rows are kept.
final class RoundBBackupTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("round-b-backup-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    /// Migration name and the tables it made, newest first (a table goes before the one it refers to).
    static let added: [(migration: String, tables: [String])] = [
        ("v146-quick-sets", ["quickSet"]),
        ("v145-day-plan", ["dayPlanTick", "dayPlan"]),
        ("v144-rebuild-day-scan", ["rebuildDayScan"]),
        ("v143-food-plan", ["foodPlan"]),
        ("v142-supplements", ["supplementIntake", "supplement"]),
        ("v141-food-choice", ["foodChoice"]),
        ("v139-removed-entries", ["removedEntry"]),
        ("v138-route-digests", ["routeDigest"]),
        ("v137-medals", ["quest", "medal"]),
        ("v136-meal-plan", ["mealPlanTick", "mealPlanExclusion", "mealPlanItem"]),
        ("v135-medications", ["medicationDose", "medication"]),
        ("v134-sober-counter", ["soberEntry", "soberStretch", "soberHabit"]),
    ]

    private func fill(_ store: WhoopStore) async throws {
        try await store.saveSober(habit: SoberHabit(id: "h", kind: "custom", customName: "Ümläut", moneyPerWeek: 12.5, createdTs: 1),
                                  stretches: [SoberStretch(id: "s", habitId: "h", startTs: 1)],
                                  entries: [SoberEntry(id: "e", habitId: "h", kind: "urge", ts: 2, tzOffsetSeconds: 3600, strength: 2)])
        try await store.saveMedication(Medication(id: "m", name: "Ä", note: "n", times: [480, 1200], weekdays: [1, 7],
                                                  startDay: "2026-01-01", createdTs: 1))
        try await store.saveMedicationDoses([MedicationDose(medicationId: "m", day: "2026-01-03", minute: 480, state: "taken", answeredTs: 3)])
        try await store.saveMedals([MedalRow(id: "goal.x", groupName: "goals", earnedDay: "2026-01-04", evidenceId: "x", awardedTs: 4)])
        try await store.saveQuest(QuestRow(weekStart: "2026-01-05", kind: "distance", subject: "Running", usual: 20, target: 21,
                                           choice: "accepted", decidedTs: 5))
        try await store.saveRouteDigests([RouteDigestRow(key: WorkoutKey(deviceId: "d", startTs: 6, sport: "Läufe"), source: "points", version: 1,
                                                         pointsAsked: true, track: "{}", marks: "[]", updatedTs: 7)])
        try await store.saveMealPlan([MealPlanRow(id: "p", day: "2026-01-06", slot: "lunch", source: "recipe", sourceId: "lentilSoup", name: "Süppchen", servings: 1.25,
                                                  plannedTs: 8, entryIds: ["a", "b"], createdTs: 8, updatedTs: 8)])
        try await store.setMealPlanExclusions([("diet", "vegan"), ("food", "Möhren")], at: 9)
        try await store.saveCustomFood(CustomFood(id: "own", name: "Brühe", per100g: ["energy_kcal": 5], origin: .own, createdAt: 9, updatedAt: 9))
        try await store.deleteCustomFood(id: "own", at: 10)
        try await store.setFoodChoice(FoodChoice(place: "meal", word: "reis", foodId: "bls:C352000", chosenAt: 11))
        try await store.saveSupplement(Supplement(id: "v", name: "Vitamin D", doseLabel: "1 Kapsel", perDose: ["vitamin_d_ug": 25], createdAt: 11, updatedAt: 11))
        try await store.saveSupplementIntake(SupplementIntake(id: "i", supplementId: "v", name: "Vitamin D", day: "2026-01-06", takenAt: 12, doses: 2, totals: ["vitamin_d_ug": 50]))
        try await store.saveFoodPlan([FoodPlanItem(id: "f", day: "2026-01-07", meal: "lunch", foodId: nil, name: "Müsli", grams: 60, per100g: ["energy_kcal": 370], createdAt: 12)])
        try await store.saveRebuildDayScans([RebuildDayScanRow(day: "2026-01-07", recipe: 1, payload: Data([1, 2]))], deviceId: "d")
        try await store.saveDayPlans([DayPlanRow(id: "d", title: "Zahnärztin", startDay: "2026-01-05", minute: 600, durationMin: 30, weekdays: [2, 4], remindBefore: 15, createdTs: 13)])
        try await store.addQuickSet(QuickSetRow(id: "q", day: "2026-01-05", ts: 13, move: "pushUps", reps: 20))
        try await store.setDayPlanTick(planId: "d", day: "2026-01-05", state: "done", at: 14)
        try await store.setMealPlanTick(MealPlanTick(foodId: "bls:G620100", grams: 300, throughDay: "2026-01-08", tickedTs: 9))
    }

    private func digest(_ path: String) async throws -> [String: StoreContentDigest.Table] {
        let store = try await WhoopStore(path: path)
        let all = try await store.registryWriter.read { db in try StoreContentDigest.tables(db, includeRowid: false) }
        let mine = Set(Self.added.flatMap(\.tables))
        return all.filter { mine.contains($0.key) }
    }

    private func backUp(_ source: URL) throws -> URL {
        let backup = dir.appendingPathComponent("NOOP.noopbak")
        try BackupArchive.writeVerified(dbURL: source, to: backup, settingsJSON: nil,
                                        manifestJSON: BackupArchive.manifestJSON(appVersion: "1", appBuild: "1", platform: "test"),
                                        scratchRoot: dir)
        XCTAssertEqual(BackupArchive.verifyWritten(at: backup), .intact)
        return backup
    }

    private func restore(_ backup: URL, over live: URL) throws {
        let outcome = BackupArchive.restore(from: backup, toDatabaseAt: live.path, scratchRoot: dir,
                                            willReplaceDatabase: {}, applySettings: { _ in })
        guard case .imported = outcome else { return XCTFail("restore failed: \(outcome)") }
    }

    func testEveryNewTableComesBackFromABackupRowForRow() async throws {
        let source = dir.appendingPathComponent("source.sqlite"), live = dir.appendingPathComponent("live.sqlite")
        let store = try await WhoopStore(path: source.path)
        try await fill(store)
        try await store.checkpointWAL()
        _ = try await WhoopStore(path: live.path)
        let before = try await digest(source.path)
        for (table, value) in before { XCTAssertGreaterThan(value.rows, 0, "\(table) is not filled by this test") }
        XCTAssertEqual(before.count, Self.added.flatMap(\.tables).count)

        try restore(try backUp(source), over: live)
        let after = try await digest(live.path)
        XCTAssertEqual(after, before)
    }

    /// A restore the wearer chose brings everything back that the backup holds, also what was deleted here since.
    func testARestoreIsNotHeldBackByADeletion() async throws {
        let live = dir.appendingPathComponent("live.sqlite")
        let store = try await WhoopStore(path: live.path)
        try await store.upsertBodyWeights([BodyWeightRow(id: "w", deviceId: WhoopStore.noopWeightSourceId, day: "2026-01-03", takenAt: 1_767_430_000,
                                                         weightKg: 80, source: "manual", note: nil)])
        try await store.checkpointWAL()
        let backup = try backUp(live)
        try await store.deleteBodyWeight(id: "w")
        try await store.checkpointWAL()
        try restore(backup, over: live)
        let restored = try await WhoopStore(path: live.path)
        let weights = try await restored.bodyWeights(deviceId: WhoopStore.noopWeightSourceId)
        XCTAssertEqual(weights.map(\.id), ["w"])
        let marks = try await restored.registryWriter.read { try Int.fetchOne($0, sql: "SELECT COUNT(*) FROM removedEntry") }
        XCTAssertEqual(marks, 0, "the backup's own marks, and it has none")
    }

    func testABackupFromBeforeTheseTablesRestoresWithThemEmpty() async throws {
        // A store as the release before left it: without these tables and without their migrations on record.
        let old = dir.appendingPathComponent("old.sqlite"), live = dir.appendingPathComponent("live.sqlite")
        let store = try await WhoopStore(path: old.path)
        try await store.saveFastingWindow(FastingWindow(id: "kept", startTs: 5, createdTs: 5))
        try await store.registryWriter.write { db in
            // The one column of the round, on a table that is older than it.
            try db.execute(sql: "ALTER TABLE foodRecipe DROP COLUMN cookedGrams; DELETE FROM grdb_migrations WHERE identifier = 'v140-food-recipe-cooked-weight'")
            for step in Self.added {
                for table in step.tables { try db.execute(sql: "DROP TABLE \(table)") }
                try db.execute(sql: "DELETE FROM grdb_migrations WHERE identifier = ?", arguments: [step.migration])
                XCTAssertEqual(db.changesCount, 1, step.migration)
            }
        }
        try await store.checkpointWAL()
        let backup = try backUp(old)

        // The phone it lands on has rows of its own in the new tables; a restore replaces the whole store.
        let current = try await WhoopStore(path: live.path)
        try await fill(current)
        try await current.checkpointWAL()
        try restore(backup, over: live)

        let restored = try await digest(live.path)
        XCTAssertEqual(restored.count, Self.added.flatMap(\.tables).count, "opening the restored store adds the tables")
        for (table, value) in restored { XCTAssertEqual(value.rows, 0, table) }
        let kept = try await WhoopStore(path: live.path).fastingWindow(id: "kept")
        XCTAssertNotNil(kept)
    }
}
