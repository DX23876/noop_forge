import Foundation

/// One finding about a theme file. `code` is stable and listed in `Packages/StrandDesign/Themes/SCHEMA.md` ("Import
/// check"), so each app words it in its own language; `path` names the key (`colors.canvas`, `scene.sky[2].hour`,
/// empty for the file as a whole) and `args` carries the values the sentence needs, in the order SCHEMA.md gives.
public struct ThemeIssue: Codable, Equatable, Sendable {
    public enum Severity: String, Codable, Sendable { case error, warning }
    public let severity: Severity
    public let code: String
    public let path: String
    public let args: [String]

    public init(severity: Severity, code: String, path: String, args: [String] = []) {
        self.severity = severity
        self.code = code
        self.path = path
        self.args = args
    }

    /// For a finding about colours or the background: one English sentence that names the colour, the measured and
    /// the wanted value and what to change, for whoever writes the theme (a person or an AI agent). The generator
    /// says the same of a bundled theme (`contrast_advice`). Nil for every other code.
    public var advice: String? {
        switch code {
        case ThemeDocument.Code.lowContrast where args.count >= 4:
            let fix = args.count > 4 && !args[4].isEmpty ? ", for example to \(args[4])" : ""
            return "\(path) on \(args[1]) has a contrast of \(args[2]) in the \(args[0]) appearance and needs at least "
                + "\(args[3]). Change \(path).\(args[0])\(fix)."
        case ThemeDocument.Code.stagesTooClose where args.count >= 4:
            return "\(path) and sleepStages.colors.\(args[1]) have a contrast of \(args[2]) in the \(args[0]) appearance "
                + "and need at least \(args[3]). Make one of the two lighter or darker, or set sleepStages.mark to "
                + "height or pattern."
        case ThemeDocument.Code.unknownBackground where !args.isEmpty:
            return "This app does not know the background \(args[0]) and draws none. Set background to one of "  // i18n: ignore for whoever writes the file; the apps word the code themselves
                + args.dropFirst().joined(separator: ", ") + "."
        default:
            return nil
        }
    }

    private enum CodingKeys: String, CodingKey { case severity, code, path, args, advice }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(severity: try c.decode(Severity.self, forKey: .severity), code: try c.decode(String.self, forKey: .code),
                  path: try c.decode(String.self, forKey: .path), args: try c.decode([String].self, forKey: .args))
    }

    /// `advice` travels with the finding across the bridge.
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(severity, forKey: .severity)
        try c.encode(code, forKey: .code)
        try c.encode(path, forKey: .path)
        try c.encode(args, forKey: .args)
        try c.encodeIfPresent(advice, forKey: .advice)
    }
}

/// The answer to `ThemeDocument.validate`: the theme file in its canonical form when nothing in it is an error, the
/// id and name it gives (when they could be read) and every issue found.
public struct ThemeValidation: Sendable {
    /// The canonical, normalised theme file (UTF-8 JSON): every colour as `{light, dark}`, every default filled,
    /// numbers clamped into their ranges, unknown keys dropped, keys sorted. Nil when any issue is an error. It
    /// decodes as StrandDesign's `Theme` and is the file an export writes.
    public let json: Data?
    public let id: String?
    public let name: String?
    public let issues: [ThemeIssue]
}

/// The check of a theme file that does not ship with the app (an import, the editor's draft, an export), in the core
/// so both phones apply the same rules. The rules (keys, enums, ranges, required sets) are generated from
/// `Tools/gen_themes.py` into `ThemeDocumentRules`; the generator applies the same tables to the bundled themes.
///
/// The input is untrusted: its size is bounded (`maxBytes`), its nesting too (`ThemeDocumentRules.maxDepth`), it is
/// read by a strict parser of its own (`ThemeJSON`), and nothing here traps on any input.
public enum ThemeDocument {
    /// The largest theme file read; a bundled theme is about 6 KB.
    public static let maxBytes = 256 * 1024

    /// Checks `data` as a theme file. `knownFontFamilies` names the families the device has beyond the system faces
    /// and the bundled fonts (which are always known): the imported and installed ones. `reservedIds` are ids the file
    /// may not take (the bundled ones on an import; leave out the theme's own id when exporting or editing it).
    public static func validate(_ data: Data, knownFontFamilies: Set<String>, reservedIds: Set<String>) -> ThemeValidation {
        var checker = Checker(knownFamilies: Set(knownFontFamilies.map(familyKey)), reservedIds: reservedIds)
        guard data.count <= maxBytes else {
            checker.error(Code.tooLarge, "", [String(data.count), String(maxBytes)])
            return checker.result(nil)
        }
        let root: ThemeJSON
        do {
            root = try ThemeJSON.parse(data, maxDepth: ThemeDocumentRules.maxDepth)
        } catch ThemeJSON.ParseError.tooDeep {
            checker.error(Code.tooDeep, "", [String(ThemeDocumentRules.maxDepth)])
            return checker.result(nil)
        } catch {
            checker.error(Code.notJSON, "")
            return checker.result(nil)
        }
        let theme = checker.theme(root)
        return checker.result(theme)
    }

    /// `data`, a theme file read by the bounded parser, with its top-level `id` set to `id` (added when absent), in the
    /// canonical spelling. Nil when `data` is larger than `maxBytes`, too deep, not JSON or not an object. An import
    /// whose own id cannot be used takes a fresh one this way, before it is checked again.
    public static func settingID(_ id: String, in data: Data) -> Data? {
        guard data.count <= maxBytes,
              let root = try? ThemeJSON.parse(data, maxDepth: ThemeDocumentRules.maxDepth),
              case let .object(members) = root else { return nil }
        let rest = members.filter { $0.0 != "id" }
        return Data(ThemeJSON.object([("id", .string(id))] + rest).canonicalText.utf8)
    }

    /// `canonical` (a `validate` output) with every key of `source` that the check left out put back, at any depth of
    /// nested objects both share; lists are not merged. So a file written by a newer app keeps the parts this one does
    /// not know through an edit and an export, while every part it knows stays the checked one. Nil when either input
    /// cannot be read by the bounded parser or is not an object.
    public static func carryingUnknownKeys(from source: Data, into canonical: Data) -> Data? {
        guard source.count <= maxBytes, canonical.count <= maxBytes,
              let original = try? ThemeJSON.parse(source, maxDepth: ThemeDocumentRules.maxDepth),
              let checked = try? ThemeJSON.parse(canonical, maxDepth: ThemeDocumentRules.maxDepth),
              case .object = original, case .object = checked else { return nil }
        return Data(merged(checked, carrying: withoutShortRadii(original)).canonicalText.utf8)
    }

    /// `theme` without `radii.small`: the check has written the short form out as the older keys, which stand for it.
    private static func withoutShortRadii(_ theme: ThemeJSON) -> ThemeJSON {
        guard case let .object(members) = theme else { return theme }
        return .object(members.map { key, value in
            guard key == "radii", case let .object(radii) = value else { return (key, value) }
            return (key, .object(radii.filter { $0.0 != ThemeDocumentRules.radiusShortKey }))
        })
    }

    /// `checked` with the keys of `original` it lacks, recursing where both hold an object under the same key.
    private static func merged(_ checked: ThemeJSON, carrying original: ThemeJSON) -> ThemeJSON {
        guard case let .object(kept) = checked, case let .object(source) = original else { return checked }
        var lastSource: [String: ThemeJSON] = [:]
        var sourceOrder: [String] = []
        for (key, value) in source {
            if lastSource[key] == nil { sourceOrder.append(key) }
            lastSource[key] = value
        }
        let keptKeys = Set(kept.map(\.0))
        var out: [(String, ThemeJSON)] = kept.map { key, value in
            guard let from = lastSource[key] else { return (key, value) }
            return (key, merged(value, carrying: from))
        }
        for key in sourceOrder where !keptKeys.contains(key) {
            if let value = lastSource[key] { out.append((key, value)) }
        }
        return .object(out)
    }

    /// An id for a new theme named `name`: its letters and digits in lower case (accents folded), other characters as
    /// `-`, held to the id pattern, and numbered (`-2`, `-3`, ...) until it is in neither `taken` nor the reserved
    /// pattern's way. Always a valid id.
    public static func newID(from name: String, taken: Set<String>) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
            .lowercased()
        var slug = ""
        for scalar in folded.unicodeScalars {
            if ("a"..."z").contains(scalar) || ("0"..."9").contains(scalar) {
                slug.unicodeScalars.append(scalar)
            } else if !slug.isEmpty, slug.last != "-" {
                slug.append("-")
            }
        }
        while slug.hasSuffix("-") { slug.removeLast() }
        if let first = slug.unicodeScalars.first, !("a"..."z").contains(first) { slug = "theme-" + slug }
        if slug.unicodeScalars.count < ThemeDocumentRules.idLength.lowerBound { slug = slug.isEmpty ? "theme" : "theme-" + slug }
        let maxLength = ThemeDocumentRules.idLength.upperBound
        func trimmed(_ base: String, toFit suffix: String) -> String {
            var b = String(base.prefix(maxLength - suffix.count))
            while b.hasSuffix("-") { b.removeLast() }
            return b + suffix
        }
        let base = trimmed(slug, toFit: "")
        if !taken.contains(base) { return base }
        var n = 2
        while n <= taken.count + 2 {
            let candidate = trimmed(base, toFit: "-\(n)")
            if !taken.contains(candidate) { return candidate }
            n += 1
        }
        return trimmed(base, toFit: "-\(n)")
    }

    /// `name`, or when a theme here is already called that (case and accents ignored) the name with a number after it
    /// (`Lumen 2`, `Lumen 3`, ...), shortened so it stays within the name limit. An imported theme takes it, so two
    /// themes in the list never share a name.
    public static func uniqueName(_ name: String, taken: [String]) -> String {
        func key(_ s: String) -> String {
            s.trimmingCharacters(in: .whitespacesAndNewlines)
                .folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
        }
        let used = Set(taken.map(key))
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !used.contains(key(base)) { return base }
        var n = 2
        while true {
            let suffix = " \(n)"
            let room = max(ThemeDocumentRules.nameMax - suffix.unicodeScalars.count, 1)
            var head = base
            while head.unicodeScalars.count > room { head.removeLast() }
            let candidate = head.trimmingCharacters(in: .whitespaces) + suffix
            if !used.contains(key(candidate)) { return candidate }
            n += 1
        }
    }

    /// `data`, a theme file read by the bounded parser, with its top-level `name` set to `name` (added when absent),
    /// in the canonical spelling. Nil when `data` is larger than `maxBytes`, too deep, not JSON or not an object.
    public static func settingName(_ name: String, in data: Data) -> Data? {
        guard data.count <= maxBytes,
              let root = try? ThemeJSON.parse(data, maxDepth: ThemeDocumentRules.maxDepth),
              case let .object(members) = root else { return nil }
        var replaced = false
        var out: [(String, ThemeJSON)] = []
        for (key, value) in members {
            if key == "name" {
                if !replaced { out.append(("name", .string(name))) }
                replaced = true
            } else {
                out.append((key, value))
            }
        }
        if !replaced { out.append(("name", .string(name))) }
        return Data(ThemeJSON.object(out).canonicalText.utf8)
    }

    /// The stable issue codes (SCHEMA.md, "Import check").
    enum Code {
        // Errors
        static let notJSON = "notJSON"
        static let tooLarge = "tooLarge"
        static let tooDeep = "tooDeep"
        static let wrongSchema = "wrongSchema"
        static let missingKey = "missingKey"
        static let wrongType = "wrongType"
        static let unknownValue = "unknownValue"
        static let badHex = "badHex"
        static let badId = "badId"
        static let reservedId = "reservedId"
        static let nameEmpty = "nameEmpty"
        static let nameTooLong = "nameTooLong"
        static let familyName = "familyName"
        static let accentPair = "accentPair"
        static let skyFrames = "skyFrames"
        static let skyHours = "skyHours"
        // Warnings
        static let outOfRange = "outOfRange"
        static let unknownKey = "unknownKey"
        static let duplicateKey = "duplicateKey"
        static let unknownFont = "unknownFont"
        static let lowContrast = "lowContrast"
        static let stagesTooClose = "stagesTooClose"
        static let unknownBackground = "unknownBackground"
        static let scriptFallbackUncovered = "scriptFallbackUncovered"
        static let scriptUncovered = "scriptUncovered"
    }

    /// A family name with its spaces left out, in lower case, as StrandDesign's `ThemeFonts` finds a family.
    static func familyKey(_ family: String) -> String {
        family.filter { !$0.isWhitespace }.lowercased()
    }

    static let bundledFamilies: [String: Set<String>] = {
        var out: [String: Set<String>] = [:]
        for (family, scripts) in ThemeDocumentRules.bundledFamilyScripts { out[familyKey(family)] = Set(scripts) }
        return out
    }()

    /// The scripts the app's offered languages need (`AppLanguageCatalog.offered`, `LANGUAGE_SCRIPTS`), in the
    /// generator's order.
    static let requiredScripts: [String] = {
        var needed: Set<String> = ["latin"]
        for language in AppLanguageCatalog.offered {
            let code = language.tag.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { String($0).lowercased() } ?? ""
            needed.formUnion(ThemeDocumentRules.languageScripts[code] ?? [])
        }
        return ThemeDocumentRules.scripts.filter(needed.contains)
    }()
}

// MARK: - The checker

private typealias Members = [(String, ThemeJSON)]

private struct Checker {
    let knownFamilies: Set<String>
    let reservedIds: Set<String>
    var issues: [ThemeIssue] = []
    var id: String?
    var name: String?

    typealias Code = ThemeDocument.Code
    typealias R = ThemeDocumentRules

    init(knownFamilies: Set<String>, reservedIds: Set<String>) {
        self.knownFamilies = knownFamilies
        self.reservedIds = reservedIds
    }

    var hasError: Bool { issues.contains { $0.severity == .error } }

    mutating func error(_ code: String, _ path: String, _ args: [String] = []) {
        issues.append(ThemeIssue(severity: .error, code: code, path: path, args: args))
    }

    mutating func warn(_ code: String, _ path: String, _ args: [String] = []) {
        issues.append(ThemeIssue(severity: .warning, code: code, path: path, args: args))
    }

    func result(_ theme: ThemeJSON?) -> ThemeValidation {
        let json = hasError ? nil : theme.map { Data($0.canonicalText.utf8) }
        return ThemeValidation(json: json, id: id, name: name, issues: issues)
    }

    static func join(_ path: String, _ key: String) -> String { path.isEmpty ? key : path + "." + key }

    // MARK: Shapes

    /// The object's known members (a repeated key keeps its last value, and warns), unknown keys warned and dropped,
    /// a missing required key an error. A member that is `null` counts as present here; the caller decides.
    mutating func object(_ value: ThemeJSON, _ path: String, known: [String], required: Set<String>) -> [String: ThemeJSON]? {
        guard case let .object(members) = value else {
            error(Code.wrongType, path, ["object"])
            return nil
        }
        let knownSet = Set(known)
        var out: [String: ThemeJSON] = [:]
        var seen = Set<String>()
        for (key, member) in members {
            let first = seen.insert(key).inserted
            if !first { warn(Code.duplicateKey, Self.join(path, key)) }
            if knownSet.contains(key) {
                out[key] = member
            } else if first {
                warn(Code.unknownKey, Self.join(path, key))
            }
        }
        for key in known where required.contains(key) && out[key] == nil {
            error(Code.missingKey, Self.join(path, key))
        }
        return out
    }

    /// A member that is absent or `null`, as an optional group reads.
    static func present(_ obj: [String: ThemeJSON], _ key: String) -> ThemeJSON? {
        guard let v = obj[key] else { return nil }
        if case .null = v { return nil }
        return v
    }

    mutating func hex(_ value: ThemeJSON, _ path: String) -> String? {
        guard case let .string(text) = value else {
            error(Code.wrongType, path, ["colour"])
            return nil
        }
        let upper = text.uppercased()
        let scalars = Array(upper.unicodeScalars)
        let hexDigit: (Unicode.Scalar) -> Bool = { ("0"..."9").contains($0) || ("A"..."F").contains($0) }
        guard text.unicodeScalars.allSatisfy(\.isASCII), scalars.count == 7 || scalars.count == 9,
              scalars.first == "#", scalars.dropFirst().allSatisfy(hexDigit) else {
            error(Code.badHex, path, [String(text.prefix(64))])
            return nil
        }
        return upper
    }

    /// A colour: one hex for both appearances, or `{light, dark}`; written as `{light, dark}`.
    mutating func colour(_ value: ThemeJSON, _ path: String) -> ThemeJSON? {
        switch value {
        case .string:
            guard let h = hex(value, path) else { return nil }
            return .object([("light", .string(h)), ("dark", .string(h))])
        case .object:
            guard let o = object(value, path, known: ["light", "dark"], required: ["light", "dark"]),
                  let l = o["light"], let d = o["dark"] else { return nil }
            let light = hex(l, Self.join(path, "light")), dark = hex(d, Self.join(path, "dark"))
            guard let light, let dark else { return nil }
            return .object([("light", .string(light)), ("dark", .string(dark))])
        default:
            error(Code.wrongType, path, ["colour"])
            return nil
        }
    }

    /// A number moved into `ThemeDocumentRules.limits[limit]`, warned when it had to move.
    mutating func number(_ value: ThemeJSON, _ path: String, limit: String) -> ThemeJSON? {
        guard case let .number(v, _) = value else {
            error(Code.wrongType, path, ["number"])
            return nil
        }
        guard let range = R.limits[limit] else { return .number(v) }
        let c = min(max(v, range.lowerBound), range.upperBound)
        if c != v {
            warn(Code.outOfRange, path, [ThemeJSON.spell(v), ThemeJSON.spell(range.lowerBound), ThemeJSON.spell(range.upperBound)])
        }
        return .number(c)
    }

    /// `null` or a number in its range.
    mutating func optionalNumber(_ value: ThemeJSON, _ path: String, limit: String) -> ThemeJSON? {
        if case .null = value { return .null }
        return number(value, path, limit: limit)
    }

    /// A whole number moved into `range`.
    mutating func integer(_ value: ThemeJSON, _ path: String, range: ClosedRange<Int>) -> ThemeJSON? {
        guard case let .number(v, isInteger) = value, isInteger else {
            error(Code.wrongType, path, ["integer"])
            return nil
        }
        let c = min(max(v, Double(range.lowerBound)), Double(range.upperBound))
        if c != v {
            warn(Code.outOfRange, path, [ThemeJSON.spell(v), String(range.lowerBound), String(range.upperBound)])
        }
        return .number(c, integer: true)
    }

    mutating func bool(_ value: ThemeJSON, _ path: String) -> ThemeJSON? {
        guard case .bool = value else {
            error(Code.wrongType, path, ["boolean"])
            return nil
        }
        return value
    }

    mutating func choice(_ value: ThemeJSON, _ path: String, _ allowed: [String]) -> ThemeJSON? {
        guard case let .string(s) = value else {
            error(Code.wrongType, path, ["string"])
            return nil
        }
        guard allowed.contains(s) else {
            error(Code.unknownValue, path, [String(s.prefix(64))] + allowed)
            return nil
        }
        return value
    }

    /// `null` or one of `allowed`.
    mutating func optionalChoice(_ value: ThemeJSON, _ path: String, _ allowed: [String]) -> ThemeJSON? {
        if case .null = value { return .null }
        return choice(value, path, allowed)
    }

    mutating func family(_ value: ThemeJSON, _ path: String) -> String? {
        guard case let .string(s) = value else {
            error(Code.wrongType, path, ["string"])
            return nil
        }
        guard !s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, s.unicodeScalars.count <= R.familyMax else {
            error(Code.familyName, path, [String(R.familyMax)])
            return nil
        }
        return s
    }

    /// Each key of `known` that is present, checked by `check`, in `known`'s order.
    mutating func each(_ obj: [String: ThemeJSON], _ path: String, _ known: [String],
                       _ check: (inout Checker, ThemeJSON, String) -> ThemeJSON?) -> Members {
        var out: Members = []
        for key in known {
            guard let v = obj[key] else { continue }
            if let checked = check(&self, v, Self.join(path, key)) { out.append((key, checked)) }
        }
        return out
    }

    /// A group whose keys are optional with defaults (`controls`, `sectionLabel`, `tabBar`, `typography`): the file's
    /// keys checked, the rest filled.
    mutating func filled(_ obj: [String: ThemeJSON], _ path: String, defaults: [(String, ThemeJSON)],
                         _ check: (inout Checker, String, ThemeJSON, String) -> ThemeJSON?) -> Members {
        var out: Members = []
        for (key, fallback) in defaults {
            if let v = obj[key] {
                if let checked = check(&self, key, v, Self.join(path, key)) { out.append((key, checked)) }
            } else {
                out.append((key, fallback))
            }
        }
        return out
    }

    // MARK: The theme

    mutating func theme(_ root: ThemeJSON) -> ThemeJSON? {
        guard let top = object(root, "", known: R.topKeys, required: R.requiredTopKeys) else { return nil }
        var out: Members = [("schema", .number(Double(R.schemaVersion), integer: true))]

        if let schema = top["schema"] {
            guard case let .number(v, _) = schema, v == Double(R.schemaVersion) else {
                error(Code.wrongSchema, "schema", [Self.describe(schema), String(R.schemaVersion)])
                return nil
            }
        }

        if let v = top["id"] {
            if case let .string(s) = v {
                id = s
                let scalars = Array(s.unicodeScalars)
                let valid = R.idLength.contains(scalars.count) && scalars.first.map { ("a"..."z").contains($0) } == true
                    && scalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
                if !valid {
                    error(Code.badId, "id", [String(s.prefix(64))])
                } else if reservedIds.contains(s) {
                    error(Code.reservedId, "id", [s])
                } else {
                    out.append(("id", v))
                }
            } else {
                error(Code.wrongType, "id", ["string"])
            }
        }
        if let v = top["name"] {
            if case let .string(s) = v {
                if s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    error(Code.nameEmpty, "name")
                } else if s.unicodeScalars.count > R.nameMax {
                    name = s
                    error(Code.nameTooLong, "name", [String(R.nameMax)])
                } else {
                    name = s
                    out.append(("name", v))
                }
            } else {
                error(Code.wrongType, "name", ["string"])
            }
        }
        if let v = top["order"] {
            if let checked = integer(v, "order", range: R.orderRange) { out.append(("order", checked)) }
        } else {
            out.append(("order", .number(Double(R.importDefaultOrder), integer: true)))
        }
        if let v = top["scheme"], let checked = choice(v, "scheme", R.schemes) { out.append(("scheme", checked)) }

        if let v = top["colors"], let colors = colors(v) { out.append(("colors", .object(colors))) }
        if let v = top["fonts"], let fonts = fonts(v) { out.append(("fonts", .object(fonts))) }
        if let v = top["radii"], let radii = radii(v) {
            out.append(("radii", .object(radii)))
        }
        if let v = top["spacing"], let spacing = ladder(v, "spacing", R.spacing, R.spacingLadder, limit: "spacing") {
            out.append(("spacing", .object(spacing)))
        }
        if let v = top["card"], let card = card(v) { out.append(("card", .object(card))) }
        if let v = top["ring"], let ring = ring(v) { out.append(("ring", .object(ring))) }

        if let v = Self.present(top, "washes"), let o = object(v, "washes", known: R.washes, required: Set(R.washes)) {
            out.append(("washes", .object(each(o, "washes", R.washes) { $0.colour($1, $2) })))
        }
        if let v = Self.present(top, "scene"), let scene = scene(v) { out.append(("scene", .object(scene))) }
        if let v = Self.present(top, "chrome"), let o = object(v, "chrome", known: R.chromeKeys, required: []) {
            out.append(("chrome", .object(each(o, "chrome", R.chromeKeys) { $0.colour($1, $2) })))
        }
        if let v = Self.present(top, "palette"), let palette = palette(v) { out.append(("palette", .object(palette))) }
        if let v = Self.present(top, "controls"),
           let o = object(v, "controls", known: R.controlOptions.map(\.0), required: []) {
            let options = Dictionary(R.controlOptions, uniquingKeysWith: { a, _ in a })
            out.append(("controls", .object(filled(o, "controls", defaults: R.controlDefaults) { c, key, value, path in
                c.choice(value, path, options[key] ?? [])
            })))
        }
        if let v = Self.present(top, "sectionLabel"),
           let o = object(v, "sectionLabel", known: R.sectionLabelDefaults.map(\.0), required: []) {
            out.append(("sectionLabel", .object(filled(o, "sectionLabel", defaults: R.sectionLabelDefaults) { c, key, value, path in
                switch key {
                case "uppercase": return c.bool(value, path)
                case "tracking": return c.number(value, path, limit: "tracking")
                case "style": return c.choice(value, path, R.textStyles)
                case "role": return c.choice(value, path, R.fontRoles)
                default: return c.choice(value, path, R.textTones)
                }
            })))
        }
        if let v = Self.present(top, "pageGlow"), let glow = pageGlow(v) { out.append(("pageGlow", .object(glow))) }
        if let v = Self.present(top, "tabBar"),
           let o = object(v, "tabBar", known: R.tabBarDefaults.map(\.0), required: []) {
            out.append(("tabBar", .object(filled(o, "tabBar", defaults: R.tabBarDefaults) { c, key, value, path in
                switch key {
                case "contentFade": return c.number(value, path, limit: "contentFade")
                case "tint": return c.choice(value, path, R.tabTints)
                default: return c.optionalNumber(value, path, limit: "opacity")
                }
            })))
        }
        if let v = Self.present(top, "scriptFallbacks"), let o = object(v, "scriptFallbacks", known: R.scripts, required: []) {
            let fallbacks = each(o, "scriptFallbacks", R.scripts) { c, value, path in c.family(value, path).map(ThemeJSON.string) }
            if !fallbacks.isEmpty { out.append(("scriptFallbacks", .object(fallbacks))) }
        }
        if let v = Self.present(top, "typography"),
           let o = object(v, "typography", known: R.typographyDefaults.map(\.0), required: []) {
            out.append(("typography", .object(filled(o, "typography", defaults: R.typographyDefaults) { c, key, value, path in
                switch key {
                case "headerTitleScale": return c.number(value, path, limit: "titleScale")
                case "unitScale": return c.optionalNumber(value, path, limit: "unitScale")
                case "figureScale": return c.number(value, path, limit: "figureScale")
                case "unitWeight": return c.optionalChoice(value, path, R.weights)
                case "unitTone": return c.optionalChoice(value, path, R.textTones)
                default: return c.integer(value, path, range: R.figureWeightSteps)
                }
            })))
        }

        if let v = Self.present(top, "widgetSet"), let checked = choice(v, "widgetSet", R.widgetSets) {
            out.append(("widgetSet", checked))
        }

        for (group, table) in R.roleGroups {
            guard let v = Self.present(top, group), let o = object(v, group, known: table.map(\.key), required: []) else { continue }
            out.append((group, .object(filled(o, group, defaults: table.map { ($0.key, $0.standard) }) { c, key, value, path in
                guard let rule = table.first(where: { $0.key == key }) else { return nil }
                switch rule.kind {
                case "bool": return c.bool(value, path)
                case "number": return c.number(value, path, limit: rule.limit)
                case "optNumber": return c.optionalNumber(value, path, limit: rule.limit)
                case "optColour": return value == .null ? .null : c.colour(value, path)
                case "optChoice": return c.optionalChoice(value, path, rule.options)
                default: return c.choice(value, path, rule.options)
                }
            })))
        }
        if let v = Self.present(top, "sleepStages"), let stages = sleepStages(v) { out.append(("sleepStages", .object(stages))) }
        if let v = Self.present(top, "rating"), let o = object(v, "rating", known: R.ratingSteps, required: Set(R.ratingSteps)) {
            out.append(("rating", .object(each(o, "rating", R.ratingSteps) { $0.colour($1, $2) })))
        }
        if let v = Self.present(top, "background") {
            if case let .string(s) = v {
                // A background only a newer app ships is left out, so the page is drawn plain; an export carries it on.
                if R.backgrounds.contains(s) {
                    out.append(("background", v))
                } else {
                    warn(Code.unknownBackground, "background", [String(s.prefix(64))] + R.backgrounds)
                }
            } else {
                error(Code.wrongType, "background", ["string"])
            }
        }

        guard !hasError else { return nil }
        let theme = ThemeJSON.object(out)
        readability(theme)
        scriptCoverage(theme)
        return theme
    }

    static func describe(_ value: ThemeJSON) -> String {
        switch value {
        case .null: return "null"
        case let .bool(b): return b ? "true" : "false"
        case let .number(v, _): return ThemeJSON.spell(v)
        case let .string(s): return String(s.prefix(64))
        case .array: return "array"
        case .object: return "object"
        }
    }

    mutating func colors(_ value: ThemeJSON) -> Members? {
        let required = Set(R.allColors).subtracting(R.optionalColors)
        guard let o = object(value, "colors", known: R.allColors, required: required) else { return nil }
        var out: Members = []
        for key in R.allColors {
            let path = Self.join("colors", key)
            if R.optionalColors.contains(key), Self.present(o, key) == nil {
                out.append((key, .null))
            } else if let v = o[key], let c = colour(v, path) {
                out.append((key, c))
            }
        }
        let nulls = R.optionalColors.filter { Self.present(o, $0) == nil }
        if !nulls.isEmpty, nulls.count != R.optionalColors.count, let missing = nulls.first {
            error(Code.accentPair, Self.join("colors", missing), R.optionalColors)
        }
        return out
    }

    mutating func fonts(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "fonts", known: R.fontRoles, required: Set(R.fontRoles)) else { return nil }
        var out: Members = []
        for role in R.fontRoles {
            let path = Self.join("fonts", role)
            guard let v = o[role],
                  let r = object(v, path, known: ["family", "weight"], required: ["family", "weight"]) else { continue }
            let familyPath = Self.join(path, "family")
            let family = r["family"].flatMap { self.family($0, familyPath) }
            let weight = r["weight"].flatMap { choice($0, Self.join(path, "weight"), R.weights) }
            guard let family, let weight else { continue }
            let key = ThemeDocument.familyKey(family)
            let known = R.systemFamilies.contains(family) || ThemeDocument.bundledFamilies[key] != nil
                || knownFamilies.contains(key)
            if !known { warn(Code.unknownFont, familyPath, [family]) }
            out.append((role, .object([("family", .string(family)), ("weight", weight)])))
        }
        return out
    }

    /// `radii` or `spacing`: the required roles and the ladder, whose steps default.
    mutating func ladder(_ value: ThemeJSON, _ path: String, _ roles: [String], _ steps: [(String, Double)],
                         limit: String) -> Members? {
        guard let o = object(value, path, known: roles + steps.map(\.0), required: Set(roles)) else { return nil }
        var out = each(o, path, roles) { $0.number($1, $2, limit: limit) }
        for (key, fallback) in steps {
            if let v = o[key] {
                if let n = number(v, Self.join(path, key), limit: limit) { out.append((key, n)) }
            } else {
                out.append((key, .number(fallback)))
            }
        }
        return out
    }

    /// `radii`: the older keys, or the short form of four named steps (`ThemeDocumentRules.radiusSteps`), which gives
    /// every older key left out its step's value. Written as the older keys either way.
    mutating func radii(_ value: ThemeJSON) -> Members? {
        guard case let .object(members) = value else { return ladder(value, "radii", R.radii, R.radiusLadder, limit: "radius") }
        let keys = Set(members.map(\.0))
        guard keys.contains(R.radiusShortKey), keys.contains("sheet") || !R.radii.allSatisfy(keys.contains) else {
            return ladder(value, "radii", R.radii, R.radiusLadder, limit: "radius")
        }
        let steps = R.radiusSteps
        let old = R.radii + R.radiusLadder.map(\.0)
        guard let o = object(value, "radii", known: [R.radiusShortKey] + old, required: Set(steps.map(\.0))) else { return nil }
        let given = Dictionary(each(o, "radii", [R.radiusShortKey] + old) { $0.number($1, $2, limit: "radius") },
                               uniquingKeysWith: { a, _ in a })
        return old.compactMap { key in
            let step = steps.first { $0.1.contains(key) }?.0 ?? key
            return (given[key] ?? given[step]).map { (key, $0) }
        }
    }

    mutating func sleepStages(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "sleepStages", known: ["colors", "mark"], required: []) else { return nil }
        var out: Members = []
        if let v = Self.present(o, "colors") {
            if let c = object(v, "sleepStages.colors", known: R.sleepStages, required: Set(R.sleepStages)) {
                out.append(("colors", .object(each(c, "sleepStages.colors", R.sleepStages) { $0.colour($1, $2) })))
            }
        } else {
            out.append(("colors", .null))
        }
        if let v = o["mark"] {
            if let mark = choice(v, "sleepStages.mark", R.stageMarks) { out.append(("mark", mark)) }
        } else {
            out.append(("mark", .string(R.stageMarkDefault)))
        }
        return out
    }

    mutating func card(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "card", known: R.cardKeys, required: Set(R.cardKeys).subtracting(R.cardNullable))
        else { return nil }
        var out: Members = each(o, "card", ["borderWidth", "borderOpacity", "shadow", "topHighlight"]) { c, v, path in
            switch path {
            case "card.borderWidth": return c.number(v, path, limit: "borderWidth")
            case "card.borderOpacity": return c.number(v, path, limit: "opacity")
            default: return c.bool(v, path)
            }
        }
        if let g = Self.present(o, "glass") {
            if let glass = object(g, "card.glass", known: ["top", "bottom"], required: ["top", "bottom"]) {
                out.append(("glass", .object(each(glass, "card.glass", ["top", "bottom"]) { $0.number($1, $2, limit: "opacity") })))
            }
        } else {
            out.append(("glass", .null))
        }
        return out
    }

    mutating func ring(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "ring", known: R.ringKeys, required: Set(R.ringKeys).subtracting(R.ringNullable).subtracting(R.ringOptional))
        else { return nil }
        var out: Members = []
        if let t = Self.present(o, "trackOpacity") {
            if let n = number(t, "ring.trackOpacity", limit: "opacity") { out.append(("trackOpacity", n)) }
        } else {
            out.append(("trackOpacity", .null))
        }
        if let v = o["cap"], let cap = choice(v, "ring.cap", R.ringCaps) { out.append(("cap", cap)) }
        if let v = o["thickness"], let n = number(v, "ring.thickness", limit: "ringThickness") { out.append(("thickness", n)) }
        if let v = Self.present(o, "style"), let style = choice(v, "ring.style", R.ringStyles) { out.append(("style", style)) }
        if let v = Self.present(o, "own"), let own = bool(v, "ring.own") { out.append(("own", own)) }
        if let v = Self.present(o, "kept"),
           let kept = object(v, "ring.kept", known: R.keptRings, required: Set(R.keptRings)) {
            out.append(("kept", .object(each(kept, "ring.kept", R.keptRings) { $0.colour($1, $2) })))
        }
        return out
    }

    mutating func scene(_ value: ThemeJSON) -> Members? {
        let known = ["sky"] + R.sceneColors + R.sceneFlags
        guard let o = object(value, "scene", known: known, required: []) else { return nil }
        var out: Members = []
        if let v = o["sky"] {
            if case let .array(frames) = v {
                if !R.skyFrames.contains(frames.count) {
                    error(Code.skyFrames, "scene.sky", [String(R.skyFrames.lowerBound), String(R.skyFrames.upperBound), String(frames.count)])
                } else {
                    var checked: [ThemeJSON] = []
                    var hours: [Double] = []
                    for (i, frame) in frames.enumerated() {
                        let path = "scene.sky[\(i)]"
                        guard let f = object(frame, path, known: ["hour"] + R.skyKeys, required: Set(["hour"] + R.skyKeys)) else { continue }
                        var members: Members = []
                        if let h = f["hour"] {
                            if case let .number(hour, _) = h {
                                if let last = hours.last, hour <= last {
                                    error(Code.skyHours, Self.join(path, "hour"), [ThemeJSON.spell(hour)])
                                }
                                hours.append(hour)
                                members.append(("hour", .number(hour)))
                            } else {
                                error(Code.wrongType, Self.join(path, "hour"), ["number"])
                            }
                        }
                        members += each(f, path, R.skyKeys) { $0.colour($1, $2) }
                        checked.append(.object(members))
                    }
                    if let first = hours.first, let last = hours.last, first != 0 || last != 24 {
                        error(Code.skyHours, "scene.sky", [ThemeJSON.spell(first), ThemeJSON.spell(last)])
                    }
                    out.append(("sky", .array(checked)))
                }
            } else {
                error(Code.wrongType, "scene.sky", ["array"])
            }
        }
        out += each(o, "scene", R.sceneColors) { $0.colour($1, $2) }
        out += each(o, "scene", R.sceneFlags) { $0.bool($1, $2) }
        return out
    }

    mutating func palette(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "palette", known: R.paletteKeys + R.paletteGroups, required: []) else { return nil }
        var out = each(o, "palette", R.paletteKeys) { $0.colour($1, $2) }
        if let v = o["areas"], let areas = object(v, "palette.areas", known: R.paletteAreas, required: []) {
            out.append(("areas", .object(each(areas, "palette.areas", R.paletteAreas) { c, area, path in
                guard let a = c.object(area, path, known: R.areaKeys, required: []) else { return nil }
                return .object(c.each(a, path, R.areaKeys) { $0.colour($1, $2) })
            })))
        }
        if let v = o["status"], let status = object(v, "palette.status", known: R.statusKeys, required: []) {
            out.append(("status", .object(each(status, "palette.status", R.statusKeys) { $0.colour($1, $2) })))
        }
        for key in ["chartRange", "accentFill"] {
            if let v = o[key], let c = colour(v, "palette.\(key)") { out.append((key, c)) }
        }
        return out
    }

    mutating func pageGlow(_ value: ThemeJSON) -> Members? {
        guard let o = object(value, "pageGlow", known: R.glowKeys, required: ["color", "height", "opacity"]) else { return nil }
        var out: Members = []
        if let v = o["color"], let c = colour(v, "pageGlow.color") { out.append(("color", c)) }
        if let v = o["height"], let n = number(v, "pageGlow.height", limit: "glowHeight") { out.append(("height", n)) }
        if let v = o["opacity"], let n = number(v, "pageGlow.opacity", limit: "opacity") { out.append(("opacity", n)) }
        if let v = Self.present(o, "tabs") {
            if let tabs = object(v, "pageGlow.tabs", known: R.glowTabs, required: []) {
                out.append(("tabs", .object(each(tabs, "pageGlow.tabs", R.glowTabs) { $0.colour($1, $2) })))
            }
        } else {
            out.append(("tabs", .object([])))
        }
        return out
    }

    // MARK: Warnings on a theme that holds together

    /// Everything `Tools/gen_themes.py` measures on a bundled theme (`CONTRAST_CHECKS`), from the same table and at the
    /// same floors: an import is warned, not refused. Then every two neighbouring sleep stages of a theme that brings
    /// its own colours for them and no second mark.
    mutating func readability(_ theme: ThemeJSON) {
        func at(_ path: String, _ scheme: String) -> String? {
            var value: ThemeJSON? = theme
            for key in path.split(separator: ".") { value = value?[String(key)] }
            return value?[scheme]?.stringValue
        }
        for scheme in ["light", "dark"] {
            guard let surface = at("colors.surface", scheme) else { continue }
            var fills: [(String, String)] = ["canvas", "surface", "surfaceTop", "surfaceBottom", "inset"].compactMap { name in
                at("colors." + name, scheme).map { (name, $0) }
            }
            if let top = theme["card"]?["glass"]?["top"]?.numberValue {
                fills.append(("surfaceUnderGlass", Contrast.compositeHex("#FFFFFF" + Self.byte(top), over: surface)))
            }
            var seen = Set<String>()
            for row in R.contrastChecks {
                guard let floor = R.contrastFloors[row.floor] else { continue }
                var path = row.path
                var fg = at(path, scheme)
                if fg == nil, !row.instead.isEmpty {
                    path = row.instead
                    fg = at(path, scheme)
                }
                guard let fg else { continue }
                let on = row.against == "fills" ? fills : [(row.against.split(separator: ".").last.map(String.init) ?? row.against,
                                                            at(row.against, scheme) ?? "")]
                for (name, bg) in on where !bg.isEmpty {
                    let r = Contrast.ratio(fg, on: bg)
                    guard r < floor, seen.insert(path + " " + name).inserted else { continue }
                    warn(Code.lowContrast, path, [scheme, name, Contrast.measured(r), ThemeJSON.spell(floor),
                                                  Contrast.suggest(fg, on: bg, floor: floor)])
                }
            }
            guard theme["sleepStages"]?["mark"]?.stringValue == R.stageMarkDefault, let floor = R.contrastFloors["stages"] else { continue }
            for (a, b) in zip(R.sleepStages, R.sleepStages.dropFirst()) {
                guard let first = at("sleepStages.colors." + a, scheme), let second = at("sleepStages.colors." + b, scheme) else { continue }
                let r = Contrast.ratio(first, on: second)
                if r < floor {
                    warn(Code.stagesTooClose, "sleepStages.colors." + a, [scheme, b, Contrast.measured(r), ThemeJSON.spell(floor)])
                }
            }
        }
    }

    /// A script fallback that cannot cover its script, and a role whose bundled family lacks a script an offered app
    /// language needs with no fallback covering it. An imported family's coverage is not known here and is not judged.
    mutating func scriptCoverage(_ theme: ThemeJSON) {
        let bundled = ThemeDocument.bundledFamilies
        var fallbacks: [String: String] = [:]
        if case let .object(members)? = theme["scriptFallbacks"] {
            for (script, value) in members {
                guard let family = value.stringValue else { continue }
                fallbacks[script] = family
                if bundled[ThemeDocument.familyKey(family)]?.contains(script) != true {
                    warn(Code.scriptFallbackUncovered, "scriptFallbacks." + script, [family, script])
                }
            }
        }
        for role in R.fontRoles {
            guard let family = theme["fonts"]?[role]?["family"]?.stringValue, !R.systemFamilies.contains(family),
                  let own = bundled[ThemeDocument.familyKey(family)] else { continue }
            for script in ThemeDocument.requiredScripts where !own.contains(script) {
                let covered = fallbacks[script].flatMap { bundled[ThemeDocument.familyKey($0)] }?.contains(script) == true
                if !covered { warn(Code.scriptUncovered, "fonts.\(role).family", [family, script]) }
            }
        }
    }

    /// An opacity as the two hex digits the generator writes (`format(round(v * 255), "02X")`, half to even).
    static func byte(_ v: Double) -> String {
        String(format: "%02X", Int((min(max(v, 0), 1) * 255).rounded(.toNearestOrEven)))
    }
}

extension ThemeJSON {
    subscript(key: String) -> ThemeJSON? {
        guard case let .object(members) = self else { return nil }
        return members.last { $0.0 == key }?.1
    }

    var stringValue: String? {
        if case let .string(s) = self { return s }
        return nil
    }

    var numberValue: Double? {
        if case let .number(v, _) = self { return v }
        return nil
    }
}

/// The contrast maths of `Tools/gen_themes.py` and `ChromeContrastTests`: sRGB, alpha composited over an opaque fill,
/// WCAG relative luminance.
enum Contrast {
    static func rgba(_ hex: String) -> (Double, Double, Double, Double) {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let v = UInt64(s, radix: 16) ?? 0
        if s.count == 8 {
            return (Double((v >> 24) & 0xFF) / 255, Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255,
                    Double(v & 0xFF) / 255)
        }
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1)
    }

    static func composite(_ fg: String, over bg: String) -> (Double, Double, Double) {
        let f = rgba(fg), b = rgba(bg)
        return (f.3 * f.0 + (1 - f.3) * b.0, f.3 * f.1 + (1 - f.3) * b.1, f.3 * f.2 + (1 - f.3) * b.2)
    }

    static func compositeHex(_ fg: String, over bg: String) -> String {
        let c = composite(fg, over: bg)
        func h(_ x: Double) -> String { String(format: "%02X", Int((x * 255).rounded(.toNearestOrEven))) }
        return "#" + h(c.0) + h(c.1) + h(c.2)
    }

    static func luminance(_ c: (Double, Double, Double)) -> Double {
        func linear(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(c.0) + 0.7152 * linear(c.1) + 0.0722 * linear(c.2)
    }

    static func ratio(_ fg: String, on bg: String) -> Double {
        let b = rgba(bg)
        let l1 = luminance(composite(fg, over: bg)), l2 = luminance((b.0, b.1, b.2))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// A ratio with two decimals, cut rather than rounded, so a miss never reads as the value it missed.
    static func measured(_ ratio: Double) -> String {
        String(format: "%.2f", Double(Int(ratio * 100)) / 100)
    }

    /// The nearest colour to `fg` that reaches `floor` on `bg`: `fg` moved toward black or toward white in hundredths,
    /// whichever gets there first (black on a tie); empty when neither does. The generator's `suggest`.
    static func suggest(_ fg: String, on bg: String, floor: Double) -> String {
        let base = composite(fg, over: bg)
        for step in 1...100 {
            for toward in [0.0, 1.0] {
                let candidate = mixHex(base, toward: toward, amount: Double(step) / 100)
                if ratio(candidate, on: bg) >= floor { return candidate }
            }
        }
        return ""
    }

    private static func mixHex(_ c: (Double, Double, Double), toward: Double, amount: Double) -> String {
        func h(_ x: Double) -> String { String(format: "%02X", Int((x * (1 - amount) + toward * amount) * 255 + 0.5)) }
        return "#" + h(c.0) + h(c.1) + h(c.2)
    }
}
