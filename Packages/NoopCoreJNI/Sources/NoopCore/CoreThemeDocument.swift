import Foundation
import StrandCore

/// The theme file ops for Android, so both platforms refuse, clamp, warn and edit by the same rules:
/// - `theme.validate`: the core's `ThemeDocument.validate` over a file the app copied into its own folder (`path`) or a
///   theme's text (`json`). With `carryUnknownKeys: true` the answer's `kept` is the checked file with the parts of
///   the input this app does not know put back (`ThemeDocument.carryingUnknownKeys`), the file to store or export.
/// - `theme.draft.apply`: the editor's draft (`draft`, `original`, both `ThemeDraftValues`) written into a theme file's
///   text (`json`) by `ThemeDraftRules.apply`; answers `{json}`, or `{error: "badArgs"}`.
/// - `theme.card.preset`: which of the editor's card presets a card is (`borderWidth`, `borderOpacity`, `shadow`,
///   `topHighlight`, `glass` null or `{top, bottom}`), by `ThemeCardPreset.matching`; answers `{preset}`, null for none.
enum CoreThemeDocument {
    /// The answer: `json` is the canonical theme file as text (absent when an issue is an error), with the id and name
    /// the file gives and every issue (`ThemeIssue`, codes in `Packages/StrandDesign/Themes/SCHEMA.md`).
    struct Answer: Encodable, Equatable {
        let json: String?
        /// The canonical file with the input's unknown parts carried into it; only when asked for and `json` is there.
        var kept: String? = nil
        let id: String?
        let name: String?
        let issues: [ThemeIssue]
    }

    /// The draft written into the file, as canonical text.
    struct Draft: Encodable, Equatable { let json: String }

    /// The card preset a card is, nil for none.
    struct Preset: Encodable, Equatable {
        let preset: String?
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(preset, forKey: .preset)
        }
        enum CodingKeys: String, CodingKey { case preset }
    }

    /// A call that could not be checked: `badArgs` (neither `path` nor `json`), `unreadable` (the file cannot be read).
    struct Failure: Encodable, Equatable { let error: String }

    static func validate(_ data: Data, knownFonts: Set<String>, reservedIds: Set<String>, carry: Bool = false) -> String {
        let v = ThemeDocument.validate(data, knownFontFamilies: knownFonts, reservedIds: reservedIds)
        let kept = carry ? v.json.map { ThemeDocument.carryingUnknownKeys(from: data, into: $0) ?? $0 } : nil
        return CoreRead.json(Answer(json: v.json.map { String(decoding: $0, as: UTF8.self) },
                                    kept: kept.map { String(decoding: $0, as: UTF8.self) }, id: v.id, name: v.name,
                                    issues: v.issues))
    }

    static func applyDraft(_ args: [String: Any]) -> String {
        func values(_ key: String) -> ThemeDraftValues? {
            guard let object = args[key] as? [String: Any],
                  let data = try? JSONSerialization.data(withJSONObject: object) else { return nil }
            return try? JSONDecoder().decode(ThemeDraftValues.self, from: data)
        }
        guard let text = args["json"] as? String, let draft = values("draft"), let original = values("original"),
              let out = ThemeDraftRules.apply(draft, from: original, to: Data(text.utf8)) else {
            return CoreRead.json(Failure(error: "badArgs"))
        }
        return CoreRead.json(Draft(json: String(decoding: out, as: UTF8.self)))
    }

    static func cardPreset(_ args: [String: Any]) -> String {
        func number(_ key: String) -> Double? { (args[key] as? NSNumber)?.doubleValue }
        guard let width = number("borderWidth"), let opacity = number("borderOpacity"),
              let shadow = args["shadow"] as? Bool, let highlight = args["topHighlight"] as? Bool else {
            return CoreRead.json(Failure(error: "badArgs"))
        }
        let glass = args["glass"] as? [String: Any]
        let preset = ThemeCardPreset.matching(borderWidth: width, borderOpacity: opacity, shadow: shadow,
                                              topHighlight: highlight,
                                              glassTop: (glass?["top"] as? NSNumber)?.doubleValue,
                                              glassBottom: (glass?["bottom"] as? NSNumber)?.doubleValue)
        return CoreRead.json(Preset(preset: preset?.rawValue))
    }

    /// At most one byte past the limit, so a huge file is refused as too large without being read whole.
    static func read(path: String) -> Data? {
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        return try? handle.read(upToCount: ThemeDocument.maxBytes + 1) ?? Data()
    }

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        if op == "theme.draft.apply" { return applyDraft(args) }
        if op == "theme.card.preset" { return cardPreset(args) }
        guard op == "theme.validate" else { return nil }
        let carry = args["carryUnknownKeys"] as? Bool ?? false
        let knownFonts = Set((args["knownFonts"] as? [Any] ?? []).compactMap { $0 as? String })
        let reservedIds = Set((args["reservedIds"] as? [Any] ?? []).compactMap { $0 as? String })
        if let text = args["json"] as? String {
            return validate(Data(text.utf8), knownFonts: knownFonts, reservedIds: reservedIds, carry: carry)
        }
        guard let path = args["path"] as? String, !path.isEmpty else { return CoreRead.json(Failure(error: "badArgs")) }
        guard let data = read(path: path) else { return CoreRead.json(Failure(error: "unreadable")) }
        return validate(data, knownFonts: knownFonts, reservedIds: reservedIds, carry: carry)
    }
}
