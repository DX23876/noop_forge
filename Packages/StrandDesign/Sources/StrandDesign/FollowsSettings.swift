import Combine
import Foundation
import SwiftUI

/// Rebuilds a view when a setting it shows without holding it has changed.
///
/// `@AppStorage` (`StoredSetting`) covers a setting a view reads itself. Many views show one through a helper instead
/// (`TrainingPreferences.weightStep`, `DietPlan.decode(...)`, a list of names), where there is no single value to
/// declare. This line names what the view depends on:
///
///     @FollowsSettings(DietPlan.storageKey, BodyCare.settingsKey) private var followed
///
/// Without a key it follows the settings the whole app shows (`FollowsSettings.everywhere`): the units, the clock and the
/// like. A view with any `@AppStorage` or `@FollowsSettings` follows those anyway.
///
/// `Tools/settings_followed.py` finds a view that shows a setting and names it nowhere.
///
/// Analysis migration required: no.
@propertyWrapper
public struct FollowsSettings: DynamicProperty {
    @ObservedObject private var watch: SettingsWatch

    /// Nothing to read: declaring it is what counts. (A `Void` here draws a compiler warning at every use.)
    public var wrappedValue: Bool { true }

    public init(_ keys: String..., store: UserDefaults? = nil) {
        _watch = ObservedObject(wrappedValue: StoredSettingHub.shared.watch(keys, store: store ?? .standard))
    }

    public init() {
        _watch = ObservedObject(wrappedValue: StoredSettingHub.shared.watch([], store: .standard))
    }

    /// Names the settings nearly every page shows, once at launch. When one of them changes, every open page is rebuilt.
    /// Only for what the wearer changes now and then: a setting the app writes by itself would bring the rebuilds back
    /// that `StoredSetting` took away.
    public static func everywhere(_ keys: [String], store: UserDefaults = .standard) {
        StoredSettingHub.shared.announceToAll(keys, store: store)
    }
}

/// The settings one view names, compared as they are stored, whatever their type.
final class SettingsWatch: ObservableObject, StoredSettingWatching, @unchecked Sendable {
    let objectWillChange = ObservableObjectPublisher()
    private let store: UserDefaults
    private let keys: [String]
    /// The values the views were last told about. Main thread only.
    private var announced: [NSObject?]

    init(keys: [String], store: UserDefaults) {
        self.keys = keys
        self.store = store
        announced = Self.read(keys, store)
    }

    func check() {
        if changed() { objectWillChange.send() }
    }

    func tell() {
        _ = changed()
        objectWillChange.send()
    }

    /// Whether one of the values is another than last time.
    func changed() -> Bool {
        let now = Self.read(keys, store)
        guard now != announced else { return false }
        announced = now
        return true
    }

    private static func read(_ keys: [String], _ store: UserDefaults) -> [NSObject?] {
        keys.map { store.object(forKey: $0) as? NSObject }
    }
}
