import SwiftUI
import os
#if canImport(CoreText)
import CoreText
#endif
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Fonts by theme role. A role names a family; three names stand for the system faces (`system`,
/// `system-rounded`, `system-serif`), any other is a bundled family (`catalog`, registered by `registerBundled()`)
/// one the wearer imported (`noteImportedFamily(_:)`) or an installed one. A family that resolves to neither falls back to the system face of the role's default
/// design, so a theme never draws in a missing font.
///
/// Every function that takes `theme:` reads the theme drawn now (`ThemeStore.current`) when it is left out, which is
/// the fast way: the store's reference knows which roles are themed and keeps each role's script fallback.
public enum ThemeFonts {
    public static let systemFamily = "system"
    public static let systemRoundedFamily = "system-rounded"
    public static let systemSerifFamily = "system-serif"

    /// The roles a theme can set, by name, for code that addresses one generically (an editor, a preview).
    public enum Role: String, CaseIterable, Sendable {
        case figure, title, section, headline, body, label, caption, editorial

        /// One bit per role, for a set of roles held in a number.
        var bit: UInt16 {
            switch self {
            case .figure: return 1 << 0
            case .title: return 1 << 1
            case .section: return 1 << 2
            case .headline: return 1 << 3
            case .body: return 1 << 4
            case .label: return 1 << 5
            case .caption: return 1 << 6
            case .editorial: return 1 << 7
            }
        }
    }

    /// Registers every font that ships inside the app (`Resources/Fonts/Bundled`, listed in its `manifest.json` and
    /// generated into `catalog`) with CoreText, for this process only, so a theme can name them. Registering all
    /// 79 files takes about half a second, so it runs on a background queue and the call returns at once; a family
    /// asked for before its turn (`resolvedFamily(_:)`, so every themed `font`) is registered on the spot. Safe from
    /// any thread and any number of times: each file is registered once. Call it at launch, in the app and in each
    /// extension that draws themed text.
    public static func registerBundled() {
        guard registry.startBackgroundOnce() else { return }
        DispatchQueue.global(qos: .utility).async {
            for family in BundledFontCatalog.families { _ = registry.register(family) }
        }
    }

    /// Registers every bundled family now, on the calling thread, and reports the files that would not register.
    @discardableResult
    static func registerBundledNow() -> [String] {
        BundledFontCatalog.families.flatMap { registry.register($0).failed }
    }

    /// Whether `family` can be drawn: a system face always, a bundled or installed family once it resolves.
    public static func isInstalled(_ family: String) -> Bool {
        isSystem(family) || resolvedFamily(family) != nil
    }

    /// The name the system knows a theme's family by: a bundled family by its registered name (registering it now
    /// if the background pass has not reached it), an installed one as it is. Case and spaces are ignored
    /// ("instrumentsans" finds Instrument Sans). Nil for a system face and for a family that is neither bundled nor
    /// installed. Kept per name once found, so a drawn text costs one dictionary lookup.
    public static func resolvedFamily(_ family: String) -> String? {
        guard !isSystem(family) else { return nil }
        if let hit = resolvedNames.withLockUnchecked({ $0[family] }) { return hit }
        let key = familyKey(family)
        let found: String?
        if let bundled = bundledByKey[key] {
            let result = registry.register(bundled)
            // A family whose files would not register is asked again next time rather than kept as missing.
            guard result.name != nil else { return nil }
            found = result.name
        } else {
            found = importedFamilies.withLockUnchecked({ $0[key] }) ?? installedFamilies[key]
        }
        resolvedNames.withLockUnchecked { $0[family] = .some(found) }
        return found
    }

    /// `resolvedFamily(_:)` by the name a theme wrote, so the normalised key is built once per name.
    private static let resolvedNames = OSAllocatedUnfairLock<[String: String?]>(initialState: [:])

    /// Families registered in this process from font files the wearer imported, by key, under the name CoreText
    /// registered them with. Looked up after the bundled ones and before the device's installed ones.
    private static let importedFamilies = OSAllocatedUnfairLock<[String: String]>(initialState: [:])

    /// Makes a family the app registered from an imported file drawable by its name (case and spaces ignored), and
    /// forgets the lookups that found nothing, so a theme naming it draws it from now on.
    public static func noteImportedFamily(_ registeredName: String) {
        importedFamilies.withLockUnchecked { $0[familyKey(registeredName)] = registeredName }
        resolvedNames.withLockUnchecked { names in names = names.filter { $0.value != nil } }
    }

    /// Undoes `noteImportedFamily(_:)` after the family's files were removed; a theme naming it falls back again.
    public static func forgetImportedFamily(_ registeredName: String) {
        let key = familyKey(registeredName)
        importedFamilies.withLockUnchecked { $0[key] = nil }
        resolvedNames.withLockUnchecked { names in
            names = names.filter { familyKey($0.key) != key && $0.value != .some(registeredName) }
        }
    }

    static func isSystem(_ family: String) -> Bool {
        family == systemFamily || family == systemRoundedFamily || family == systemSerifFamily
    }

    /// A family name with its spaces left out, in lower case: the key bundled and installed families are found by.
    static func familyKey(_ family: String) -> String {
        family.filter { !$0.isWhitespace }.lowercased()
    }

    /// The bundled families, in the manifest's order: name, scripts, tabular figures, variable axis and weights,
    /// for a picker that marks what each font lacks.
    public static var catalog: [ThemeFontFamily] { BundledFontCatalog.families }

    /// The bundled family a theme names (case and spaces ignored), nil for a system face or an unknown name. Kept per
    /// name once looked up.
    public static func bundledFamily(_ family: String) -> ThemeFontFamily? {
        if let hit = bundledNames.withLockUnchecked({ $0[family] }) { return hit }
        let found = bundledByKey[familyKey(family)]
        bundledNames.withLockUnchecked { $0[family] = .some(found) }
        return found
    }

    private static let bundledNames = OSAllocatedUnfairLock<[String: ThemeFontFamily?]>(initialState: [:])

    private static let bundledByKey: [String: ThemeFontFamily] =
        Dictionary(BundledFontCatalog.families.map { (familyKey($0.family), $0) }, uniquingKeysWith: { first, _ in first })

    /// The bundled font files' folder inside the package's resource bundle.
    static var bundledFontsURL: URL? {
        Bundle.module.url(forResource: "Fonts", withExtension: nil)?.appendingPathComponent("Bundled", isDirectory: true)
    }

    static let registry = BundledFontRegistry()

    /// Installed families by key (fonts of the system or of the device). Bundled ones are looked up first, so this
    /// list may be read before they are registered.
    private static let installedFamilies: [String: String] = {
        #if canImport(UIKit)
        let names = UIFont.familyNames
        #elseif canImport(AppKit)
        let names = NSFontManager.shared.availableFontFamilies
        #else
        let names: [String] = []
        #endif
        return Dictionary(names.map { (familyKey($0), $0) }, uniquingKeysWith: { first, _ in first })
    }()

    /// The system design a family stands for, or the role's own default design when the family is not drawable.
    static func design(for family: String, fallback: Font.Design) -> Font.Design {
        switch family {
        case systemFamily: return .default
        case systemRoundedFamily: return .rounded
        case systemSerifFamily: return .serif
        default: return fallback
        }
    }

    /// The role's design when its own family cannot be drawn: that of its default.
    static func fallbackDesign(_ role: Role) -> Font.Design {
        design(for: defaultRole(role).family, fallback: .default)
    }

    public static func role(_ role: Role, in fonts: ThemeFontSet) -> ThemeFontRole {
        switch role {
        case .figure: return fonts.figure
        case .title: return fonts.title
        case .section: return fonts.section
        case .headline: return fonts.headline
        case .body: return fonts.body
        case .label: return fonts.label
        case .caption: return fonts.caption
        case .editorial: return fonts.editorial
        }
    }

    public static func defaultRole(_ role: Role) -> ThemeFontRole { self.role(role, in: ThemeCatalog.defaultFonts) }

    /// The theme a call reads: the one passed, else the one drawn now. A passed theme equal to the one drawn now reads
    /// the store's reference, so its caches serve it.
    static func resolved(_ theme: Theme?) -> ResolvedTheme {
        let current = ThemeStore.current
        guard let theme else { return current }
        if theme.id == current.id && theme == current.theme { return current }
        // Another theme (a picker's preview, the fallback in a widget) is resolved once and kept until the next one.
        if let last = lastPassed.withLockUnchecked({ $0 }), last.id == theme.id, last.theme == theme { return last }
        let made = ResolvedTheme(theme)
        lastPassed.withLockUnchecked { $0 = made }
        return made
    }

    private static let lastPassed = OSAllocatedUnfairLock<ResolvedTheme?>(initialState: nil)

    /// Whether the theme (the one drawn now when left out) leaves this role as the code drew it before themes.
    public static func isDefault(_ role: Role, theme: Theme? = nil) -> Bool {
        guard let theme else { return ThemeStore.current.isDefault(role) }
        return self.role(role, in: theme.fonts) == defaultRole(role)
    }

    /// The base point size of a text style at the default text size, for a custom face that scales with it.
    static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: return 34
        case .title: return 28
        case .title2: return 22
        case .title3: return 20
        case .headline: return 17
        case .body: return 17
        case .callout: return 16
        case .subheadline: return 15
        case .footnote: return 13
        case .caption: return 12
        case .caption2: return 11
        default: return 17
        }
    }

    /// A role at a text style. `defaultWeight` and `defaultDesign` are what the call site drew before themes (nil
    /// weight: the style's own, semibold for `.headline`): a role the theme leaves at its default draws exactly that;
    /// a themed role takes its family and its weight, or `themedWeight` when the caller derives one (figures). The
    /// family follows `choice(_:weight:theme:language:)`, so a script the family lacks draws in the theme's fallback.
    public static func font(_ role: Role, style: Font.TextStyle, defaultWeight: Font.Weight?,
                            defaultDesign: Font.Design = .default, themedWeight: ThemeFontWeight? = nil,
                            theme: Theme? = nil, language: String? = nil) -> Font {
        font(role, style: style, scale: 1, defaultWeight: defaultWeight, defaultDesign: defaultDesign,
             themedWeight: themedWeight, in: resolved(theme), language: language ?? uiLanguage)
    }

    /// A role at `scale` times a text style's size, following Dynamic Type and its cap (`.dynamicTypeSize`) live as the
    /// style does. A themed family draws at the scaled size relative to the style; a system face draws at the text
    /// style nearest the scaled size, since a system font has no relative size of its own. At `scale` 1 this is
    /// `font(_:style:defaultWeight:)`.
    public static func font(_ role: Role, style: Font.TextStyle, scale: CGFloat, defaultWeight: Font.Weight?,
                            defaultDesign: Font.Design = .default, themedWeight: ThemeFontWeight? = nil,
                            theme: Theme? = nil, language: String? = nil) -> Font {
        font(role, style: style, scale: scale, defaultWeight: defaultWeight, defaultDesign: defaultDesign,
             themedWeight: themedWeight, in: resolved(theme), language: language ?? uiLanguage)
    }

    static func font(_ role: Role, style: Font.TextStyle, scale: CGFloat, defaultWeight: Font.Weight?,
                     defaultDesign: Font.Design, themedWeight: ThemeFontWeight?, in t: ResolvedTheme,
                     language: String) -> Font {
        let scaledStyle = scale == 1 ? style : nearestStyle(baseSize(style) * scale)
        guard !t.isDefault(role) else {
            return .system(scaledStyle, design: defaultDesign, weight: defaultWeight)
        }
        let r = self.role(role, in: t.fonts)
        let drawn = choice(role, weight: themedWeight ?? r.weight, in: t, language: language)
        let figureScale = role == .figure ? CGFloat(t.typography.figureScale) : 1
        if let family = resolvedFamily(drawn.family) {
            return Font.custom(family, size: baseSize(style) * scale * figureScale, relativeTo: style).weight(drawn.weight.fontWeight)
        }
        // A system face the theme names takes the theme's figure size too, as on Android.
        let themedStyle = figureScale == 1 ? scaledStyle : nearestStyle(baseSize(style) * scale * figureScale)
        return .system(themedStyle, design: design(for: r.family, fallback: fallbackDesign(role)),
                       weight: drawn.weight.fontWeight)
    }

    /// The text style whose base size is nearest `size` points (the smaller one on a tie).
    static func nearestStyle(_ size: CGFloat) -> Font.TextStyle {
        let styles: [Font.TextStyle] = [.caption2, .caption, .footnote, .subheadline, .callout, .body, .title3, .title2,
                                        .title, .largeTitle]
        return styles.min { abs(baseSize($0) - size) < abs(baseSize($1) - size) } ?? .body
    }

    /// The role a text drawn at `style`, `weight` and `design` belongs to, so a literal `.system(style, design:,
    /// weight:)` can become a themed font by rule rather than by a name per combination
    /// (`docs/fork/design/THEME_TOKEN_MAP.md`): rounded text is a title from `.title3` up and a figure below it;
    /// other text is a section from `.title3` up, the headline at `.headline`, a label when semibold or heavier, and
    /// body or caption text (by size) otherwise. A nil weight is the style's own.
    public static func role(style: Font.TextStyle, weight: Font.Weight?, design: Font.Design) -> Role {
        let large = style == .largeTitle || style == .title || style == .title2 || style == .title3
        if design == .rounded { return large ? .title : .figure }
        if design == .serif { return .editorial }
        if large { return .section }
        if style == .headline { return .headline }
        if let weight, weight == .semibold || weight == .bold || weight == .heavy || weight == .black { return .label }
        return style == .footnote || style == .caption || style == .caption2 ? .caption : .body
    }

    /// A text style's font by `role(style:weight:design:)`: exactly `.system(style, design:, weight:)` while the theme
    /// leaves that role at its default. A themed figure takes the figure weight for the style's size
    /// (`figureWeight(size:)`), as `ForgeFont.figure` does.
    public static func text(_ style: Font.TextStyle, weight: Font.Weight? = nil, design: Font.Design = .default,
                            theme: Theme? = nil, language: String? = nil) -> Font {
        let t = resolved(theme)
        let role = self.role(style: style, weight: weight, design: design)
        let themed: ThemeFontWeight? = role == .figure ? figureWeight(size: baseSize(style), in: t) : nil
        return font(role, style: style, scale: 1, defaultWeight: weight, defaultDesign: design, themedWeight: themed,
                    in: t, language: language ?? uiLanguage)
    }

    /// A text at a fixed point size (no Dynamic Type): exactly `.system(size:weight:design:)` while the theme leaves
    /// its role at the default; a themed role takes its family at the call site's weight. Rounded text at a fixed
    /// size is a figure; other text takes the rule above with the size's nearest style.
    public static func fixed(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                             theme: Theme? = nil, language: String? = nil) -> Font {
        let t = resolved(theme)
        let style: Font.TextStyle = size >= 20 ? .title3 : size >= 16 ? .body : size >= 13 ? .subheadline : .caption
        let role: Role = design == .rounded ? .figure : self.role(style: style, weight: weight, design: design)
        // A themed figure takes the theme's figure weight for its size, as `ForgeFont.figure` does; the default
        // figure keeps the call site's weight.
        let themedFigure = role == .figure && !t.isDefault(.figure)
        let drawn = themedFigure ? figureWeight(size: size, in: t).fontWeight : weight
        return font(role, size: size, weight: drawn, defaultDesign: design, in: t, language: language ?? uiLanguage)
    }

    /// A role at a fixed point size (already scaled by the caller), with the weight the call site asks for. A themed
    /// role's family follows `choice(_:weight:theme:language:)`.
    public static func font(_ role: Role, size: CGFloat, weight: Font.Weight,
                            defaultDesign: Font.Design = .default, theme: Theme? = nil,
                            language: String? = nil) -> Font {
        font(role, size: size, weight: weight, defaultDesign: defaultDesign, in: resolved(theme),
             language: language ?? uiLanguage)
    }

    static func font(_ role: Role, size: CGFloat, weight: Font.Weight, defaultDesign: Font.Design, in t: ResolvedTheme,
                     language: String) -> Font {
        // Every default role names a system face, so the default draws the system font at the call site's design.
        guard !t.isDefault(role) else { return .system(size: size, weight: weight, design: defaultDesign) }
        let r = self.role(role, in: t.fonts)
        var family = r.family
        var drawnWeight = weight
        if let fallback = t.scriptFallback(for: r.family, language: language) {
            family = fallback.family
            if let named = ThemeFontWeight.named(weight) { drawnWeight = fallback.nearestWeight(named).fontWeight }
        }
        let scale = role == .figure ? CGFloat(t.typography.figureScale) : 1
        if let resolved = resolvedFamily(family) {
            return Font.custom(resolved, fixedSize: size * scale).weight(drawnWeight)
        }
        return .system(size: size * scale, weight: drawnWeight, design: design(for: r.family, fallback: fallbackDesign(role)))
    }

    /// The family and weight a themed role draws in for an app language: its own, unless the language needs a
    /// script its bundled family lacks and the theme names a bundled fallback that covers it
    /// (`Theme.scriptFallbacks`); then the fallback at the same weight, moved to the nearest weight it has. A system
    /// face, an installed family and a role at its default keep their own family. Android resolves the same rule
    /// (`themeFontChoice` in ForgeTheme.kt).
    public static func choice(_ role: Role, weight: ThemeFontWeight? = nil, theme: Theme? = nil,
                              language: String? = nil) -> ThemeFontChoice {
        choice(role, weight: weight, in: resolved(theme), language: language ?? uiLanguage)
    }

    static func choice(_ role: Role, weight: ThemeFontWeight?, in t: ResolvedTheme, language: String) -> ThemeFontChoice {
        let r = self.role(role, in: t.fonts)
        let w = weight ?? r.weight
        guard !t.isDefault(role), let fallback = t.scriptFallback(for: r.family, language: language) else {
            return ThemeFontChoice(family: r.family, weight: w)
        }
        return ThemeFontChoice(family: fallback.family, weight: fallback.nearestWeight(w))
    }

    /// The theme's bundled fallback (by `fallbacks`, script to family) for the first script (in `ThemeFontScript`
    /// order) that `language` needs and the bundled `family` lacks; nil when the family covers the language, is not
    /// bundled, or the theme has no fallback that is bundled and covers that script.
    static func scriptFallback(for family: String, fallbacks: [String: String], language: String) -> ThemeFontFamily? {
        guard !fallbacks.isEmpty, let own = bundledFamily(family) else { return nil }
        let missing = own.missingScripts(ThemeFontScript.required(forLanguage: language))
        guard !missing.isEmpty else { return nil }
        for script in ThemeFontScript.allCases where missing.contains(script) {
            if let name = fallbacks[script.rawValue], let fallback = bundledFamily(name), fallback.scripts.contains(script) {
                return fallback
            }
        }
        return nil
    }

    /// The language the app's text is in: the localisation the main bundle resolves (`preferredLocalizations`),
    /// else the first preferred language. Kept until the locale changes (`NSLocale.currentLocaleDidChangeNotification`).
    public static var uiLanguage: String { languageCache.value }

    static let languageCache = UILanguageCache()

    /// A figure's weight at `size` points: the theme's figure weight from 40 points up, one step heavier from 24,
    /// two below that (the default light gives light, regular and medium, as before themes).
    public static func figureWeight(size: CGFloat, theme: Theme? = nil) -> ThemeFontWeight {
        figureWeight(size: size, in: resolved(theme))
    }

    static func figureWeight(size: CGFloat, in t: ResolvedTheme) -> ThemeFontWeight {
        // `ThemeTypography.figureWeightStep` names per size step (1 for every theme before it, 0 keeps one weight).
        let w = t.fonts.figure.weight
        let step = t.typography.figureWeightStep
        return size >= 40 ? w : size >= 24 ? w.stepped(step) : w.stepped(2 * step)
    }
}

/// A writing system a bundled font covers, as its manifest names it (measured from each font's character map).
public enum ThemeFontScript: String, Hashable, Sendable, CaseIterable {
    /// The basic Latin letters.
    case latin
    /// Latin Extended-A, which Polish, Czech or Turkish need beyond the basic letters.
    case latinExtended = "latin-ext"
    case cyrillic, greek, vietnamese

    /// The scripts an app language needs, by its language code ("pl", "ru", "pt-BR"): Latin always, plus what
    /// `ThemeDefaults.languageScripts` (generated from `LANGUAGE_SCRIPTS` in `Tools/gen_themes.py`) lists for it.
    public static func required(forLanguage code: String) -> Set<ThemeFontScript> {
        let language = code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
        return Set([.latin]).union(ThemeDefaults.languageScripts[language] ?? [])
    }
}

/// The family and weight a themed role draws in (`ThemeFonts.choice`).
public struct ThemeFontChoice: Hashable, Sendable {
    public let family: String
    public let weight: ThemeFontWeight

    public init(family: String, weight: ThemeFontWeight) {
        self.family = family
        self.weight = weight
    }
}

/// The app's text language, read once and read again after the locale changed.
final class UILanguageCache: @unchecked Sendable {
    private let lock = NSLock()
    private var cached: String?
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(forName: NSLocale.currentLocaleDidChangeNotification,
                                                          object: nil, queue: nil) { [weak self] _ in self?.invalidate() }
    }

    var value: String {
        lock.lock()
        defer { lock.unlock() }
        if let cached { return cached }
        let live = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en"
        cached = live
        return live
    }

    func invalidate() {
        lock.lock()
        cached = nil
        lock.unlock()
    }
}

extension ThemeFontWeight {
    /// The named weight a SwiftUI weight is, nil for one outside the nine names.
    static func named(_ weight: Font.Weight) -> ThemeFontWeight? { allCases.first { $0.fontWeight == weight } }
}

/// One font file of a bundled family; `weight` is nil for a variable file, which carries every weight of its range.
public struct ThemeFontFile: Hashable, Sendable {
    public let name: String
    public let weight: Int?

    public init(name: String, weight: Int?) {
        self.name = name
        self.weight = weight
    }
}

/// A family bundled with the app, as `Resources/Fonts/Bundled/manifest.json` lists it.
public struct ThemeFontFamily: Hashable, Sendable, Identifiable {
    /// The name a theme writes, and the picker shows.
    public let family: String
    /// The family's folder under `Bundled`, beside its `OFL.txt`.
    public let directory: String
    public let files: [ThemeFontFile]
    public let scripts: Set<ThemeFontScript>
    /// Whether the font has tabular figures (the `tnum` feature), which the figure roles need so numbers keep
    /// their width as they change.
    public let tabularFigures: Bool
    /// One file with a weight axis rather than one file per weight.
    public let variable: Bool
    public let weightMin: Int
    public let weightMax: Int

    public var id: String { family }

    public init(family: String, directory: String, files: [ThemeFontFile], scripts: Set<ThemeFontScript>,
                tabularFigures: Bool, variable: Bool, weightMin: Int, weightMax: Int) {
        self.family = family
        self.directory = directory
        self.files = files
        self.scripts = scripts
        self.tabularFigures = tabularFigures
        self.variable = variable
        self.weightMin = weightMin
        self.weightMax = weightMax
    }

    /// The named weights the family draws, 100 to 900: every step of a variable font's range, a static family's
    /// files.
    public var weights: [ThemeFontWeight] {
        let numbers: [Int] = variable
            ? Array(stride(from: max(100, weightMin + (100 - weightMin % 100) % 100), through: min(900, weightMax), by: 100))
            : files.compactMap(\.weight).sorted()
        return ThemeFontWeight.allCases.filter { numbers.contains($0.numeric) }
    }

    /// The weight of `weights` nearest to `weight` (the lighter one on a tie); `weight` itself when it draws it.
    public func nearestWeight(_ weight: ThemeFontWeight) -> ThemeFontWeight {
        let available = weights
        guard !available.isEmpty, !available.contains(weight) else { return weight }
        return available.min { abs($0.numeric - weight.numeric) < abs($1.numeric - weight.numeric) } ?? weight
    }

    /// The scripts of `required` this family lacks (empty when it covers them all).
    public func missingScripts(_ required: Set<ThemeFontScript>) -> Set<ThemeFontScript> { required.subtracting(scripts) }

    /// Whether the family covers every script an app language needs.
    public func supports(language code: String) -> Bool { missingScripts(ThemeFontScript.required(forLanguage: code)).isEmpty }
}

/// Registers bundled families with CoreText, each once (a family takes a few milliseconds). The lock guards only the
/// bookkeeping: CoreText runs outside it, so a lookup of a family already registered never waits for another family's
/// files; a second caller of a family still in flight waits for that family alone.
final class BundledFontRegistry: @unchecked Sendable {
    struct Result {
        /// The name CoreText draws the family under; nil when no file of it registered.
        let name: String?
        let failed: [String]
    }

    private let condition = NSCondition()
    private var done: [String: Result] = [:]
    private var inFlight: Set<String> = []
    private var backgroundStarted = false

    /// True the first time only.
    func startBackgroundOnce() -> Bool {
        condition.lock()
        defer { condition.unlock() }
        if backgroundStarted { return false }
        backgroundStarted = true
        return true
    }

    func register(_ family: ThemeFontFamily) -> Result {
        let key = family.family
        condition.lock()
        while true {
            if let result = done[key] {
                condition.unlock()
                return result
            }
            guard inFlight.contains(key) else { break }
            condition.wait()
        }
        inFlight.insert(key)
        condition.unlock()
        let result = Self.registerFiles(of: family)
        condition.lock()
        done[key] = result
        inFlight.remove(key)
        condition.broadcast()
        condition.unlock()
        return result
    }

    private static func registerFiles(of family: ThemeFontFamily) -> Result {
        #if canImport(CoreText)
        guard let root = ThemeFonts.bundledFontsURL else { return Result(name: nil, failed: family.files.map(\.name)) }
        var name: String?
        var failed: [String] = []
        for file in family.files {
            let url = root.appendingPathComponent(family.directory, isDirectory: true)
                .appendingPathComponent(file.name, isDirectory: false) as CFURL
            var error: Unmanaged<CFError>?
            let registered = CTFontManagerRegisterFontsForURL(url, .process, &error)
            // Registered earlier in this process (another bundle loading the same file): drawable all the same.
            let already = error.map { CFErrorGetCode($0.takeRetainedValue()) == CTFontManagerError.alreadyRegistered.rawValue } ?? false
            guard registered || already else {
                failed.append("\(family.directory)/\(file.name)")
                continue
            }
            if name == nil {
                let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url) as? [CTFontDescriptor] ?? []
                name = descriptors.lazy
                    .compactMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String }
                    .first ?? family.family
            }
        }
        return Result(name: name, failed: failed)
        #else
        return Result(name: nil, failed: family.files.map(\.name))
        #endif
    }
}
