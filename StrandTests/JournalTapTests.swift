import Combine
import StrandCore
import WhoopStore
import XCTest
@testable import Strand

/// A tap on a yes or no of the journal shows at once and never disappears without a word (issue 196): the page used
/// to wait for the write, so a busy database looked like a dead button, and a refused write said nothing.
@MainActor
final class JournalTapTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var path: String { directory.appendingPathComponent("journal.sqlite").path }

    private func model(on store: WhoopStore) async throws -> JournalBookModel {
        let repo = Repository(deviceId: "journal-tap")
        repo.setStoreForTesting(store)
        let model = JournalBookModel()
        await model.load(repo: repo, day: JournalBookModel.today)
        return model
    }

    /// A store that asks for protein, as the wearer in the report had it.
    private func askingStore() async throws -> WhoopStore {
        let store = try await WhoopStore(path: path)
        try await JournalBook.updateSetting(store: store, id: "protein") { $0.active = true }
        return store
    }

    private func protein(_ page: JournalBook.DayPage?) -> JournalBook.Row? {
        page?.groups.flatMap(\.rows).first { $0.id == "protein" }
    }

    func testATapShowsBeforeItIsWritten() async throws {
        let model = try await model(on: try await askingStore())
        XCTAssertEqual(protein(model.page)?.state, "open")
        // `revision` counts finished writes, so a page seen at the old count was drawn before the write was done.
        let before = model.revision
        var shownEarly: Bool?
        let watch = model.$page.dropFirst().sink { [unowned model] page in
            if shownEarly == nil { shownEarly = model.revision == before && self.protein(page)?.answer == true }
        }
        defer { watch.cancel() }

        await model.answer("protein", yes: true)

        XCTAssertEqual(shownEarly, true, "the yes must stand on the page while the database is still busy")
        XCTAssertEqual(protein(model.page)?.state, "answered")
        XCTAssertEqual(protein(model.page)?.answer, true)
        XCTAssertNil(model.undo.notice)
    }

    func testARefusedAnswerGoesBackAndSaysSo() async throws {
        _ = try await askingStore()
        let model = try await model(on: try WhoopStore.readOnly(path: path))
        XCTAssertEqual(protein(model.page)?.state, "open")

        await model.answer("protein", yes: true)

        XCTAssertEqual(protein(model.page)?.state, "open", "an answer nobody stored must not stand on the page")
        XCTAssertEqual(model.undo.notice?.message,
                       String(localized: "Not saved. Your answer is as it was, tap again to try once more."))
        XCTAssertEqual(model.undo.notice?.canUndo, false)
    }

    func testTakingAnAnswerBackShowsBeforeItIsWritten() async throws {
        let store = try await askingStore()
        try await JournalBook.answer(store: store, day: JournalBookModel.today, id: "protein", answer: true)
        let model = try await model(on: store)
        XCTAssertEqual(protein(model.page)?.state, "answered")
        let before = model.revision
        var shownEarly: Bool?
        let watch = model.$page.dropFirst().sink { [unowned model] page in
            if shownEarly == nil { shownEarly = model.revision == before && self.protein(page)?.state == "open" }
        }
        defer { watch.cancel() }

        await model.clear("protein")

        XCTAssertEqual(shownEarly, true)
        XCTAssertEqual(protein(model.page)?.state, "open")
    }

    /// Two quick taps on one entry: the last one stands, whichever write lands first.
    func testTheLastOfTwoQuickTapsStands() async throws {
        let model = try await model(on: try await askingStore())
        // As the buttons do it: one task per tap, in the order of the taps.
        let yes = Task { await model.answer("protein", yes: true) }
        let no = Task { await model.answer("protein", yes: false) }
        await yes.value
        await no.value
        XCTAssertEqual(protein(model.page)?.answer, false)
        await model.reload()
        XCTAssertEqual(protein(model.page)?.answer, false, "the stored answer is the one on the page")
    }
}
