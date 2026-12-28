import SwiftUI
import os
#if canImport(UIKit) && !os(watchOS)
import UIKit
#endif

// MARK: - The theme store
//
// The selection is a theme id (a string, stored under `NoopVisualStyle.ForgeColorProfile.storageKey`), not a closed
// list: the bundled themes (`ThemeCatalog`) and any theme registered at runtime (an import, the editor's draft) are
// chosen the same way. The store resolves the selection once into an immutable `ResolvedTheme` and hands out that one
// reference until the selection, the skin or a registered theme changes; every token reads it with one lock and no
// copy of the theme.

/// The theme the app draws with, resolved once: the optional groups filled from their defaults, which font roles are
/// themed, and the colour objects the tokens hand out, built on first use. Immutable to its readers; the store
/// replaces the whole reference on a change, so a reader that fetches it once per operation sees one consistent theme.
public final class ResolvedTheme: @unchecked Sendable {
    public let theme: Theme
    public let resolvedWashes: ThemeWashes
    public let resolvedScene: ResolvedThemeScene
    public let resolvedChrome: ResolvedThemeChrome
    public let resolvedTabBar: ThemeTabBar
    /// The groups with their standard values where the theme leaves them out.
    public let controls: ThemeControls
    public let sectionLabel: ThemeSectionLabel
    public let typography: ThemeTypography
    public let charts: ThemeCharts
    public let sleepStages: ThemeSleepStages
    public let rating: ThemeRating
    public let header: ThemeHeader
    public let night: ThemeNight
    public let pulse: ThemePulse
    /// `pulse` as the six steps of the scale, mixed once; nil keeps the app's own.
    let pulseLevels: [Color]?
    public let burn: ThemeBurn
    public let age: ThemeAge
    public let intake: ThemeIntake
    public let trail: ThemeTrail
    public let background: ThemeBackdropKind
    /// One bit per `ThemeFonts.Role` (`Role.bit`) the theme leaves as the code drew it before themes.
    private let defaultRoles: UInt16

    private let lock = OSAllocatedUnfairLock()
    #if canImport(UIKit) && !os(watchOS)
    private var uiColors: [KeyPath<ThemeColors, ThemeColorPair>: UIColor] = [:]
    #endif
    private var fallbacks: [FallbackKey: ThemeFontFamily?] = [:]

    private struct FallbackKey: Hashable {
        let family: String
        let language: String
    }

    public init(_ theme: Theme) {
        self.theme = theme
        id = theme.id
        scheme = theme.scheme
        colors = theme.colors
        fonts = theme.fonts
        radii = theme.radii
        spacing = theme.spacing
        card = theme.card
        ring = theme.ring
        palette = theme.palette
        pageGlow = theme.pageGlow
        resolvedWashes = theme.resolvedWashes
        resolvedScene = theme.resolvedScene
        resolvedChrome = theme.resolvedChrome
        resolvedTabBar = theme.resolvedTabBar
        controls = theme.controls ?? .standard
        sectionLabel = theme.sectionLabel ?? .standard
        typography = theme.typography ?? .standard
        charts = theme.charts ?? .standard
        sleepStages = theme.sleepStages ?? .standard
        rating = theme.rating ?? ThemeDefaults.rating
        header = theme.header ?? .standard
        night = theme.night ?? .standard
        pulse = theme.pulse ?? .standard
        pulseLevels = theme.pulse?.levels.map { $0.map(\.color) }
        burn = theme.burn ?? .standard
        age = theme.age ?? .standard
        intake = theme.intake ?? .standard
        trail = theme.trail ?? .standard
        background = ThemeBackdropKind(theme.background)
        defaultRoles = ThemeFonts.Role.allCases.reduce(0) { bits, role in
            ThemeFonts.role(role, in: theme.fonts) == ThemeFonts.defaultRole(role) ? bits | role.bit : bits
        }
    }

    // The theme's own parts as stored `let`s of a final class, so a reader in any module reaches one field
    // (`ThemeStore.current.radii.card`) without copying the theme or the group around it.
    public let id: String
    public let scheme: ThemeScheme
    public let colors: ThemeColors
    public let fonts: ThemeFontSet
    public let radii: ThemeRadii
    public let spacing: ThemeSpacing
    public let card: ThemeCardStyle
    public let ring: ThemeRingStyle
    public let palette: ThemePalette?
    public let pageGlow: ThemePageGlow?

    /// Whether the theme leaves `role` as the code drew it before themes.
    public func isDefault(_ role: ThemeFonts.Role) -> Bool {
        defaultRoles & role.bit != 0
    }

    /// The bundled fallback a role's `family` draws in for `language` (`ThemeFonts.scriptFallback`), worked out once
    /// per family and language.
    func scriptFallback(for family: String, language: String) -> ThemeFontFamily? {
        guard let names = theme.scriptFallbacks, !names.isEmpty else { return nil }
        let key = FallbackKey(family: family, language: language)
        if let hit = lock.withLockUnchecked({ fallbacks[key] }) { return hit }
        let found = ThemeFonts.scriptFallback(for: family, fallbacks: names, language: language)
        lock.withLockUnchecked { fallbacks[key] = .some(found) }
        return found
    }

    #if canImport(UIKit) && !os(watchOS)
    /// One colour of this theme as a dynamic `UIColor`, built once.
    public func uiColor(_ key: KeyPath<ThemeColors, ThemeColorPair>) -> UIColor {
        if let hit = lock.withLockUnchecked({ uiColors[key] }) { return hit }
        let pair = colors[keyPath: key]
        let built = UIColor(Color(light: pair.light, dark: pair.dark))
        lock.withLockUnchecked { uiColors[key] = built }
        return built
    }
    #endif
}

/// The way in to the themes: lookup by id with the fallback, runtime registration, the selection, and the theme the
/// app draws with now. Safe from any thread.
public enum ThemeStore {
    /// Posted (on the thread that made the change) after the selection, the skin or a registered theme changed what
    /// the app draws.
    public static let didChange = Notification.Name("noop.themeStore.didChange")

    /// Every theme in picker order: the bundled ones (`ThemeCatalog.all`), then the registered ones in the order they
    /// were first registered.
    public static var all: [Theme] {
        let registered = state.withLockUnchecked { s in s.registeredOrder.compactMap { s.registered[$0] } }
        return ThemeCatalog.all.map { theme(id: $0.id) ?? $0 } + registered
    }

    /// The theme of `id`, bundled (as the wearer adjusted it) or registered; nil for any other id.
    public static func theme(id: String) -> Theme? {
        state.withLockUnchecked { $0.adjusted[id] ?? $0.registered[id] } ?? bundledById[id]
    }

    /// The bundled theme of `id` as it ships, whatever the wearer changed on it.
    public static func shipped(_ id: String) -> Theme? { bundledById[id] }

    /// Whether the wearer changed the bundled theme `id` in place (`adjust`).
    public static func isAdjusted(_ id: String) -> Bool { state.withLockUnchecked { $0.adjusted[id] != nil } }

    /// Draws the bundled theme of this id as the wearer changed it, until `reset`. False for any other id.
    @discardableResult
    public static func adjust(_ theme: Theme) -> Bool {
        guard isBundled(theme.id) else { return false }
        setAdjusted(theme.clamped(), id: theme.id)
        return true
    }

    /// Puts the bundled theme `id` back to the one that ships; it stays chosen if it was.
    public static func reset(_ id: String) {
        guard isAdjusted(id) else { return }
        setAdjusted(nil, id: id)
    }

    private static func setAdjusted(_ theme: Theme?, id: String) {
        update { s in
            s.adjusted[id] = theme
            guard s.selectedId == id else { return false }
            s.revision += 1
            return s.rebuild()
        }
    }

    /// Whether `id` is a theme that ships with the app (such an id cannot be registered).
    public static func isBundled(_ id: String) -> Bool { bundledById[id] != nil }

    /// The stored id's theme; a missing or unknown id is the fallback (Colorful).
    public static func resolve(_ raw: String?) -> Theme {
        raw.flatMap(theme(id:)) ?? fallback
    }

    public static var fallback: Theme { bundledById[ThemeCatalog.fallbackId] ?? ThemeCatalog.colorful }

    /// The theme the new design draws with, as one reference: fetch it once per operation and read its parts.
    public static var current: ResolvedTheme { state.withLockUnchecked { $0.current } }

    /// The theme the new design draws with, as a value. Prefer `current` where it is read per draw.
    public static var active: Theme { current.theme }

    /// The chosen id: always a theme the store knows (an unknown id is never chosen, `select`).
    public static var selectedId: String { state.withLockUnchecked { $0.selectedId } }

    /// Counts the times the selected theme's own content changed under the same id (a registered theme replaced or
    /// removed while it was chosen). A change of selection does not count: views that watch the stored id already
    /// redraw for that. A root view keys its redraw on this beside the id, so re-saving the chosen theme redraws too.
    public static var revision: Int { state.withLockUnchecked { $0.revision } }

    /// Chooses the theme of `id`. Nil or an id no theme is known by chooses the fallback, so the choice always names a
    /// theme that exists: register a wearer's own themes before their stored id is chosen.
    public static func select(_ id: String?) {
        update { s in
            let id = id.flatMap { s.knows($0) ? $0 : nil } ?? ThemeCatalog.fallbackId
            guard s.selectedId != id else { return false }
            s.selectedId = id
            return s.rebuildIfNeeded()
        }
    }

    /// Which chrome the shared tokens resolve to (`NoopVisualStyle.skin`).
    static var skin: NoopVisualStyle.ChromeSkin {
        get { state.withLockUnchecked { $0.skin } }
        set {
            update { s in
                guard s.skin != newValue else { return false }
                s.skin = newValue
                return true
            }
        }
    }

    /// Adds a theme that does not ship with the app (an import, an editor draft), clamped into `ThemeLimits`, or
    /// replaces the one registered earlier under its id. Refused (false) for a bundled id and for an id outside the
    /// schema's pattern (lower case letters, digits and `-`, 2 to 32 long, starting with a letter). When the theme is
    /// the selected one, the app draws it at once.
    @discardableResult
    public static func register(_ theme: Theme) -> Bool {
        guard !isBundled(theme.id), isValidId(theme.id) else { return false }
        let clamped = theme.clamped()
        update { s in
            if s.registered[clamped.id] == nil { s.registeredOrder.append(clamped.id) }
            s.registered[clamped.id] = clamped
            guard s.selectedId == clamped.id else { return false }
            s.revision += 1
            return s.rebuild()
        }
        return true
    }

    /// Removes a registered theme; a bundled one stays. When it was selected, the fallback is chosen in its place
    /// (counted in `revision`, so a root view keyed on the stored id redraws too).
    @discardableResult
    public static func unregister(id: String) -> Bool {
        var removed = false
        update { s in
            guard s.registered.removeValue(forKey: id) != nil else { return false }
            s.registeredOrder.removeAll { $0 == id }
            removed = true
            guard s.selectedId == id else { return false }
            s.selectedId = ThemeCatalog.fallbackId
            s.revision += 1
            return s.rebuild()
        }
        return removed
    }

    /// Runs `draw` with `theme` as the theme drawn now and the new design's chrome, then puts back what was there:
    /// the theme editor's preview renders the app's own views of a draft into a picture this way (`ImageRenderer`,
    /// which evaluates and draws synchronously inside `draw`). The selection, `revision` and the system controls are
    /// left alone and `didChange` is not posted, so nothing outside the picture redraws. Main thread only, and only for
    /// a synchronous render: a view drawn after `draw` returns sees the selected theme again. A theme registered or
    /// selected meanwhile keeps its new reference.
    @MainActor
    public static func drawingPreview<T>(of theme: Theme, _ draw: () -> T) -> T {
        let preview = ResolvedTheme(theme.clamped())
        let saved = state.withLockUnchecked { s -> (theme: ResolvedTheme, skin: NoopVisualStyle.ChromeSkin) in
            let saved = (theme: s.current, skin: s.skin)
            s.current = preview
            s.skin = .forge
            return saved
        }
        defer {
            state.withLockUnchecked { s in
                if s.current === preview { s.current = saved.theme }
                s.skin = saved.skin
            }
        }
        return draw()
    }

    /// Whether `id` follows the schema's pattern for a theme id.
    public static func isValidId(_ id: String) -> Bool {
        let scalars = Array(id.unicodeScalars)
        guard (2...32).contains(scalars.count), let first = scalars.first, ("a"..."z").contains(first) else { return false }
        return scalars.allSatisfy { ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "-" }
    }

    // MARK: State

    private static let bundledById: [String: Theme] =
        Dictionary(ThemeCatalog.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    struct State {
        var selectedId: String = ThemeCatalog.fallbackId
        var skin: NoopVisualStyle.ChromeSkin = .standard
        var registered: [String: Theme] = [:]
        var registeredOrder: [String] = []
        /// The bundled themes the wearer changed in place, by id.
        var adjusted: [String: Theme] = [:]
        var current: ResolvedTheme = ResolvedTheme(ThemeStore.fallback)
        var revision = 0

        /// Whether `id` is a bundled or a registered theme.
        func knows(_ id: String) -> Bool { ThemeStore.bundledById[id] != nil || registered[id] != nil }

        /// The theme the selection names now.
        var selectedTheme: Theme { adjusted[selectedId] ?? ThemeStore.bundledById[selectedId] ?? registered[selectedId] ?? ThemeStore.fallback }

        /// A new reference when the selection now resolves to another theme; true when it did.
        mutating func rebuildIfNeeded() -> Bool {
            let theme = selectedTheme
            guard theme != current.theme else { return false }
            current = ResolvedTheme(theme)
            return true
        }

        /// A new reference for the selected theme, whatever it was before (a registered theme was replaced).
        mutating func rebuild() -> Bool {
            current = ResolvedTheme(selectedTheme)
            return true
        }
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())

    /// Applies `change` under the lock; when it reports a change of what the app draws, the system controls are
    /// dressed again (`ThemeControlChrome`) and `didChange` is posted, both outside the lock.
    private static func update(_ change: (inout State) -> Bool) {
        let changed = state.withLockUnchecked { change(&$0) }
        guard changed else { return }
        ThemeControlChrome.applyOnMain()
        NotificationCenter.default.post(name: didChange, object: nil)
    }
}
