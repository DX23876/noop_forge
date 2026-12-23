import SwiftUI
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
/// or an installed one. A family that resolves to neither falls back to the system face of the role's default
/// design, so a theme never draws in a missing font.
public enum ThemeFonts {
    public static let systemFamily = "system"
    public static let systemRoundedFamily = "system-rounded"
    public static let systemSerifFamily = "system-serif"

    /// The roles a theme can set, by name, for code that addresses one generically (an editor, a preview).
    public enum Role: String, CaseIterable, Sendable {
        case figure, title, section, headline, body, label, caption, editorial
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
    /// installed.
    public static func resolvedFamily(_ family: String) -> String? {
        guard !isSystem(family) else { return nil }
        let key = familyKey(family)
        if let bundled = bundledByKey[key] { return registry.register(bundled).name }
        return installedFamilies[key]
    }

    static func isSystem(_ family: String) -> Bool {
        family == systemFamily || family == systemRoundedFamily || family == systemSerifFamily
    }

    static func familyKey(_ family: String) -> String {
        family.filter { !$0.isWhitespace }.lowercased()
    }

    /// The bundled families, in the manifest's order: name, scripts, tabular figures, variable axis and weights,
    /// for a picker that marks what each font lacks.
    public static var catalog: [ThemeFontFamily] { BundledFontCatalog.families }

    /// The bundled family a theme names (case and spaces ignored), nil for a system face or an unknown name.
    public static func bundledFamily(_ family: String) -> ThemeFontFamily? { bundledByKey[familyKey(family)] }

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

    /// Whether the active theme leaves this role as the code drew it before themes.
    public static func isDefault(_ role: Role, theme: Theme = ThemeStore.active) -> Bool {
        self.role(role, in: theme.fonts) == defaultRole(role)
    }

    /// The tracking the active theme gives a role, in points (zero for every bundled role but a themed one).
    public static func tracking(_ role: Role, theme: Theme = ThemeStore.active) -> CGFloat {
        CGFloat(self.role(role, in: theme.fonts).tracking)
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
                            theme: Theme = ThemeStore.active, language: String = ThemeFonts.uiLanguage) -> Font {
        let r = self.role(role, in: theme.fonts)
        guard r != defaultRole(role) else {
            return .system(style, design: defaultDesign, weight: defaultWeight)
        }
        let drawn = choice(role, weight: themedWeight ?? r.weight, theme: theme, language: language)
        if let family = resolvedFamily(drawn.family) {
            return Font.custom(family, size: baseSize(style), relativeTo: style).weight(drawn.weight.fontWeight)
        }
        return .system(style, design: design(for: r.family, fallback: fallbackDesign(role)), weight: drawn.weight.fontWeight)
    }

    /// The role a text drawn at `style`, `weight` and `design` belongs to, so a literal `.system(style, design:,
    /// weight:)` can become a themed font by rule rather than by a name per combination
    /// (`docs/fork/design/THEME_TOKEN_MAP.md`): rounded text is a title from `.title3` up and a figure below it;
    /// other text is a section from `.title3` up, the headline at `.headline`, a label when semibold or heavier, and
    /// body or caption text (by size) otherwise. A nil weight is the style's own.
    public static func role(style: Font.TextStyle, weight: Font.Weight?, design: Font.Design) -> Role {
        let large: Set<Font.TextStyle> = [.largeTitle, .title, .title2, .title3]
        let small: Set<Font.TextStyle> = [.footnote, .caption, .caption2]
        if design == .rounded { return large.contains(style) ? .title : .figure }
        if design == .serif { return .editorial }
        if large.contains(style) { return .section }
        if style == .headline { return .headline }
        let strong: Set<Font.Weight> = [.semibold, .bold, .heavy, .black]
        if let weight, strong.contains(weight) { return .label }
        return small.contains(style) ? .caption : .body
    }

    /// A text style's font by `role(style:weight:design:)`: exactly `.system(style, design:, weight:)` while the theme
    /// leaves that role at its default. A themed figure takes the figure weight for the style's size
    /// (`figureWeight(size:)`), as `ForgeFont.figure` does.
    public static func text(_ style: Font.TextStyle, weight: Font.Weight? = nil, design: Font.Design = .default,
                            theme: Theme = ThemeStore.active, language: String = ThemeFonts.uiLanguage) -> Font {
        let role = self.role(style: style, weight: weight, design: design)
        let themed: ThemeFontWeight? = role == .figure ? figureWeight(size: baseSize(style), theme: theme) : nil
        return font(role, style: style, defaultWeight: weight, defaultDesign: design, themedWeight: themed, theme: theme,
                    language: language)
    }

    /// A text at a fixed point size (no Dynamic Type): exactly `.system(size:weight:design:)` while the theme leaves
    /// its role at the default; a themed role takes its family at the call site's weight. Rounded text at a fixed
    /// size is a figure; other text takes the rule above with the size's nearest style.
    public static func fixed(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default,
                             theme: Theme = ThemeStore.active, language: String = ThemeFonts.uiLanguage) -> Font {
        let style: Font.TextStyle = size >= 20 ? .title3 : size >= 16 ? .body : size >= 13 ? .subheadline : .caption
        let role: Role = design == .rounded ? .figure : self.role(style: style, weight: weight, design: design)
        // A themed figure takes the theme's figure weight for its size, as `ForgeFont.figure` does; the default
        // figure keeps the call site's weight.
        let themedFigure = role == .figure && !isDefault(.figure, theme: theme)
        let drawn = themedFigure ? figureWeight(size: size, theme: theme).fontWeight : weight
        return font(role, size: size, weight: drawn, defaultDesign: design, theme: theme, language: language)
    }

    /// A role at a fixed point size (already scaled by the caller), with the weight the call site asks for. A themed
    /// role's family follows `choice(_:weight:theme:language:)`.
    public static func font(_ role: Role, size: CGFloat, weight: Font.Weight,
                            defaultDesign: Font.Design = .default, theme: Theme = ThemeStore.active,
                            language: String = ThemeFonts.uiLanguage) -> Font {
        let r = self.role(role, in: theme.fonts)
        let isDefault = r == defaultRole(role)
        var family = isDefault ? defaultRole(role).family : r.family
        var drawnWeight = weight
        if !isDefault, let fallback = scriptFallback(for: r.family, theme: theme, language: language) {
            family = fallback.family
            if let named = ThemeFontWeight.named(weight) { drawnWeight = fallback.nearestWeight(named).fontWeight }
        }
        if let resolved = resolvedFamily(family) {
            return Font.custom(resolved, fixedSize: size).weight(drawnWeight)
        }
        let design = isDefault ? defaultDesign : self.design(for: r.family, fallback: fallbackDesign(role))
        return .system(size: size, weight: drawnWeight, design: design)
    }

    /// The family and weight a themed role draws in for an app language: its own, unless the language needs a
    /// script its bundled family lacks and the theme names a bundled fallback that covers it
    /// (`Theme.scriptFallbacks`); then the fallback at the same weight, moved to the nearest weight it has. A system
    /// face, an installed family and a role at its default keep their own family. Android resolves the same rule
    /// (`themeFontChoice` in ForgeTheme.kt).
    public static func choice(_ role: Role, weight: ThemeFontWeight? = nil, theme: Theme = ThemeStore.active,
                              language: String = ThemeFonts.uiLanguage) -> ThemeFontChoice {
        let r = self.role(role, in: theme.fonts)
        let w = weight ?? r.weight
        guard r != defaultRole(role), let fallback = scriptFallback(for: r.family, theme: theme, language: language) else {
            return ThemeFontChoice(family: r.family, weight: w)
        }
        return ThemeFontChoice(family: fallback.family, weight: fallback.nearestWeight(w))
    }

    /// The theme's bundled fallback for the first script (in `ThemeFontScript` order) that `language` needs and the
    /// bundled `family` lacks; nil when the family covers the language, is not bundled, or the theme has no fallback
    /// that is bundled and covers that script.
    static func scriptFallback(for family: String, theme: Theme, language: String) -> ThemeFontFamily? {
        guard let fallbacks = theme.scriptFallbacks, !fallbacks.isEmpty, let own = bundledFamily(family) else { return nil }
        let missing = own.missingScripts(ThemeFontScript.required(forLanguage: language))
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
    public static func figureWeight(size: CGFloat, theme: Theme = ThemeStore.active) -> ThemeFontWeight {
        // `ThemeTypography.figureWeightStep` names per size step (1 for every theme before it, 0 keeps one weight).
        let w = theme.fonts.figure.weight
        let step = (theme.typography ?? .standard).figureWeightStep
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

    /// The scripts an app language needs, by its language code ("pl", "ru", "pt-BR"): Latin always, the extended
    /// Latin letters for the languages that use them, Cyrillic, Greek or Vietnamese where the language is written so.
    public static func required(forLanguage code: String) -> Set<ThemeFontScript> {
        let language = code.lowercased().split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? ""
        switch language {
        case "ru", "uk", "be", "bg", "sr", "mk", "kk", "ky", "mn", "tg": return [.latin, .cyrillic]
        case "el": return [.latin, .greek]
        case "vi": return [.latin, .vietnamese]
        case "pl", "cs", "sk", "sl", "hr", "bs", "hu", "ro", "tr", "lv", "lt", "et", "mt", "eo", "cy", "az":
            return [.latin, .latinExtended]
        default: return [.latin]
        }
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

/// Registers bundled families with CoreText, each once, under one lock (a family takes a few milliseconds).
final class BundledFontRegistry: @unchecked Sendable {
    struct Result {
        /// The name CoreText draws the family under; nil when no file of it registered.
        let name: String?
        let failed: [String]
    }

    private let lock = NSLock()
    private var done: [String: Result] = [:]
    private var backgroundStarted = false

    /// True the first time only.
    func startBackgroundOnce() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if backgroundStarted { return false }
        backgroundStarted = true
        return true
    }

    func register(_ family: ThemeFontFamily) -> Result {
        lock.lock()
        defer { lock.unlock() }
        if let result = done[family.family] { return result }
        let result = Self.registerFiles(of: family)
        done[family.family] = result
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
