import Foundation
import os
import StrandDesign
#if canImport(CoreText)
import CoreText
#endif
#if canImport(WidgetKit)
import WidgetKit
#endif

/// One font file the wearer imported, as `UserFontStore` keeps it (theme engine plan, decision 9).
struct UserFont: Codable, Hashable, Identifiable, Sendable {
    /// A UUID chosen on import; the stored file is named after it, never after the wearer's file.
    let id: String
    /// `.ttf` or `.otf`, from the file's outlines (not from its name).
    let fileExtension: String
    /// The name CoreText draws the family under, which a theme writes.
    let family: String
    let style: String?
    let postScriptName: String?
    let weightMin: Int
    let weightMax: Int
    let variable: Bool
    let tabularFigures: Bool
    /// The scripts the file covers, as `ThemeFontScript` raw values.
    let scripts: [String]

    /// The stored file's name inside the store's folder, or nil when the index holds anything but a UUID and one of
    /// the two extensions (an index is never trusted as a path).
    var fileName: String? {
        guard UUID(uuidString: id) != nil, fileExtension == "ttf" || fileExtension == "otf" else { return nil }
        return "\(id).\(fileExtension)"
    }

    var scriptSet: Set<ThemeFontScript> { Set(scripts.compactMap(ThemeFontScript.init(rawValue:))) }
}

/// The fonts the wearer imported: files in the App Group, so the widgets draw them too, listed in an index beside
/// them and registered with CoreText for this process. Importing (`UserFontStore+Import.swift`) reads each file with
/// `FontFileInfo` first; this half needs StrandDesign only, so the widget extension can compile it and call
/// `registerAll()` at launch.
enum UserFontStore {
    /// The most files the store keeps (`prepare` refuses one more), so registering every one at launch stays cheap.
    static let maxFonts = 100

    /// Registers every imported file with CoreText and makes its family drawable by name (`ThemeFonts`). Each file
    /// once per process, registered outside the store's lock; safe from any thread and any number of times. Call it at
    /// launch in the app and in each extension that draws themed text; the widget extension calls it for every entry,
    /// so a file imported after its process started is registered there too (`index` follows the index file).
    static func registerAll() {
        let fonts = index
        let pending = state.withLockUnchecked { s in fonts.filter { !s.registered.contains($0.id) } }
        for font in pending where register(font) {
            state.withLockUnchecked { _ = $0.registered.insert(font.id) }
        }
    }

    /// The imported families' names, sorted, each once (a family may come in several files).
    static var families: [String] {
        Array(Set(index.map(\.family))).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Every imported file, in import order.
    static var fonts: [UserFont] { index }

    /// The files of one family (case and spaces ignored).
    static func fonts(ofFamily family: String) -> [UserFont] {
        let key = familyKey(family)
        return index.filter { familyKey($0.family) == key }
    }

    /// Removes every file of a family: unregistered, deleted and taken out of the index. A theme naming it falls
    /// back to a bundled face.
    static func delete(family: String) {
        let key = familyKey(family)
        let doomed = index.filter { familyKey($0.family) == key }
        guard !doomed.isEmpty else { return }
        writeIndex(index.filter { familyKey($0.family) != key })
        for font in doomed {
            if let url = fileURL(for: font) {
                #if canImport(CoreText)
                var error: Unmanaged<CFError>?
                _ = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, &error)
                error?.release()
                #endif
                try? FileManager.default.removeItem(at: url)
            }
            state.withLockUnchecked { _ = $0.registered.remove(font.id) }
        }
        doomed.first.map { ThemeFonts.forgetImportedFamily($0.family) }
        reloadWidgets()
    }

    /// The widgets draw their next entries with the store as it is now.
    static func reloadWidgets() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    // MARK: - Storage

    /// `Fonts/Imported` in the App Group container, else in Application Support (an install without the group).
    static var directory: URL? {
        let fm = FileManager.default
        let root = fm.containerURL(forSecurityApplicationGroupIdentifier: AppGroupResolver.current)
            ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        guard let root else { return nil }
        let folder = root.appendingPathComponent("Fonts", isDirectory: true)
            .appendingPathComponent("Imported", isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    /// The stored file of `font`, inside `directory` only.
    static func fileURL(for font: UserFont) -> URL? {
        guard let name = font.fileName, let directory else { return nil }
        let url = directory.appendingPathComponent(name, isDirectory: false)
        guard url.standardizedFileURL.deletingLastPathComponent().path == directory.standardizedFileURL.path else {
            return nil
        }
        return url
    }

    private static var indexURL: URL? { directory?.appendingPathComponent("index.json", isDirectory: false) }

    /// The index on disk, kept in memory and read again when the index file's change date moved (the app imported or
    /// removed a font since this process read it); entries whose file is missing are left out.
    static var index: [UserFont] {
        let url = indexURL
        let stamp = url.flatMap(indexStamp)
        if let cached = state.withLockUnchecked({ s in s.indexStamp == stamp ? s.index : nil }) { return cached }
        var read: [UserFont] = []
        if let url, let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([UserFont].self, from: data) {
            read = decoded.filter { font in
                fileURL(for: font).map { FileManager.default.fileExists(atPath: $0.path) } ?? false
            }
        }
        state.withLockUnchecked { s in
            s.index = read
            s.indexStamp = stamp
        }
        return read
    }

    static func writeIndex(_ fonts: [UserFont]) {
        guard let url = indexURL, let data = try? JSONEncoder().encode(fonts) else {
            state.withLockUnchecked { $0.index = fonts }
            return
        }
        try? data.write(to: url, options: .atomic)
        let stamp = indexStamp(url)
        state.withLockUnchecked { s in
            s.index = fonts
            s.indexStamp = stamp
        }
    }

    /// The index file's change date and size; nil while there is no index file.
    private static func indexStamp(_ url: URL) -> IndexStamp? {
        guard let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
              let date = values.contentModificationDate else { return nil }
        return IndexStamp(modified: date, size: values.fileSize ?? 0)
    }

    static func familyKey(_ family: String) -> String { family.filter { !$0.isWhitespace }.lowercased() }

    struct IndexStamp: Equatable {
        let modified: Date
        let size: Int
    }

    struct State {
        var index: [UserFont]?
        /// The index file as `index` was read from it; nil with no file.
        var indexStamp: IndexStamp?
        var registered: Set<String> = []
    }

    static let state = OSAllocatedUnfairLock<State>(initialState: State())

    // MARK: - CoreText

    /// Registers one stored file; true when CoreText draws it (registered now or earlier in this process).
    @discardableResult
    static func register(_ font: UserFont) -> Bool {
        guard let url = fileURL(for: font) else { return false }
        guard registerFile(at: url) else { return false }
        ThemeFonts.noteImportedFamily(font.family)
        return true
    }

    static func registerFile(at url: URL) -> Bool {
        #if canImport(CoreText)
        var error: Unmanaged<CFError>?
        let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error)
        let already = error.map { CFErrorGetCode($0.takeRetainedValue()) == CTFontManagerError.alreadyRegistered.rawValue } ?? false
        return registered || already
        #else
        return false
        #endif
    }

    /// The family name CoreText reads from a file, without registering it.
    static func coreTextFamily(of url: URL) -> String? {
        #if canImport(CoreText)
        let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor] ?? []
        return descriptors.lazy.compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }.first
        #else
        return nil
        #endif
    }
}
