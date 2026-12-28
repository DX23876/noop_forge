import Foundation
import os
import StrandDesign

/// The wearer's own themes as files: one theme file per theme (`Packages/StrandDesign/Themes/SCHEMA.md`) in the App
/// Group's `Themes` folder, so the app and the widget extension read the same set. This part only reads, decodes and
/// registers (`ThemeStore.register`); saving, importing and the editor live in the app (`UserThemeStore`).
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
enum UserThemeFiles {
    /// The folder the theme files live in, created on first use: in the App Group, else (an install re-signed
    /// without the group) in the app's own Application Support, as the imported fonts do (`UserFontStore.directory`).
    /// The widget extension has no fallback: without the group it cannot see the app's files and keeps the bundled
    /// themes, with no error.
    static var folder: URL? {
        let fm = FileManager.default
        let root = fm.containerURL(forSecurityApplicationGroupIdentifier: WatchScoreSnapshot.appGroupId)
            ?? (isExtension ? nil : fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
        guard let root else { return nil }
        let url = root.appendingPathComponent("Themes", isDirectory: true)
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Whether this code runs in an app extension (the widgets), whose own folders the app never writes to.
    private static var isExtension: Bool { Bundle.main.bundleURL.pathExtension == "appex" }

    /// The file of the theme `id`.
    static func fileURL(id: String) -> URL? {
        folder?.appendingPathComponent(id).appendingPathExtension("json")
    }

    /// Every theme file on disk, as its bytes and the theme decoded from them. A file that does not decode is left out
    /// (it stays on disk, untouched).
    static func loadAll() -> [(data: Data, theme: Theme)] {
        guard let folder,
              let names = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return [] }
        return names.filter { $0.hasSuffix(".json") }.sorted().compactMap { name in
            guard let data = try? Data(contentsOf: folder.appendingPathComponent(name)),
                  let theme = decode(data) else { return nil }
            return (data, theme)
        }
    }

    /// A theme from a theme file's JSON object (`ThemeFile`).
    static func decode(_ object: [String: Any]) -> Theme? { ThemeFile.decode(object) }

    /// A theme from theme file bytes.
    static func decode(_ data: Data) -> Theme? { ThemeFile.decode(data) }

    /// Registers every theme on disk with the store and removes the registered themes whose file is gone. A file under a
    /// bundled theme's id is that theme as the wearer changed it (`ThemeAdjustment` in StrandCore). Reads the
    /// folder again only when a file in it changed, so the widget extension can call it for every entry it draws.
    static func registerAll() {
        let signature = folderSignature()
        guard lastSignature.withLock({ last in
            guard last != signature else { return false }
            last = signature
            return true
        }) else { return }
        let loaded = loadAll().map(\.theme)
        let onDisk = Set(loaded.map(\.id))
        for theme in loaded where ThemeStore.theme(id: theme.id) != theme.clamped() {
            if ThemeStore.isBundled(theme.id) { ThemeStore.adjust(theme) } else { ThemeStore.register(theme) }
        }
        for theme in ThemeCatalog.all where !onDisk.contains(theme.id) { ThemeStore.reset(theme.id) }
        for theme in ThemeStore.all where !ThemeStore.isBundled(theme.id) && !onDisk.contains(theme.id) {
            ThemeStore.unregister(id: theme.id)
        }
    }

    /// Forgets the folder's last state, so the next `registerAll()` reads every file again.
    static func invalidate() {
        lastSignature.withLock { $0 = nil }
    }

    private static let lastSignature = OSAllocatedUnfairLock<String?>(initialState: nil)

    /// The names, sizes and change dates of the files in the folder, as one string.
    private static func folderSignature() -> String {
        guard let folder,
              let urls = try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey]) else { return "" }
        return urls.filter { $0.pathExtension == "json" }
            .map { url -> String in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let date = values?.contentModificationDate?.timeIntervalSince1970 ?? 0
                return "\(url.lastPathComponent):\(values?.fileSize ?? 0):\(date)"
            }
            .sorted()
            .joined(separator: "|")
    }
}
