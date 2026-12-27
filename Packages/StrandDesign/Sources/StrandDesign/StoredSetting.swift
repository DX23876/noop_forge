import Combine
import Foundation
import SwiftUI

/// `@AppStorage` that updates a view only when its OWN setting changed.
///
/// SwiftUI watches a setting by key-value observing, which reads a dot in the key as a path. For a key with a dot
/// (`noop.tabSwipe`, nearly every key here) it falls back to "some setting changed", so each save anywhere in the app
/// rebuilt every open page, also when the same value was saved again. Measured on an iPhone 13 Pro (2026-12-24): the tab
/// shell was rebuilt 39 times in the first 15 seconds without one tab switch, and every page with it.
///
/// Each app module names this type `AppStorage`, so the call sites read as before. Keys, stored values and defaults are the
/// same; nothing is migrated.
///
/// Analysis migration required: no.
@propertyWrapper
public struct StoredSetting<Value: StoredSettingValue>: DynamicProperty {
    private let cell: StoredSettingCell<Value>
    @ObservedObject private var observed: StoredSettingCell<Value>

    public var wrappedValue: Value {
        get { cell.value }
        nonmutating set { cell.value = newValue }
    }

    public var projectedValue: Binding<Value> { $observed.value }

    public init(wrappedValue: Value, _ key: String, store: UserDefaults? = nil) {
        let cell = StoredSettingHub.shared.cell(key, fallback: wrappedValue, store: store ?? .standard)
        self.cell = cell
        _observed = ObservedObject(wrappedValue: cell)
    }

    /// A setting that may be absent: `@AppStorage("key") var name: String?`.
    public init(_ key: String, store: UserDefaults? = nil) where Value: ExpressibleByNilLiteral {
        self.init(wrappedValue: nil, key, store: store)
    }
}

/// A value `UserDefaults` keeps as it is. Reading follows `@AppStorage`: absent is nil, and a launch argument such as
/// `-noop.tabSwipe YES` converts the way the typed accessors do.
public protocol StoredSettingValue: Hashable {
    static func stored(in store: UserDefaults, forKey key: String) -> Self?
    func save(in store: UserDefaults, forKey key: String)
}

extension Bool: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> Bool? {
        store.object(forKey: key) == nil ? nil : store.bool(forKey: key)
    }
    public func save(in store: UserDefaults, forKey key: String) { store.set(self, forKey: key) }
}

extension Int: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> Int? {
        store.object(forKey: key) == nil ? nil : store.integer(forKey: key)
    }
    public func save(in store: UserDefaults, forKey key: String) { store.set(self, forKey: key) }
}

extension Double: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> Double? {
        store.object(forKey: key) == nil ? nil : store.double(forKey: key)
    }
    public func save(in store: UserDefaults, forKey key: String) { store.set(self, forKey: key) }
}

extension String: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> String? { store.string(forKey: key) }
    public func save(in store: UserDefaults, forKey key: String) { store.set(self, forKey: key) }
}

extension Data: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> Data? { store.data(forKey: key) }
    public func save(in store: UserDefaults, forKey key: String) { store.set(self, forKey: key) }
}

extension Optional: StoredSettingValue where Wrapped: StoredSettingValue {
    public static func stored(in store: UserDefaults, forKey key: String) -> Wrapped?? {
        Wrapped.stored(in: store, forKey: key).map(Optional.some)
    }
    public func save(in store: UserDefaults, forKey key: String) {
        if let self { self.save(in: store, forKey: key) } else { store.removeObject(forKey: key) }
    }
}

/// One setting with its default, shared by every view that reads it.
public final class StoredSettingCell<Value: StoredSettingValue>: ObservableObject, StoredSettingWatching, @unchecked Sendable {
    public let objectWillChange = ObservableObjectPublisher()
    private let store: UserDefaults
    private let key: String
    private let fallback: Value
    /// The value the views were last told about. Main thread only.
    private var announced: Value

    init(key: String, fallback: Value, store: UserDefaults) {
        self.store = store
        self.key = key
        self.fallback = fallback
        announced = Value.stored(in: store, forKey: key) ?? fallback
    }

    /// Read from the store each time, so a view never shows an older value than the rest of the app reads.
    var value: Value {
        get { Value.stored(in: store, forKey: key) ?? fallback }
        set {
            if Thread.isMainThread { announce(newValue) }
            newValue.save(in: store, forKey: key)
        }
    }

    func check() { announce(value) }

    func tell() {
        announced = value
        objectWillChange.send()
    }

    private func announce(_ value: Value) {
        guard value != announced else { return }
        announced = value
        objectWillChange.send()
    }
}

protocol StoredSettingWatching: AnyObject, Sendable {
    /// Tells the views when the value is another than last time.
    func check()
    /// Tells the views in any case.
    func tell()
}

/// Hears "some setting changed" once for the whole app and passes it on only to the settings whose value is different.
final class StoredSettingHub: @unchecked Sendable {
    static let shared = StoredSettingHub()

    private struct Key: Hashable {
        let store: ObjectIdentifier
        let key: String
        let fallback: AnyHashable
        let type: ObjectIdentifier
    }

    private let lock = NSLock()
    /// Kept for the app's lifetime. Bounded by the settings in the code; a cell holds its store, so the identifier in the
    /// key stays its own.
    private var cells: [Key: any StoredSettingWatching] = [:]
    private var checkIsPending = false
    /// The settings nearly every page shows (`FollowsSettings.everywhere`).
    private var everywhere: SettingsWatch?

    private init() {
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in
            StoredSettingHub.shared.settingsChanged()
        }
    }

    func cell<Value: StoredSettingValue>(_ key: String, fallback: Value, store: UserDefaults) -> StoredSettingCell<Value> {
        let id = Key(store: ObjectIdentifier(store), key: key, fallback: AnyHashable(fallback),
                     type: ObjectIdentifier(Value.self))
        return lock.withLock {
            if let known = cells[id] as? StoredSettingCell<Value> { return known }
            let made = StoredSettingCell(key: key, fallback: fallback, store: store)
            cells[id] = made
            return made
        }
    }

    func watch(_ keys: [String], store: UserDefaults) -> SettingsWatch {
        let names = keys.sorted()
        let id = Key(store: ObjectIdentifier(store), key: "", fallback: AnyHashable(names),
                     type: ObjectIdentifier(SettingsWatch.self))
        return lock.withLock {
            if let known = cells[id] as? SettingsWatch { return known }
            let made = SettingsWatch(keys: names, store: store)
            cells[id] = made
            return made
        }
    }

    func announceToAll(_ keys: [String], store: UserDefaults) {
        lock.withLock { everywhere = SettingsWatch(keys: keys, store: store) }
    }

    /// The notification arrives on the thread that saved. Views are told on the main thread, in the same pass when the save
    /// was made there; saves from other threads are gathered into one check.
    private func settingsChanged() {
        if Thread.isMainThread { return checkAll() }
        let schedules = lock.withLock {
            defer { checkIsPending = true }
            return !checkIsPending
        }
        guard schedules else { return }
        DispatchQueue.main.async {
            self.lock.withLock { self.checkIsPending = false }
            self.checkAll()
        }
    }

    private func checkAll() {
        let (all, everywhere) = lock.withLock { (Array(cells.values), self.everywhere) }
        // A unit or the clock format stands on pages that only read it through a helper, so those hear it all.
        if everywhere?.changed() == true {
            for cell in all { cell.tell() }
        } else {
            for cell in all { cell.check() }
        }
    }
}
