import Foundation

/// A bundled theme the wearer changed in place, without a copy. Its file is the whole changed theme under the bundled
/// id, so every reader of theme files draws it as it is, plus `adjusted`: only what the wearer changed. After an app
/// update the changes go onto the new version of the theme (`rebased`), so it keeps the wearer's colours and still gets
/// what the update brought. Deleting the file puts the theme back to the one that ships.
///
/// Analysis migration required: no. Themes change how the app looks, never a stored value.
public enum ThemeAdjustment {
    /// The top-level key with the wearer's changes. A theme file without it is no adjusted theme.
    public static let key = "adjusted"

    /// Names a theme file does not say how it is drawn with: never a change.
    private static let identity: Set<String> = ["schema", "id", "order", "name", key]

    /// The file to store for `edited`, a checked theme file made from the bundled theme `base`. Nil when nothing
    /// differs from the bundled theme (it is the standard one again) or either cannot be read.
    public static func file(base: Data, edited: Data, knownFontFamilies: Set<String>) -> Data? {
        guard let from = canonical(base, knownFontFamilies), let to = canonical(edited, knownFontFamilies),
              case let .object(changes)? = difference(from.value, to.value, top: true), !changes.isEmpty else { return nil }
        var out = to
        for key in ["id", "order", "name"] { out[key] = from[key] }
        out[key] = .object(changes)
        return Data(out.value.canonicalText.utf8)
    }

    /// `file`, an adjusted theme as stored, made anew from today's bundled theme `base`. Nil when `file` holds no changes.
    public static func rebased(file: Data, onto base: Data, knownFontFamilies: Set<String>) -> Data? {
        guard let changes = changes(in: file), let stored = parsed(file), let from = canonical(base, knownFontFamilies),
              var out = EditableObject(applying(changes, to: from.value, stored: stored.value)) else { return nil }
        out[key] = changes
        return Data(out.value.canonicalText.utf8)
    }

    /// `file` as an ordinary theme file, for the editor and an export: without the record of the changes.
    public static func plain(_ file: Data) -> Data? {
        guard var out = parsed(file) else { return nil }
        out[key] = nil
        return Data(out.value.canonicalText.utf8)
    }

    /// Whether `file` is an adjusted bundled theme.
    public static func isAdjusted(_ file: Data) -> Bool { changes(in: file) != nil }

    // MARK: The changes

    private static func changes(in file: Data) -> ThemeJSON? {
        guard case let .object(members)? = parsed(file)?[key], !members.isEmpty else { return nil }
        return .object(members)
    }

    private static func parsed(_ data: Data) -> EditableObject? {
        guard data.count <= ThemeDocument.maxBytes,
              let root = try? ThemeJSON.parse(data, maxDepth: ThemeDocumentRules.maxDepth) else { return nil }
        return EditableObject(root)
    }

    /// The checked form of a theme, so that two spellings of one value never count as a change.
    private static func canonical(_ data: Data, _ known: Set<String>) -> EditableObject? {
        ThemeDocument.validate(data, knownFontFamilies: known, reservedIds: []).json.flatMap(parsed)
    }

    /// What `new` has that `old` has not: nested objects key by key, a colour, a list or a plain value whole, and null
    /// for a key that is gone. Nil when they are the same.
    static func difference(_ old: ThemeJSON, _ new: ThemeJSON, top: Bool = false) -> ThemeJSON? {
        if old == new { return nil }
        guard !isPair(old), !isPair(new), case let .object(before) = old, case let .object(after) = new else { return new }
        let a = EditableObject(before), b = EditableObject(after)
        var out: [(String, ThemeJSON)] = []
        for (key, value) in after where !(top && identity.contains(key)) {
            if let was = a[key] {
                if let change = difference(was, value) { out.append((key, change)) }
            } else if value != .null {
                out.append((key, value))
            }
        }
        for (key, value) in before where value != .null && b[key] == nil && !(top && identity.contains(key)) {
            out.append((key, .null))
        }
        return out.isEmpty ? nil : .object(out)
    }

    /// `value` with `changes` laid over it, the way back from `difference`. A change to null is a key that is gone, or
    /// one a theme writes as null: `stored`, the file the changes came with, has it or not.
    static func applying(_ changes: ThemeJSON, to value: ThemeJSON, stored: ThemeJSON?) -> ThemeJSON {
        guard !isPair(changes), case let .object(new) = changes else { return changes }
        var out = isPair(value) ? EditableObject() : EditableObject(value) ?? EditableObject()
        let kept = EditableObject(stored)
        for (key, change) in new {
            if change == .null, kept?[key] == nil {
                out[key] = nil
            } else {
                out[key] = out[key].map { applying(change, to: $0, stored: kept?[key]) } ?? change
            }
        }
        return out.value
    }

    /// A colour with a light and a dark side.
    static func isPair(_ value: ThemeJSON) -> Bool {
        guard case let .object(members) = value, members.count == 2 else { return false }
        return Set(members.map(\.0)) == ["light", "dark"]
    }
}
