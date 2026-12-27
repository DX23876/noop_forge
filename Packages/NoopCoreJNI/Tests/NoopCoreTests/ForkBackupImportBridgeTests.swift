import XCTest
import GRDB
@testable import NoopCore
import StrandCore
import StrandImport
import WhoopProtocol
import WhoopStore

/// A fork's backup over the bridge, from the picked file to the words on the screen, and the pass that scores its days.
/// The backup is made here from the schema fixture of WhoopStore's tests and made-up rows; no real person's data.
final class ForkBackupImportBridgeTests: XCTestCase {
    private var directory: URL!
    private let strap = WhoopRowFold.canonicalId
    /// Eight hours, two days ago.
    private lazy var start = Int(Calendar.current.startOfDay(for: Date()).timeIntervalSince1970) - 2 * 86_400 + 8 * 3600

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("fork-bridge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        ShadowSession.stop()
        try? FileManager.default.removeItem(at: directory)
    }

    private func database(_ sql: String = "") throws -> URL {
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../WhoopStore/Tests/WhoopStoreTests/Resources/sibling_v12_2_1_store.sql").standardizedFileURL
        let url = directory.appendingPathComponent("source-\(UUID().uuidString).sqlite")
        let queue = try DatabaseQueue(path: url.path)
        try queue.inDatabase { try $0.execute(sql: String(contentsOf: fixture, encoding: .utf8) + sql) }
        try queue.close()
        return url
    }

    /// The release's file: a ZIP with the database, the settings and the manifest that carries the fingerprint.
    private func zip(_ database: URL, settings: Data? = nil, name: String = "Annas Aura.noopbak") throws -> URL {
        let url = directory.appendingPathComponent(name)
        try BackupArchive.writeZip(dbURL: database, to: url, settingsJSON: settings,
                                   manifestJSON: BackupArchive.manifestJSON(appVersion: "12", appBuild: "1", platform: "ios"),
                                   scratchRoot: directory)
        return url
    }

    private func answer(_ file: URL, _ store: WhoopStore) async throws -> [String: Any] {
        let json = await CoreImport.run(kind: "forkBackup", path: file.path, deviceId: "", store: store)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    func testABackupFileBecomesAReportInWords() async throws {
        let medicines = try JSONSerialization.data(withJSONObject: ["items": [["item": "q:Ramipril", "times": [480]]]])
        let state = try PropertyListSerialization.data(fromPropertyList: ["noop.medicines.v1": medicines], format: .binary, options: 0)
        let settings = try JSONSerialization.data(withJSONObject: ["aura.state": state.base64EncodedString()])
        let file = try zip(try database("""
            INSERT INTO logEntry (id, deviceId, item, day, answer, source, createdAt) VALUES
              ('m', 'noop-log', 'q:Ramipril', '2026-06-02', 1, 'tap', 1), ('d', 'noop-log', 'detox', '2026-06-02', NULL, 'tap', 1);
            """), settings: settings)
        let store = try await WhoopStore.inMemory()
        let first = try await answer(file, store)
        XCTAssertNil(first["error"])
        let message = try XCTUnwrap(first["message"] as? String)
        for line in ["Added from your Aura backup:", "Weigh-ins: 2", "Food entries: 1", "Sober log: 1", "Medications: 1"] {
            XCTAssertTrue(message.split(separator: "\n").contains(Substring(line)), "\(line) missing in\n\(message)")
        }
        let taken = try await store.registryWriter.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM journal WHERE question LIKE '%Ramipril%'")
        }
        XCTAssertEqual(taken, 0, "a dose is not a journal answer")

        let second = try await answer(file, store)
        XCTAssertEqual(second["recordCount"] as? Int, 0)
        XCTAssertTrue(try XCTUnwrap(second["message"] as? String).hasPrefix("Nothing new."))
        let left = try FileManager.default.contentsOfDirectory(atPath: directory.path).filter { $0.hasPrefix("fork-backup-") }
        XCTAssertEqual(left, [], "the unpacked copy is gone")
    }

    /// The preview asks with the same numbers the report gives afterwards, corrected nights in a line of their own.
    func testThePreviewSaysWhatTheImportThenDoes() async throws {
        let from = 1_780_000_000
        let file = try zip(try database("""
            INSERT INTO sleepSession (deviceId, startTs, endTs, efficiency, userEdited, startTsAdjusted)
              VALUES ('my-whoop-noop', \(from), \(from + 28_800), 0.9, 1, \(from + 3_600));
            """))
        let store = try await WhoopStore.inMemory()
        try await store.upsertSleepSessions([.init(startTs: from, endTs: from + 25_200, efficiency: 0.8, restingHr: nil, avgHrv: nil, stagesJSON: nil)], deviceId: "my-whoop-noop")
        let json = await CoreImport.preview(path: file.path, store: store)
        let preview = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
        let before = try XCTUnwrap(preview["message"] as? String), nights = "Nights here with the times you corrected in Aura: 1"
        XCTAssertTrue(before.hasPrefix("What this import does:"), before)
        XCTAssertTrue(before.contains(nights), before)
        let first = try await answer(file, store)
        XCTAssertTrue(try XCTUnwrap(first["message"] as? String).contains(nights))
        XCTAssertEqual((preview["counts"] as? [String: Int])?["replacedNights"], 1)
        XCTAssertEqual(preview["recordCount"] as? Int, first["recordCount"] as? Int)
        let second = try await answer(file, store)
        XCTAssertFalse(try XCTUnwrap(second["message"] as? String).contains(nights))
    }

    /// The stages of a night that took over the other app's times come from the readings here; without readings the night
    /// stands as it was imported.
    func testATakenOverNightIsStagedFromOurReadings() async throws {
        let from = 1_780_000_000, bed = from + 3_600, wake = from + 28_800
        let theirs = "[{\"start\":\(bed),\"end\":\(wake),\"stage\":\"deep\"}]"
        let file = try zip(try database("""
            INSERT INTO sleepSession (deviceId, startTs, endTs, efficiency, userEdited, startTsAdjusted, stagesJSON)
              VALUES ('my-whoop-noop', \(from), \(wake), 0.9, 1, \(bed), '\(theirs)');
            """))
        for hasReadings in [true, false] {
            let store = try await WhoopStore.inMemory()
            if hasReadings {
                var hr: [HRSample] = [], rr: [RRInterval] = []
                for t in from..<wake {
                    let bpm = 56.0 + 3.0 * sin(Double(t - from) / 5_400.0 * 2 * .pi) + Double((t * 7) % 3) - 1.0
                    hr.append(HRSample(ts: t, bpm: Int(bpm.rounded())))
                    rr.append(RRInterval(ts: t, rrMs: Int((60_000.0 / bpm).rounded()) + (t % 5) * 6 - 12))
                }
                try await store.insert(Streams(hr: hr, rr: rr), deviceId: "my-whoop")
            }
            try await store.upsertSleepSessions([.init(startTs: from, endTs: from + 25_200, efficiency: 0.8, restingHr: nil, avgHrv: nil, stagesJSON: "[]")], deviceId: "my-whoop-noop")
            _ = try await answer(file, store)
            let rows = await EditedSleepHeal.heal(store: store, strapId: "my-whoop", computedId: "my-whoop-noop", from: from - 86_400, to: wake + 86_400,
                                                  unchangedDays: [], tzOffsetSeconds: 0, staging: .init(method: .v3, motionAwareWake: false), lastSignature: nil, saveSignature: { _ in })
            let night = try XCTUnwrap(rows.first { $0.startTs == from })
            XCTAssertEqual(night.effectiveStartTs, bed)
            XCTAssertEqual(night.endTs, wake)
            if hasReadings { XCTAssertNotEqual(night.stagesJSON, theirs) } else { XCTAssertEqual(night.stagesJSON, theirs) }
        }
    }

    func testABareDatabaseIsTakenTooAndStaysAsItWas() async throws {
        let file = try database()
        let before = try Data(contentsOf: file)
        let answer = try await answer(file, try await WhoopStore.inMemory())
        XCTAssertGreaterThan(try XCTUnwrap(answer["recordCount"] as? Int), 5)
        XCTAssertEqual(try Data(contentsOf: file), before)
    }

    func testAnotherFileSaysWhatItIs() async throws {
        let store = try await WhoopStore.inMemory()
        let ownPath = directory.appendingPathComponent("own.sqlite").path
        do {
            let own = try await WhoopStore(path: ownPath)
            try await own.checkpointWAL()
        }
        let ownBackup = try zip(URL(fileURLWithPath: ownPath), name: "own.noopbak")
        let text = directory.appendingPathComponent("letter.txt")
        try Data("Dear Anna".utf8).write(to: text)
        let whole = try Data(contentsOf: try zip(try database()))
        let half = directory.appendingPathComponent("half.noopbak")
        try whole.prefix(whole.count / 2).write(to: half)
        for (file, problem) in [(ownBackup, ImportProblem.ownBackup), (text, .wrongFile), (half, .unfinished)] {
            let answer = try await answer(file, store)
            XCTAssertEqual(answer["error"] as? String, problem.rawValue)
            XCTAssertEqual(answer["message"] as? String, ImportProblemText.message(problem, .forkBackup))
            XCTAssertFalse(try XCTUnwrap(answer["detail"] as? String).contains("Anna"))
        }
    }

    /// The days that got readings wait until a pass stored them, however far back they lie.
    func testTheNextPassScoresTheImportedDays() async throws {
        XCTAssertEqual(ShadowSession.start(path: directory.appendingPathComponent("core.sqlite").path, deviceId: strap), 0)
        let store = try XCTUnwrap(ShadowSession.storeAndPath?.store)
        func due() async throws -> Bool {
            let json = await CoreCall.run("older.toScore", "{}")
            let answer = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
            return answer["due"] as? Bool ?? false
        }
        var waits = try await due()
        XCTAssertFalse(waits)
        let far = start - 60 * 86_400
        let file = try zip(try database("""
            WITH RECURSIVE n(i) AS (SELECT 0 UNION ALL SELECT i + 5 FROM n WHERE i < 28800)
            INSERT INTO hrSample (deviceId, ts, bpm) SELECT 'my-whoop', \(far) + i, 60 + (i / 600) % 40 FROM n;
            """))
        let answer = try await answer(file, store)
        XCTAssertTrue(try XCTUnwrap(answer["message"] as? String).contains("Forge now works out the days with new readings."))
        waits = try await due()
        XCTAssertTrue(waits)
        var settings = CoreAnalysis.Settings.standard
        settings.historyRescore = true
        ShadowSession.send(.analyze(CoreAnalysis.Profile(age: 40, sex: "male", weightKg: 80, heightCm: 180, hrMaxOverride: 0), settings))
        await settle()
        waits = try await due()
        XCTAssertFalse(waits, "the pass notes the days itself")
        let day = StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval(far)))
        let scored = try await store.dailyMetrics(deviceId: strap + DeviceRegistryStore.computedSuffix, from: day, to: day)
        XCTAssertEqual(scored.count, 1, "a day two months back, beyond the ordinary pass")
    }

    private func settle() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            DispatchQueue.global().async { _ = ShadowSession.awaitQueuedEvents(); c.resume() }
        }
    }
}
