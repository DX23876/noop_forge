import Foundation
import StrandCore
import StrandDesign
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A font file read and checked but not kept yet: the import dialog shows what it found, then keeps or discards it.
struct PendingUserFont: Identifiable, Sendable {
    let id: String
    let info: FontFileInfo
    /// The name CoreText will draw the family under.
    let family: String
    /// The copy in the store's folder, under a name the app chose.
    let stagedURL: URL
    let fileExtension: String

    /// The sample characters `language` needs that the font lacks, per script it does not cover.
    func missingCharacters(forLanguage language: String) -> [FontFileInfo.MissingCharacters] {
        let required = ThemeFontScript.required(forLanguage: language)
        return info.missing.filter { required.contains(ThemeFontScript(rawValue: $0.script.rawValue) ?? .latin) }
    }
}

/// Why an import was refused, in words for the wearer.
enum UserFontImportError: LocalizedError, Equatable, Sendable {
    case file(FontFileError)
    case alreadyImported(String)
    case bundled(String)
    case onDevice(String)
    case tooMany(Int)
    case notSaved
    case notLoaded

    var errorDescription: String? {
        switch self {
        case .file(.tooLarge(_, let limit)):
            let megabytes = limit / (1024 * 1024)
            return String(localized: "This file is too large. Fonts up to \(megabytes) MB can be imported.")
        case .file(.collection):
            return String(localized: "This file holds several fonts in one. Import a single .ttf or .otf file.")
        case .file(.woff), .file(.woff2):
            return String(localized: "This is a web font. Import the .ttf or .otf file of the font instead.")
        case .file(.notAFont):
            return String(localized: "This file is not a font. Import a .ttf or .otf file.")
        case .file(.truncated), .file(.malformed), .file(.missingTable):
            return String(localized: "This font file is damaged and cannot be used.")
        case .file(.noFamilyName):
            return String(localized: "This font has no name, so it cannot be used.")
        case .file(.unreadable):
            return String(localized: "This file could not be read.")
        case .alreadyImported(let family):
            return String(localized: "\(family) is already imported.")
        case .bundled(let family):
            return String(localized: "\(family) already comes with the app.")
        case .onDevice(let family):
            return String(localized: "\(family) is already on this device.")
        case .tooMany(let limit):
            return String(localized: "You can keep up to \(limit) imported fonts. Remove one to import another.")
        case .notSaved:
            return String(localized: "The font could not be saved on this device.")
        case .notLoaded:
            return String(localized: "The font could not be loaded on this device.")
        }
    }
}

extension UserFontStore {
    /// Copies the picked file into the store's folder under a new name, reads it and checks its family name. The
    /// picked URL may be security scoped (Files); access to it ends before this returns. Throws a
    /// `UserFontImportError` and leaves nothing behind when the file is refused.
    static func prepare(from picked: URL) throws -> PendingUserFont {
        guard let directory else { throw UserFontImportError.notSaved }
        let scoped = picked.startAccessingSecurityScopedResource()
        defer { if scoped { picked.stopAccessingSecurityScopedResource() } }

        guard index.count < maxFonts else { throw UserFontImportError.tooMany(maxFonts) }
        let fm = FileManager.default
        // A copy left by an import that never finished (the app quit while the review was open).
        for leftover in (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        where leftover.pathExtension == "staged" {
            try? fm.removeItem(at: leftover)
        }
        // Refuse a file too large before copying it.
        if let size = (try? fm.attributesOfItem(atPath: picked.path)[.size] as? NSNumber)?.intValue,
           size > FontFileInfo.maxFileBytes {
            throw UserFontImportError.file(.tooLarge(bytes: size, limit: FontFileInfo.maxFileBytes))
        }
        let id = UUID().uuidString
        let staging = directory.appendingPathComponent("\(id).staged", isDirectory: false)
        do {
            try fm.copyItem(at: picked, to: staging)
        } catch {
            throw UserFontImportError.file(.unreadable)
        }
        do {
            // The copy is read, not the picked file, so what is checked is what is kept.
            let info: FontFileInfo
            do { info = try FontFileInfo.read(contentsOf: staging) } catch let error as FontFileError {
                throw UserFontImportError.file(error)
            } catch {
                throw UserFontImportError.file(.unreadable)
            }
            let ext = info.outlines == .cff ? "otf" : "ttf"
            let family = coreTextFamily(of: staging) ?? info.familyName
            try checkName(family, info: info)
            if info.familyName != family { try checkName(info.familyName, info: info) }
            return PendingUserFont(id: id, info: info, family: family, stagedURL: staging, fileExtension: ext)
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }

    /// Keeps a prepared file: moved to its final name, registered and added to the index, and the widgets redrawn.
    /// Registering reads the file, so call it off the main thread.
    @discardableResult
    static func keep(_ pending: PendingUserFont) throws -> UserFont {
        let font = UserFont(
            id: pending.id, fileExtension: pending.fileExtension, family: pending.family,
            style: pending.info.styleName, postScriptName: pending.info.postScriptName,
            weightMin: pending.info.weightMin, weightMax: pending.info.weightMax, variable: pending.info.variable,
            tabularFigures: pending.info.tabularFigures, scripts: pending.info.scripts.map(\.rawValue))
        guard let target = fileURL(for: font) else { throw UserFontImportError.notSaved }
        let fm = FileManager.default
        do {
            try fm.moveItem(at: pending.stagedURL, to: target)
        } catch {
            try? fm.removeItem(at: pending.stagedURL)
            throw UserFontImportError.notSaved
        }
        guard register(font) else {
            try? fm.removeItem(at: target)
            throw UserFontImportError.notLoaded
        }
        state.withLockUnchecked { _ = $0.registered.insert(font.id) }
        writeIndex(index + [font])
        reloadWidgets()
        return font
    }

    /// Drops a prepared file the wearer did not keep.
    static func discard(_ pending: PendingUserFont) {
        try? FileManager.default.removeItem(at: pending.stagedURL)
    }

    /// Refuses a system face's name, a bundled family, a family on the device, and a face already imported. A further
    /// style of an imported family (its bold file beside the regular one) is welcome.
    private static func checkName(_ family: String, info: FontFileInfo) throws {
        let key = familyKey(family)
        let systemKeys = [ThemeFonts.systemFamily, ThemeFonts.systemRoundedFamily, ThemeFonts.systemSerifFamily]
            .map(familyKey)
        if systemKeys.contains(key) { throw UserFontImportError.onDevice(family) }
        if ThemeFonts.bundledFamily(family) != nil { throw UserFontImportError.bundled(family) }
        let sameFamily = fonts(ofFamily: family)
        if sameFamily.isEmpty {
            if deviceFamilyKeys.contains(key) { throw UserFontImportError.onDevice(family) }
            return
        }
        let duplicate = sameFamily.contains { font in
            if let ps = info.postScriptName, let other = font.postScriptName { return ps == other }
            return (font.style ?? "") == (info.styleName ?? "")
        }
        if duplicate { throw UserFontImportError.alreadyImported(family) }
    }

    /// The families the system or the device already has, by key, without the ones imported here.
    private static var deviceFamilyKeys: Set<String> {
        #if canImport(UIKit)
        let names = UIFont.familyNames
        #elseif canImport(AppKit)
        let names = NSFontManager.shared.availableFontFamilies
        #else
        let names: [String] = []
        #endif
        let imported = Set(index.map { familyKey($0.family) })
        return Set(names.map(familyKey)).subtracting(imported)
    }
}
