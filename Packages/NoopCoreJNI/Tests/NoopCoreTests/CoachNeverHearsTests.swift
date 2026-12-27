import Foundation
import XCTest
import StrandAnalytics
@testable import StrandCore
import SemanticMemory
import WhoopStore
@testable import NoopCore

/// The sober counter, the medication list and the body scan never reach the coach, whatever the wearer allows. Everything
/// is seeded under names that stand nowhere else, every data grant is on, and all that a model could be given is searched.
@MainActor
final class CoachNeverHearsTests: XCTestCase {
    private let zone = TimeZone.current
    private var now: Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Date())! }

    /// Words of the sober counter and of the medication list.
    private let secret = ["Quittenbrand", "Zwetschgenmut", "Walnusspfad", "Xantorol", "Birnenmus"]
    /// Tools that store something or ask a service: they give the model nothing of the store it did not write itself.
    private static let writes: Set<CoachTool> = [
        .rememberFact, .updateFact, .forgetFact, .logCaffeine, .logJournal, .logLabMarker, .logWeight, .proposePlan, .proposeGoalSetup,
        .findHevyExercises, .hevyRoutines, .proposeHevyRoutine, .proposeHevyWorkout, .proposeDietChange, .proposeStrengthPlan,
        .proposeTrainingPlan, .reviseTrainingPlan, .importTrainingPlan]

    private struct Seeded { var engine: AICoachEngine, reader: StoreReader, medicine: String, medicineName: String }

    private func seeded(taken: Bool) async throws -> Seeded {
        CoreCoach.resetForTesting()
        let store = try await WhoopStore.inMemory()
        let reader = StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: [])
        let ts = Int(now.timeIntervalSince1970), today = StoreReader.localDayKey(now)

        // The sober counter with a named habit, a relapse and an urge, each with a note.
        func sober(_ op: String, _ more: [String: Any]) async throws -> [String: Any] {
            let answer = await CoreSober.run(op, more.merging(["now": ts, "timeZone": zone.identifier]) { a, _ in a }, store: store, reader: reader)
            let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any], answer)
            XCTAssertNil(object["error"], answer)
            return object
        }
        _ = try await sober("sober.start", ["kind": "custom", "customName": "Quittenbrand", "since": ts - 40 * 86_400, "noticeConfirmed": true])
        let id = try await store.soberHabits()[0].id
        _ = try await sober("sober.urge", ["id": id, "at": ts - 90_000, "strength": 3, "note": "Walnusspfad"])
        _ = try await sober("sober.relapse", ["id": id, "at": ts - 86_400, "note": "Zwetschgenmut"])

        // A medicine the wearer logged in the journal and shared with the coach there, and an ordinary habit beside it.
        let entries = await JournalBook.entries(reader: reader, today: today, languageTag: "en")
        let medicine = try XCTUnwrap(entries.first { $0.category == JournalBehaviourCategory.medication.rawValue && $0.kind != "derived" })
        try await JournalBook.updateSetting(store: store, id: medicine.id) { $0.active = true; $0.coachPrivate = false }
        try await JournalBook.updateSetting(store: store, id: "read_in_bed") { $0.active = true }
        var events: [JournalEvent] = [], daily: [DailyMetric] = []
        for back in 0..<60 {
            let day = WallClock.shift(today, by: -back), at = ts - back * 86_400
            for (i, id) in [medicine.id, "read_in_bed"].enumerated() {
                events.append(JournalEvent(id: "\(id)\(back)", behaviourId: id, day: day, ts: at, answer: (back + i) % 2 == 0, createdTs: at, updatedTs: at))
            }
            daily.append(DailyMetric(day: day, totalSleepMin: 430, efficiency: 0.9, deepMin: 80, remMin: 90, lightMin: 260, disturbances: 3,
                                     restingHr: 52, avgHrv: back % 2 == 0 ? 70 : 50, recovery: back % 2 == 0 ? 80 : 40, strain: 30, exerciseCount: 0))
        }
        try await store.upsertJournalEvents(events)
        _ = try await store.upsertDailyMetrics(daily, deviceId: "my-whoop-noop")
        try await store.replaceBehaviourEffects([medicine.id, "read_in_bed"].map(effect))

        if taken {
            let m = try await MedicationJournal.take(.init(behaviourId: medicine.id), as: .init(name: "Xantorol", note: "Vor dem Birnenmus", times: [480]),
                                                     store: store, now: ts - 86_400, timeZone: zone)
            let count = try await MedicationJournal.answer(.taken, [.init(medicationId: m.id, day: today, minute: 480)], store: store, now: ts, timeZone: zone)
            XCTAssertEqual(count, 1)
        }

        let settings = CoreGoals.Settings(profileSex: "male", lastSync: nil, agelessEnabled: false, dismissedWorkoutSpans: [])
        let engine = await CoreCoach.engineForTesting(reader: reader, settings: settings, op: "coach.send", now: now)
        engine.dataConsent = true
        engine.toolConsent = ToolConsent(enabled: Set(CoachPurpose.allCases))
        return Seeded(engine: engine, reader: reader, medicine: medicine.id, medicineName: JournalAnswers.displayName(medicine.id, languageTag: "en"))
    }

    private func effect(_ id: String) -> BehaviourEffectRow {
        BehaviourEffectRow(behaviourId: id, outcome: "recovery", kind: "occurrence", window: "90", lag: 1, nWith: 30, nWithout: 30, delta: -9,
                           adjustedDelta: -9, cohensD: -0.9, stage: "clear", shown: true, computedDay: StoreReader.localDayKey(now))
    }

    /// All a model could be given over this store: the context with and without tools, every tool that only reads, the
    /// prompt of the journal suggestions, the evening letter's questions and the documents of the memory.
    private func everything(_ s: Seeded) async throws -> [(String, String)] {
        var out = [("system prompt", s.engine.systemPrompt), ("context", await s.engine.buildFullContext()), ("tool context", s.engine.toolModeContext),
                   ("patterns", await s.engine.onDeviceSignalsBlock(limit: 6, includeSensitiveLogs: true))]
        let kinds: [CoachTool: [[String: Any]]] = [.myLogs: ["caffeine", "journal", "lab", "hydration", "mood"].map { ["kind": $0, "days": 90] },
                                                   .sensitiveLogs: [["days": 90]], .personalPatterns: [["limit": 10]]]
        for tool in CoachTool.allCases where !Self.writes.contains(tool) {
            for input in kinds[tool] ?? [[:]] { out.append((tool.rawValue, await s.engine.runCoachTool(tool.rawValue, input: input))) }
        }
        let today = StoreReader.localDayKey(now)
        let context = await JournalSuggestions.context(reader: s.reader, today: today, languageTag: "en")
        out.append(("journal suggestions", JournalSuggestions.prompt(context: context, goals: [], chatMentions: [], languageTag: "en")))
        out.append(("evening question", await s.engine.letterQuestions(day: today).map { $0.id + " " + $0.name }.joined(separator: "\n")))
        out.append(("habits", JournalBook.latestHabits.joined(separator: "\n")))
        let journal = await s.engine.repo.coachJournalEntries()
        out.append(("memory", CoachSemanticMemory.documents(facts: [], conversations: [], journalEntries: journal, proposals: [],
                                                            allowedScopes: Set(SemanticConsentScope.allCases)).map(\.text).joined(separator: "\n")))
        return out
    }

    func testNothingOfTheSoberCounterOrTheMedicationListReachesTheCoach() async throws {
        let s = try await seeded(taken: true)
        defer { CoreCoach.resetForTesting() }
        let all = try await everything(s)
        for (place, text) in all {
            for word in secret + [s.medicine, s.medicineName] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains(word), "\(place) holds \(word): \(text.prefix(600))")
            }
        }
        // The test sees what the coach reads: the ordinary entry beside it is there.
        let read = JournalAnswers.displayName("read_in_bed", languageTag: "en")
        for place in ["get_my_logs", "patterns", "memory"] {
            XCTAssertTrue(all.contains { $0.0 == place && $0.1.localizedCaseInsensitiveContains(read) }, place)
        }
    }

    /// The other direction: before it is on the list, an entry the wearer shares with the coach in the journal is read there.
    func testAnEntryTheWearerSharesInTheJournalIsReadUntilItIsOnTheList() async throws {
        let s = try await seeded(taken: false)
        defer { CoreCoach.resetForTesting() }
        let all = try await everything(s)
        for place in ["get_my_logs", "patterns", "journal suggestions", "habits"] {
            XCTAssertTrue(all.contains { $0.0 == place && ($0.1.localizedCaseInsensitiveContains(s.medicineName) || $0.1.contains(s.medicine)) }, place)
        }
    }

    /// The body scan has no page or table here yet. When it comes, the coach's own code still names neither it nor the other two.
    func testTheCoachsCodeNamesNoneOfTheThree() throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        func swift(_ folder: String, _ of: (String) -> Bool = { _ in true }) throws -> [URL] {
            let url = root.appendingPathComponent(folder)
            return try FileManager.default.contentsOfDirectory(atPath: url.path).filter { $0.hasSuffix(".swift") && of($0) }.map(url.appendingPathComponent)
        }
        let files = try swift("Strand/AI") + swift("Packages/NoopCoreJNI/Sources/NoopCore") { $0.hasPrefix("CoreCoach") }
        XCTAssertGreaterThan(files.count, 60)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for word in ["Sober", "soberHabit", "MedicationPlan", "MedicationJournal", ".medications(", "medicationDoses", "BodyScan", "bodyScan"] {
                XCTAssertFalse(text.contains(word), "\(file.lastPathComponent) names \(word)")
            }
        }
    }
}
