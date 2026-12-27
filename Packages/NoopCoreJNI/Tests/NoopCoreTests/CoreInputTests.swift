import Foundation
import XCTest
import StrandCore
import StrandTraining
import WhoopStore
@testable import NoopCore

/// The bridge of the three readers (`SpokenSet`, `QuickLine`, `LabReport`): what Kotlin sends arrives, and what comes back is a
/// proposal while the store stays as it was.
final class CoreInputTests: XCTestCase {
    private func object(_ answer: String?) throws -> [String: Any] {
        let text = try XCTUnwrap(answer)
        return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any], text)
    }

    func testASpokenSetComesBackAsAProposalWithTheUnitThatWasMeant() async throws {
        let bench = try XCTUnwrap(TrainingStarterCatalog.exercises.first { $0.mode == .weightReps })
        let last = try JSONSerialization.jsonObject(with: JSONEncoder().encode(NativeWorkoutSet(index: 0, weightKg: 80, reps: 8)))
        let same = try object(await CoreInput.run("input.set", ["alternatives": ["same again"], "language": "en", "unit": "kg", "exerciseId": bench.id, "lastSet": last], store: nil))
        let proposal = try XCTUnwrap((same["proposals"] as? [[String: Any]])?.first)
        XCTAssertEqual((proposal["weight"] as? [String: Any])?["kg"] as? Double, 80)
        XCTAssertEqual((proposal["reps"] as? [String: Any])?["value"] as? Int, 8)
        let pounds = try object(await CoreInput.run("input.set", ["alternatives": ["185 for 5"], "language": "en", "unit": "lb", "exerciseId": bench.id], store: nil))
        let weight = try XCTUnwrap(((pounds["proposals"] as? [[String: Any]])?.first)?["weight"] as? [String: Any])
        XCTAssertEqual(weight["amount"] as? Double, 185); XCTAssertEqual(weight["unit"] as? String, "lb")
        let refused = try object(await CoreInput.run("input.set", ["alternatives": ["what is the weather"], "language": "en"], store: nil))
        XCTAssertEqual((refused["proposals"] as? [Any])?.count, 0); XCTAssertNotNil(refused["refusal"])
    }

    /// From the words to the row in the open workout, as Android's logger does it.
    func testASpokenSetIsShownThenSavedInItsRow() async throws {
        let store = try await WhoopStore.inMemory(), bench = "noop:barbell-bench-press", now = Int(Date().timeIntervalSince1970)
        try await store.upsertTrainingExercises(TrainingStarterCatalog.exercises, nowTs: 1)
        let gone = try object(await CoreInput.run("input.spoken", ["alternatives": ["80 kilos for 8"], "language": "en"], store: store))
        XCTAssertEqual(gone["error"] as? String, "draft")
        let listening = try object(await CoreInput.run("input.spoken", ["language": "en"], store: store))
        XCTAssertNotNil(listening["words"])
        var draft = WorkoutDraft(title: "T", startedAt: now - 60, plannedDay: "2026-12-27", updatedAt: now - 60)
        NativeWorkoutEngine.addExercise(bench, to: &draft, sets: [.init(index: 0, weightKg: 60, reps: 10)], definition: TrainingStarterCatalog.exercises.first { $0.id == bench })
        try await store.saveWorkoutDraft(draft)
        let entry = draft.exercises[0].id.uuidString

        let read = try object(await CoreInput.run("input.spoken", ["alternatives": ["80 kilos"], "entry": entry, "language": "en"], store: store))
        let card = try XCTUnwrap(((read["answer"] as? [String: Any])?["cards"] as? [[String: Any]])?.first, "\(read)")
        XCTAssertEqual(card["ready"] as? Bool, false)
        XCTAssertEqual((card["asks"] as? [[String: Any]])?.first?["field"] as? String, "reps")
        let refused = await CoreTraining.saveSpoken(store: store, args: ["proposal": card["proposal"] as Any, "entry": entry], reader: nil, dismissedWorkoutSpans: [])
        XCTAssertEqual(refused.error, "args", "a set with a missing number is not saved")

        let filled = try object(await CoreInput.run("input.spokenFill", ["proposal": card["proposal"] as Any, "field": "reps", "typed": "8", "language": "en"], store: store))
        let ready = try XCTUnwrap(filled["card"] as? [String: Any])
        XCTAssertEqual(ready["ready"] as? Bool, true)
        let saved = await CoreTraining.saveSpoken(store: store, args: ["proposal": ready["proposal"] as Any, "entry": entry], reader: nil, dismissedWorkoutSpans: [])
        XCTAssertNil(saved.error); XCTAssertTrue(saved.isNew); XCTAssertEqual(saved.exercise, entry)
        let kept = try await store.workoutDraft()
        let set = try XCTUnwrap(kept?.exercises.first?.sets.first)
        XCTAssertEqual(set.weightKg, 80); XCTAssertEqual(set.reps, 8); XCTAssertTrue(set.isCompleted)
        XCTAssertEqual(set.id.uuidString, saved.set)

        let nonsense = try object(await CoreInput.run("input.spoken", ["alternatives": ["what is the weather"], "entry": entry, "language": "en"], store: store))
        XCTAssertNotNil((nonsense["answer"] as? [String: Any])?["refusal"])
    }

    /// What could not be read is told apart from "there is none" and from "not understood".
    func testBrokenArgumentsAreAnError() async throws {
        for op in ["input.set", "input.line", "input.lab"] {
            let empty = try object(await CoreInput.run(op, [:], store: nil))
            XCTAssertNotNil(empty["error"], op)
        }
        let broken = try object(await CoreInput.run("input.set", ["text": "80 for 8", "language": "en", "lastSet": ["reps": "eight"]], store: nil))
        XCTAssertNotNil(broken["error"])
        XCTAssertNil(broken["proposals"])
        let none = try object(await CoreInput.run("input.set", ["text": "80 for 8", "language": "en", "lastSet": NSNull()], store: nil))
        XCTAssertNil(none["error"])
    }

    func testALineFindsTheWearersOwnFoodAndStoresNothing() async throws {
        let store = try await WhoopStore.inMemory()
        let own = FoodItem(id: "own:1", source: .own, name: "Skyr Vanille", per100g: NutrientAmounts([.energyKcal: 70]))
        let kept = await FoodLibrary.saveOwn(store: store, own, origin: .own)
        XCTAssertNotNil(kept)
        let now = 1_770_000_000
        let line = try object(await CoreInput.run("input.line", ["text": "500 ml water and skyr", "language": "en", "now": now, "timeZone": "Europe/Berlin"], store: store))
        let entries = try XCTUnwrap(line["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.map { $0["kind"] as? String }, ["water", "food"], "\(line)")
        XCTAssertEqual(entries.last?["missing"] as? [String], ["amount"])
        let foods = try XCTUnwrap(line["foods"] as? [[String: Any]])
        XCTAssertEqual(foods.first?["entry"] as? Int, 1)
        XCTAssertEqual((foods.first?["items"] as? [[String: Any]])?.first?["name"] as? String, "Skyr Vanille")
        // The same reader as a meal typed on the Nutrition page: the food is weighed, and the guess says so.
        let weighed = try XCTUnwrap((line["lines"] as? [[String: Any]])?.first)
        XCTAssertEqual(weighed["entry"] as? Int, 1)
        XCTAssertEqual(((weighed["line"] as? [String: Any])?["item"] as? [String: Any])?["name"] as? String, "Skyr Vanille")
        XCTAssertEqual((weighed["line"] as? [String: Any])?["assumed"] as? Bool, true)
        let left = try object(await CoreInput.run("input.line", ["text": "the vanille sky is blue", "language": "en", "now": now], store: store))
        XCTAssertEqual((left["entries"] as? [Any])?.count, 0); XCTAssertEqual((left["leftover"] as? [Any])?.count, 1)
        let logged = try await store.recentFoods(limit: 5)
        XCTAssertTrue(logged.isEmpty)
    }

    func testALabReportKeepsWhatWasPrintedAndNamesTheMarkers() async throws {
        let answer = try object(await CoreInput.run("input.lab", ["text": "Entnahme: 12.03.2026\nKreatinin 0,92 mg/dl 0,70 - 1,20\nPhantasin 3,1 mg/l 1 - 2", "language": "de"], store: nil))
        XCTAssertEqual(answer["suggestedDay"] as? String, "2026-03-12")
        let finding = try XCTUnwrap((answer["findings"] as? [[String: Any]])?.first)
        XCTAssertEqual(finding["markerKey"] as? String, "creatinine")
        XCTAssertEqual(finding["printedValue"] as? String, "0,92"); XCTAssertEqual(finding["referenceText"] as? String, "0,70 - 1,20 mg/dl")
        XCTAssertEqual((answer["unassigned"] as? [[String: Any]])?.first?["reason"] as? String, "unknown")
        XCTAssertNotNil((answer["names"] as? [String: Any])?["creatinine"])
    }

    /// A photo arrives as words with their places, the same page recognised twice; a word without a place is an error, not a gap.
    func testAPhotographedReportArrivesAsWordsWithTheirPlaces() async throws {
        func page(_ shift: Int) -> [[String: Any]] {
            [("Potassium", 70), ("4.2", 600), ("mmol/L", 800), ("3.5-5.1", 1000)].map {
                ["text": $0.0, "x": $0.1 + shift, "y": 100, "width": $0.0.count * 15, "height": 30, "confidence": 95.0]
            }
        }
        func call(_ readings: [Any]) async throws -> [String: Any] {
            let json = String(decoding: try JSONSerialization.data(withJSONObject: ["readings": readings, "language": "en"]), as: UTF8.self)
            return try object(await CoreCall.run("input.lab", json))
        }
        let twice = try await call([page(0), page(1)]), once = try await call([page(0)])
        let sure = try XCTUnwrap((twice["findings"] as? [[String: Any]])?.first), alone = try XCTUnwrap((once["findings"] as? [[String: Any]])?.first)
        XCTAssertEqual(sure["markerKey"] as? String, "potassium"); XCTAssertEqual(sure["doubts"] as? [String], [])
        XCTAssertEqual(alone["doubts"] as? [String], ["recognition"])
        let broken = try await call([[["text": "Potassium", "x": 1]]])
        XCTAssertNotNil(broken["error"])
        let empty = try await call([])
        XCTAssertNotNil(empty["error"])
    }

    func testTheOperationsAreReachedThroughTheBridge() async throws {
        let answer = try object(await CoreCall.run("input.lab", #"{"text":"TSH 2.1 mIU/L"}"#))
        XCTAssertEqual((answer["findings"] as? [Any])?.count, 1)
    }
}
