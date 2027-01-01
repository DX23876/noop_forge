#if os(iOS)
import Foundation
import SwiftUI
import UIKit
import StrandCore
import StrandDesign
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One of the wearer's own themes: the theme and its file's bytes, as stored.
struct UserTheme: Identifiable, Equatable {
    let theme: Theme
    let data: Data
    var id: String { theme.id }
}

/// A theme that did not pass the check, so it is not exported.
struct ThemeExportError: Error {}

/// What a theme file came to after the check: the bytes to store, the theme they draw, and the issues in plain words.
/// Errors block storing; warnings are shown and the wearer decides.
struct ThemeCheck {
    let data: Data?
    let theme: Theme?
    let errors: [String]
    let warnings: [String]

    var canStore: Bool { errors.isEmpty && data != nil && theme != nil }

    static func failed(_ message: String) -> ThemeCheck {
        ThemeCheck(data: nil, theme: nil, errors: [message], warnings: [])
    }
}

/// The wearer's own themes: kept as theme files in the App Group, or in Application Support without it
/// (`UserThemeFiles`), registered with the theme store at launch, and saved, duplicated, renamed, imported and deleted
/// here. A bundled theme can be copied, or changed in place: its file then holds the changed theme and what was changed
/// (`ThemeAdjustment`), and `resetAdjustment` deletes it, so the theme is the one that ships again.
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
@MainActor
final class UserThemeStore: ObservableObject {
    static let shared = UserThemeStore()

    @Published private(set) var themes: [UserTheme] = []
    /// The bundled themes the wearer changed in place, by id.
    @Published private(set) var adjusted: [String: UserTheme] = [:]
    /// The last save the wearer is told about ("Saved"): counted, so a second save starts the notice again, and timed,
    /// so a page built later (the shell is built again for a changed theme) shows only what is left of it. Kept here,
    /// above the shell, because a page's own state does not live through that rebuild.
    @Published private(set) var saveNotice: SaveNotice?

    struct SaveNotice: Equatable {
        let count: Int
        let at: Date
    }

    /// How long "Saved" stays.
    static let saveNoticeSeconds: Double = 1.6

    private init() { reload() }

    /// Registers the imported fonts and then every own theme, so a theme that names an imported font finds it. Call
    /// at launch before the stored theme is applied.
    nonisolated static func registerAll() {
        UserFontStore.registerAll()
        rebaseAdjusted()
        UserThemeFiles.registerAll()
    }

    /// Lays the wearer's changes onto today's version of each bundled theme they changed, so an app update reaches it.
    /// Writes only a file that comes out different.
    nonisolated private static func rebaseAdjusted() {
        for (data, theme) in UserThemeFiles.loadAll() {
            guard let shipped = ThemeStore.shipped(theme.id), let url = UserThemeFiles.fileURL(id: theme.id),
                  let now = ThemeAdjustment.rebased(file: data, onto: fileData(encodedObject(shipped)),
                                                    knownFontFamilies: knownFontFamilies),
                  now != data, UserThemeFiles.decode(now) != nil else { continue }
            try? now.write(to: url, options: .atomic)
        }
    }

    /// Reads the folder again.
    func reload() {
        let all = UserThemeFiles.loadAll().map { UserTheme(theme: $0.theme, data: $0.data) }
        adjusted = Dictionary(all.filter { ThemeStore.isBundled($0.id) }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        themes = all.filter { !ThemeStore.isBundled($0.id) }
            .sorted { ($0.theme.name.localizedLowercase, $0.id) < ($1.theme.name.localizedLowercase, $1.id) }
    }

    func isOwn(_ id: String) -> Bool { themes.contains { $0.id == id } }

    // MARK: Selection

    /// The chosen theme's id as stored.
    var selectedId: String {
        UserDefaults.standard.string(forKey: NoopVisualStyle.ForgeColorProfile.storageKey) ?? ThemeCatalog.fallbackId
    }

    /// Chooses a theme as the colour profile tiles do: the stored id, the day sky it brings, the store and the widgets.
    /// An id no theme is known by (a deleted theme) is never chosen.
    /// `adoptsRings` puts the ring setting back to "from the theme" where the theme brings its own. `isSaved`: it comes from
    /// the editor, which changes no sky. Then the wearer's own switch stands, unless the theme before had another sky.
    func select(_ id: String, adoptsRings: Bool = true, isSaved: Bool = false) {
        guard ThemeStore.theme(id: id) != nil else { return }
        let defaults = UserDefaults.standard
        let daySky = ThemeStore.resolve(id).daySky
        let keepsSky = isSaved && ThemeStore.resolve(selectedId).daySky == daySky
        defaults.set(id, forKey: NoopVisualStyle.ForgeColorProfile.storageKey)
        if !keepsSky { defaults.set(daySky, forKey: SceneBackgroundPrefs.enabledKey) }
        ThemeStore.select(id)
        if adoptsRings { ScoreRingStyle.adopt(from: ThemeStore.resolve(id), defaults: defaults) }
        ForgeDesignPrefs.mirrorToAppGroup()
    }

    // MARK: Files

    /// A theme as a theme file's object: an own theme as its file holds it (with any part this app does not know), a
    /// bundled one written out in full, as the wearer changed it.
    func fileObject(for theme: Theme) -> [String: Any] {
        if let own = themes.first(where: { $0.id == theme.id }),
           let object = (try? JSONSerialization.jsonObject(with: own.data)) as? [String: Any] {
            return object
        }
        if let file = adjusted[theme.id].flatMap({ ThemeAdjustment.plain($0.data) }),
           let object = (try? JSONSerialization.jsonObject(with: file)) as? [String: Any] {
            return object
        }
        return Self.encodedObject(theme)
    }

    /// The bytes a theme is exported as: the checked file in its canonical form, with the parts of an own theme this
    /// app does not know kept. Throws when the theme does not pass the check, so nothing broken is written out.
    func exportData(for theme: Theme) throws -> Data {
        var object = fileObject(for: theme)
        if adjusted[theme.id] != nil { object["name"] = String(ForgeDesignPrefs.themeName(theme).prefix(40)) }
        let source = themes.first(where: { $0.id == theme.id })?.data ?? Self.fileData(object)
        let validation = ThemeDocument.validate(source, knownFontFamilies: Self.knownFontFamilies, reservedIds: [])
        guard let canonical = validation.json else { throw ThemeExportError() }
        return ThemeDocument.carryingUnknownKeys(from: source, into: canonical) ?? canonical
    }

    /// A theme written out as a theme file: every key the model holds, the schema and picker order, the keys a file
    /// must write even when empty (`null`), and one hex for a colour that is the same in both appearances.
    nonisolated static func encodedObject(_ theme: Theme) -> [String: Any] {
        guard let data = try? JSONEncoder().encode(theme),
              var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
        object["schema"] = 1
        object["order"] = (ThemeCatalog.all.firstIndex { $0.id == theme.id }).map { $0 + 1 } ?? 100
        func requireNull(_ group: String, _ key: String) {
            guard var inner = object[group] as? [String: Any], inner[key] == nil else { return }
            inner[key] = NSNull()
            object[group] = inner
        }
        requireNull("colors", "accent")
        requireNull("colors", "onAccent")
        requireNull("card", "glass")
        requireNull("ring", "trackOpacity")
        return ThemeFile.foldColours(object) as? [String: Any] ?? object
    }

    /// A theme file's bytes, readable and in a stable key order.
    nonisolated static func fileData(_ object: [String: Any]) -> Data {
        let folded = ThemeFile.foldColours(object)
        return (try? JSONSerialization.data(withJSONObject: folded,
                                            options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])) ?? Data()
    }

    /// Every id a new theme may not take: the bundled ones and the own ones, but `id` itself.
    func takenIds(except id: String? = nil) -> Set<String> {
        Set(ThemeCatalog.all.map(\.id)).union(themes.map(\.id)).subtracting(id.map { [$0] } ?? [])
    }

    /// A fresh id for a theme called `name`.
    func newId(for name: String) -> String {
        ThemeDocument.newID(from: name, taken: takenIds())
    }

    /// The font families a theme may name on this phone: the system faces, the bundled and the imported ones.
    nonisolated static var knownFontFamilies: Set<String> {
        Set([ThemeFonts.systemFamily, ThemeFonts.systemRoundedFamily, ThemeFonts.systemSerifFamily])
            .union(ThemeFonts.catalog.map(\.family))
            .union(UserFontStore.families)
    }

    /// Runs the theme check over a theme file's object meant to be stored under its own id (the editor, a rename).
    /// The parts this app does not know are kept without a warning: they came from the wearer's own file.
    func check(_ object: [String: Any]) -> ThemeCheck {
        let data = Self.fileData(object)
        guard data.count <= ThemeDocument.maxBytes else {
            return .failed(String(localized: "This file is too large to be a theme."))
        }
        let id = object["id"] as? String
        let validation = ThemeDocument.validate(data, knownFontFamilies: Self.knownFontFamilies,
                                                reservedIds: takenIds(except: id))
        return Self.outcome(of: validation, source: data, quietUnknownKeys: true)
    }

    /// Checks a file picked for import, on its raw bytes first (the bounded parser of `ThemeDocument`; nothing else
    /// reads them before). It keeps its own id when that is free, else it gets a fresh one, so an import never replaces
    /// a theme already here.
    func checkImport(_ data: Data) -> ThemeCheck {
        guard data.count <= ThemeDocument.maxBytes else {
            return .failed(String(localized: "This file is too large to be a theme."))
        }
        let known = Self.knownFontFamilies, taken = takenIds()
        var source = data
        var validation = ThemeDocument.validate(source, knownFontFamilies: known, reservedIds: taken)
        let errors = validation.issues.filter { $0.severity == .error }
        let onlyTheId = !errors.isEmpty && errors.allSatisfy { $0.path == "id" }
        if validation.json == nil, onlyTheId {
            let name = validation.name.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "My theme")
            guard let renamed = ThemeDocument.settingID(newId(for: name), in: source) else {
                return Self.outcome(of: validation, source: source, quietUnknownKeys: false)
            }
            source = renamed
            validation = ThemeDocument.validate(source, knownFontFamilies: known, reservedIds: taken)
        }
        // A name already in the list takes the next free number, so the two themes can be told apart.
        if validation.json != nil, let name = validation.name {
            let unique = ThemeDocument.uniqueName(name, taken: takenNames)
            if unique != name, let renamed = ThemeDocument.settingName(unique, in: source) {
                let second = ThemeDocument.validate(renamed, knownFontFamilies: known, reservedIds: taken)
                if second.json != nil {
                    source = renamed
                    validation = second
                }
            }
        }
        return Self.outcome(of: validation, source: source, quietUnknownKeys: false)
    }

    /// The names the theme list shows: every bundled theme's, in the app's language and as its file spells it, and
    /// every own theme's.
    private var takenNames: [String] {
        ThemeCatalog.all.flatMap { [$0.name, ForgeDesignPrefs.themeName($0)] } + themes.map(\.theme.name)
    }

    /// A check's issues in words and, when it passed, the checked file with the parts of `source` this app does not
    /// know carried into it (`ThemeDocument.carryingUnknownKeys`) and the theme it draws.
    private static func outcome(of validation: ThemeValidation, source: Data, quietUnknownKeys: Bool) -> ThemeCheck {
        let object = validation.json.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        let shown = validation.issues.filter { !(quietUnknownKeys && $0.code == "unknownKey") }
        // The light and dark variant of one colour can raise the same issue in the same words: each line once, in
        // the order the check found them.
        func lines(_ severity: ThemeIssue.Severity) -> [String] {
            var seen = Set<String>()
            return shown.filter { $0.severity == severity }.map { ThemeIssueWords.text(for: $0, in: object) }
                .filter { seen.insert($0).inserted }
        }
        var errors = lines(.error)
        // JSON without the theme's colours and fonts is some other file, not a theme with parts missing.
        let missingTop = Set(validation.issues.filter { $0.code == "missingKey" }.map(\.path))
        var warnings = lines(.warning)
        if validation.json == nil, missingTop.isSuperset(of: ["colors", "fonts"]) {
            errors = [ThemeIssueWords.notATheme]
            warnings = []
        }
        guard let checked = validation.json else {
            return ThemeCheck(data: nil, theme: nil,
                              errors: errors.isEmpty ? [ThemeIssueWords.notATheme] : errors,
                              warnings: warnings)
        }
        let kept = ThemeDocument.carryingUnknownKeys(from: source, into: checked) ?? checked
        guard let theme = UserThemeFiles.decode(kept) else {
            return ThemeCheck(data: nil, theme: nil, errors: errors + [ThemeIssueWords.notATheme],
                              warnings: warnings)
        }
        return ThemeCheck(data: kept, theme: theme, errors: errors, warnings: warnings)
    }

    /// Stores a checked theme, registers it and redraws the widgets when it is the chosen one. Nil when it was
    /// stored, else what went wrong in words, for the sheet or the editor the wearer is in.
    func store(_ checked: ThemeCheck) -> String? {
        guard checked.canStore, let data = checked.data, let theme = checked.theme else {
            return String(localized: "The theme could not be saved.")
        }
        if ThemeStore.isBundled(theme.id) { return adjust(theme.id, to: data) }
        guard let url = UserThemeFiles.fileURL(id: theme.id) else {
            return String(localized: "The theme could not be saved because the app has no folder for themes on this phone.")
        }
        let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let bytes = object.map(Self.fileData).flatMap { $0.isEmpty ? nil : $0 } ?? data
        do {
            try bytes.write(to: url, options: .atomic)
        } catch {
            return String(localized: "The theme could not be saved.")
        }
        ThemeStore.register(theme)
        UserThemeFiles.invalidate()
        reload()
        if selectedId == theme.id { reloadWidgets() }
        return nil
    }

    /// Keeps `edited`, a checked file, as the wearer's version of the bundled theme `id`; one that no longer differs
    /// from the theme that ships is that theme again.
    private func adjust(_ id: String, to edited: Data) -> String? {
        guard let shipped = ThemeStore.shipped(id), let url = UserThemeFiles.fileURL(id: id) else {
            return String(localized: "The theme could not be saved because the app has no folder for themes on this phone.")
        }
        guard let file = ThemeAdjustment.file(base: Self.fileData(Self.encodedObject(shipped)), edited: edited,
                                              knownFontFamilies: Self.knownFontFamilies) else {
            resetAdjustment(id, isSaved: true)
            return nil
        }
        guard let theme = UserThemeFiles.decode(file), (try? file.write(to: url, options: .atomic)) != nil else {
            return String(localized: "The theme could not be saved.")
        }
        ThemeStore.adjust(theme)
        UserThemeFiles.invalidate()
        reload()
        if selectedId == id { reloadWidgets() }
        return nil
    }

    /// Puts the bundled theme `id` back to the one that ships. It stays chosen, with the day sky it brings.
    func resetAdjustment(_ id: String, isSaved: Bool = false) {
        guard ThemeStore.isBundled(id), let url = UserThemeFiles.fileURL(id: id) else { return }
        try? FileManager.default.removeItem(at: url)
        ThemeStore.reset(id)
        UserThemeFiles.invalidate()
        reload()
        if selectedId == id {
            select(id, adoptsRings: !isSaved, isSaved: isSaved)
            reloadWidgets()
        }
    }

    /// Tells the wearer a theme was saved: one haptic and one announcement now, and "Saved" on the page for
    /// `saveNoticeSeconds` (`SettingsThemeLibrary`).
    func noteSaved() {
        saveNotice = SaveNotice(count: (saveNotice?.count ?? 0) + 1, at: Date())
        StrandHaptic.success.play()
        UIAccessibility.post(notification: .announcement, argument: String(localized: "Saved"))
    }

    /// Renames an own theme; its id stays. Nil when it was renamed (or the name was empty), else what went wrong.
    func rename(_ id: String, to name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let own = themes.first(where: { $0.id == id }),
              var object = (try? JSONSerialization.jsonObject(with: own.data)) as? [String: Any] else { return nil }
        object["name"] = trimmed
        let checked = check(object)
        guard checked.canStore else { return checked.errors.first ?? String(localized: "The theme could not be saved.") }
        return store(checked)
    }

    /// The file object of a copy of `theme` under a fresh id and name, not yet stored (the editor stores it on save).
    func duplicate(_ theme: Theme) -> [String: Any] {
        var object = fileObject(for: theme)
        // A second copy of the same theme takes the next free number, as an import does, so no two rows read alike.
        let label = String(localized: "\(ForgeDesignPrefs.themeName(theme)) copy")
        let name = ThemeDocument.uniqueName(String(label.prefix(40)), taken: takenNames)
        object["name"] = name
        object["id"] = newId(for: name)
        object["order"] = 100 + themes.count
        return object
    }

    /// Deletes an own theme's file. The chosen theme gives way to Colorful first, so the app never draws a theme
    /// that is gone.
    func delete(_ id: String) {
        guard isOwn(id), let url = UserThemeFiles.fileURL(id: id) else { return }
        if selectedId == id { select(ThemeCatalog.fallbackId) }
        try? FileManager.default.removeItem(at: url)
        ThemeStore.unregister(id: id)
        UserThemeFiles.invalidate()
        reload()
        reloadWidgets()
    }

    private func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
#endif
