import Foundation
import os
import StrandDesign

/// The wearer's own themes as files: one theme file per theme (`Packages/StrandDesign/Themes/SCHEMA.md`) in the App
/// Group's `Themes` folder, so the app and the widget extension read the same set. This part only reads, decodes and
/// registers (`ThemeStore.register`); saving, importing and the editor live in the app (`UserThemeStore`).
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
enum UserThemeFiles {
    /// The folder the theme files live in, created on first use; nil without the App Group.
    static var folder: URL? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: WatchScoreSnapshot.appGroupId) else { return nil }
        let url = container.appendingPathComponent("Themes", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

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

    /// Registers every theme on disk with the store and removes the registered themes whose file is gone. Reads the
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
            ThemeStore.register(theme)
        }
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
