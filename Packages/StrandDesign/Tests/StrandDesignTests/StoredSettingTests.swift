#if canImport(AppKit)
import AppKit
import SwiftUI
import XCTest
@testable import StrandDesign

/// `StoredSetting` behind the name `AppStorage`: a view follows its own setting and nothing else.
@MainActor
final class StoredSettingTests: XCTestCase {
    private var suite = ""
    private var store: UserDefaults!
    private var window: NSWindow?

    override func setUp() async throws {
        suite = "noop.storedsetting.\(UUID().uuidString)"
        store = UserDefaults(suiteName: suite)
        Builds.count = [:]
    }

    override func tearDown() async throws {
        window?.orderOut(nil)
        window = nil
        store.removePersistentDomain(forName: suite)
    }

    // MARK: views

    private enum Builds {
        nonisolated(unsafe) static var count: [String: Int] = [:]
        static func note(_ name: String) { count[name, default: 0] += 1 }
        /// The action the tile on screen would run when tapped.
        nonisolated(unsafe) static var tap: () -> Void = {}
    }

    private struct Page: View {
        @StoredSetting private var on: Bool
        let store: UserDefaults
        init(store: UserDefaults) {
            self.store = store
            _on = StoredSetting(wrappedValue: false, "probe.on", store: store)
        }
        var body: some View {
            let _ = Builds.note("page \(on)")
            VStack {
                Text(on ? "on" : "off")
                Tile(open: { on.toggle() })
                Reader(store: store)
            }
        }
    }

    /// Takes a closure, like every tab page: SwiftUI rebuilds it whenever its parent is rebuilt.
    private struct Tile: View {
        let open: () -> Void
        var body: some View {
            let _ = Builds.note("tile")
            let _ = Builds.tap = open
            Button("Open", action: open)
        }
    }

    /// Reads a setting of its own and has no closure, so a rebuilt parent alone must not rebuild it.
    private struct Reader: View {
        @StoredSetting private var name: String
        init(store: UserDefaults) { _name = StoredSetting(wrappedValue: "", "probe.name", store: store) }
        var body: some View {
            let _ = Builds.note("reader")
            Text(name)
        }
    }

    private func show(_ view: some View) {
        let window = NSWindow(contentRect: NSRect(x: -4000, y: -4000, width: 200, height: 200),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.orderFrontRegardless()
        self.window = window
        settle()
        Builds.count = [:]
    }

    private func settle() { RunLoop.main.run(until: Date().addingTimeInterval(0.08)) }

    // MARK: rebuilding

    func testAnUnrelatedSaveRebuildsNothing() {
        show(Page(store: store))
        for i in 0..<5 { store.set(i, forKey: "other.setting"); settle() }
        XCTAssertEqual(Builds.count, [:])
    }

    func testSavingTheSameValueRebuildsNothing() {
        store.set(true, forKey: "probe.on")
        show(Page(store: store))
        for _ in 0..<5 { store.set(true, forKey: "probe.on"); settle() }
        XCTAssertEqual(Builds.count, [:])
    }

    func testItsOwnSettingRebuildsThePageOnce() {
        show(Page(store: store))
        store.set(true, forKey: "probe.on"); settle()
        XCTAssertEqual(Builds.count, ["page true": 1, "tile": 1])
    }

    func testASaveFromAnotherThreadReachesThePage() {
        show(Page(store: store))
        nonisolated(unsafe) let store = store!
        let saved = expectation(description: "saved")
        DispatchQueue.global().async { store.set(true, forKey: "probe.on"); saved.fulfill() }
        wait(for: [saved], timeout: 2); settle()
        XCTAssertEqual(Builds.count["page true"], 1)
    }

    func testRemovingASettingBringsBackTheDefault() {
        store.set(true, forKey: "probe.on")
        show(Page(store: store))
        store.removeObject(forKey: "probe.on"); settle()
        XCTAssertEqual(Builds.count["page false"], 1)
    }

    func testTwoViewsWithOneSettingBothFollowIt() {
        show(VStack { Reader(store: store); Reader(store: store) })
        store.set("Ada", forKey: "probe.name"); settle()
        XCTAssertEqual(Builds.count["reader"], 2)
    }

    // MARK: FollowsSettings

    /// Shows a list a helper reads, which `@AppStorage` has no type for.
    private struct Listed: View {
        @FollowsSettings private var followed
        let store: UserDefaults
        init(store: UserDefaults) {
            self.store = store
            _followed = FollowsSettings("probe.list", "probe.count", store: store)
        }
        var body: some View {
            let _ = Builds.note("listed")
            Text(verbatim: (store.stringArray(forKey: "probe.list") ?? []).joined())
        }
    }

    func testAViewFollowsTheSettingsItNamesAndNoOther() {
        show(Listed(store: store))
        store.set(["a"], forKey: "probe.list"); settle()
        XCTAssertEqual(Builds.count, ["listed": 1])
        store.set(["a"], forKey: "probe.list"); settle()
        store.set(1, forKey: "other.setting"); settle()
        XCTAssertEqual(Builds.count, ["listed": 1], "the same list again and another setting change nothing")
        store.set(2, forKey: "probe.count"); settle()
        XCTAssertEqual(Builds.count, ["listed": 2])
    }

    /// A unit stands on pages that name it nowhere, so a change reaches every view with a setting, once.
    func testASettingOfTheWholeAppReachesEveryView() {
        FollowsSettings.everywhere(["probe.units"], store: store)
        defer { FollowsSettings.everywhere([]) }
        show(VStack { Listed(store: store); Reader(store: store) })
        store.set("imperial", forKey: "probe.units"); settle()
        XCTAssertEqual(Builds.count, ["listed": 1, "reader": 1])
        store.set("imperial", forKey: "probe.units"); settle()
        XCTAssertEqual(Builds.count, ["listed": 1, "reader": 1])
    }

    // MARK: SteadyPage

    private struct Shell: View {
        @StoredSetting private var tab: Int
        @State private var opens = 0
        init(store: UserDefaults) { _tab = StoredSetting(wrappedValue: 0, "probe.tab", store: store) }
        var body: some View {
            let _ = Builds.note("shell \(tab)")
            VStack {
                Text(verbatim: "\(tab)")
                SteadyPage { Tile(open: { opened(tab) }) }
            }
        }
        private func opened(_ tab: Int) {
            Builds.note("opened from \(tab) after \(opens)")
            opens += 1
        }
    }

    func testASteadyPageStaysWhileItsParentIsRebuilt() {
        show(Shell(store: store))
        store.set(1, forKey: "probe.tab"); settle()
        store.set(2, forKey: "probe.tab"); settle()
        XCTAssertEqual(Builds.count, ["shell 1": 1, "shell 2": 1], "the page with an action is not rebuilt")
    }

    /// The kept action belongs to the first build; it must still read the parent's setting and state as they are now.
    func testAKeptActionReadsTheParentAsItIsNow() {
        show(Shell(store: store))
        store.set(2, forKey: "probe.tab"); settle()
        Builds.tap(); settle()
        Builds.tap(); settle()
        XCTAssertEqual(Builds.count["opened from 2 after 0"], 1)
        XCTAssertEqual(Builds.count["opened from 2 after 1"], 1)
    }

    // MARK: reading and saving

    func testSavingThroughThePropertyAndTheBinding() {
        let setting = StoredSetting(wrappedValue: 3, "probe.number", store: store)
        XCTAssertEqual(setting.wrappedValue, 3)
        XCTAssertNil(store.object(forKey: "probe.number"), "reading a default saves nothing")
        setting.wrappedValue = 7
        XCTAssertEqual(store.integer(forKey: "probe.number"), 7)
        setting.projectedValue.wrappedValue = 9
        XCTAssertEqual(setting.wrappedValue, 9)
        XCTAssertEqual(store.integer(forKey: "probe.number"), 9)
    }

    func testADefaultChosenOnPurposeIsSaved() {
        StoredSetting(wrappedValue: false, "probe.choice", store: store).wrappedValue = false
        XCTAssertNotNil(store.object(forKey: "probe.choice"))
    }

    func testPlacesWithDifferentDefaultsKeepTheirOwn() {
        XCTAssertTrue(StoredSetting(wrappedValue: true, "probe.shared", store: store).wrappedValue)
        XCTAssertFalse(StoredSetting(wrappedValue: false, "probe.shared", store: store).wrappedValue)
    }

    func testAnOptionalSettingIsRemovedWithNil() {
        let setting = StoredSetting<String?>("probe.optional", store: store)
        XCTAssertNil(setting.wrappedValue)
        setting.wrappedValue = "x"
        XCTAssertEqual(store.string(forKey: "probe.optional"), "x")
        setting.wrappedValue = nil
        XCTAssertNil(store.object(forKey: "probe.optional"))
    }

    func testTextFromLaunchArgumentsReadsAsTheSettingsKind() {
        store.set("YES", forKey: "probe.flag"); store.set("12", forKey: "probe.int"); store.set("2.5", forKey: "probe.double")
        XCTAssertTrue(StoredSetting(wrappedValue: false, "probe.flag", store: store).wrappedValue)
        XCTAssertEqual(StoredSetting(wrappedValue: 0, "probe.int", store: store).wrappedValue, 12)
        XCTAssertEqual(StoredSetting(wrappedValue: 0.0, "probe.double", store: store).wrappedValue, 2.5)
    }
}
#endif
