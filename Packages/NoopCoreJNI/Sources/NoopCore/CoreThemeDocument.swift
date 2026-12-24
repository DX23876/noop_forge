import Foundation
import StrandCore

/// The theme import check for Android: the core's `ThemeDocument.validate` over a file the app copied into its own
/// folder (`path`) or a theme's text (`json`), so both platforms refuse, clamp and warn by the same rules.
enum CoreThemeDocument {
    /// The answer: `json` is the canonical theme file as text (absent when an issue is an error), with the id and name
    /// the file gives and every issue (`ThemeIssue`, codes in `Packages/StrandDesign/Themes/SCHEMA.md`).
    struct Answer: Encodable, Equatable {
        let json: String?
        let id: String?
        let name: String?
        let issues: [ThemeIssue]
    }

    /// A call that could not be checked: `badArgs` (neither `path` nor `json`), `unreadable` (the file cannot be read).
    struct Failure: Encodable, Equatable { let error: String }

    static func validate(_ data: Data, knownFonts: Set<String>, reservedIds: Set<String>) -> String {
        let v = ThemeDocument.validate(data, knownFontFamilies: knownFonts, reservedIds: reservedIds)
        return CoreRead.json(Answer(json: v.json.map { String(decoding: $0, as: UTF8.self) }, id: v.id, name: v.name,
                                    issues: v.issues))
    }

    /// At most one byte past the limit, so a huge file is refused as too large without being read whole.
    static func read(path: String) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: ThemeDocument.maxBytes + 1) ?? Data()
    }

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        guard op == "theme.validate" else { return nil }
        let knownFonts = Set((args["knownFonts"] as? [Any] ?? []).compactMap { $0 as? String })
        let reservedIds = Set((args["reservedIds"] as? [Any] ?? []).compactMap { $0 as? String })
        if let text = args["json"] as? String {
            return validate(Data(text.utf8), knownFonts: knownFonts, reservedIds: reservedIds)
        }
        guard let path = args["path"] as? String, !path.isEmpty else { return CoreRead.json(Failure(error: "badArgs")) }
        guard let data = read(path: path) else { return CoreRead.json(Failure(error: "unreadable")) }
        return validate(data, knownFonts: knownFonts, reservedIds: reservedIds)
    }
}
