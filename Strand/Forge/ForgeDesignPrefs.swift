import Foundation
import StrandDesign
#if canImport(WidgetKit) && os(iOS)
import WidgetKit
#endif

/// The "New design (preview)" switch (2026-11 redesign). **On by default since 2026-11-18**, when the
/// owner decided the new design ships to everyone; `flipOnce` carries over the installs that had it off.
/// The switch stays, so anyone can go back. Read by the iOS shell to swap its tab roots and by
/// Settings › Lab for the toggle. A DEBUG launch argument turns it on for simulator checks without
/// touching the stored value.
///
/// Analysis migration required: no. This only selects which user interface is shown.
enum ForgeDesignPrefs {
    /// Today's own transparency until 2026-12-12, read only by `mergeTodaySurfaceOnce`: Today now follows Card
    /// transparency like every other page (owner 2026-12-12, one slider).
    static let todaySurfaceKey = "forge.today.surfacePercent"
    static let previewKey = "noop.forgeDesign.preview"
    static let defaultPreview = true

    /// Marks that `flipOnce` has run on this install. Its own key, not the switch: the switch cannot say
    /// whether an "off" was the old default or a decision, and the difference is the whole point.
    static let flippedKey = "noop.forgeDesign.flipped"

    /// Marks that `retireTheOldDesign` has run on this install.
    static let retiredKey = "noop.forgeDesign.retired"

    /// Turn the new design on for everyone, exactly once per install (owner, 2026-11-18).
    ///
    /// `defaultPreview` alone would not do it. `isEnabled` reads "the stored value, else the default", so
    /// flipping the default moves only those who never touched the switch; whoever had deliberately turned
    /// the preview OFF would keep the old design and report on a screen nobody else is looking at. So the
    /// stored value is cleared once, which hands everyone back to the (now true) default.
    ///
    /// The marker is what keeps this from being a trap: without it the clear would run at every launch and
    /// nobody could ever leave the new design again. With it, an "off" set AFTER the flip is a decision and
    /// survives every later release.
    /// One slider for every page (owner 2026-12-12). A wearer who moved only Today's own slider keeps that look:
    /// its value becomes Card transparency, once. Where Card transparency was set too it stands, as it now
    /// covers Today. Either way Today's own key goes.
    static func mergeTodaySurfaceOnce(_ defaults: UserDefaults = .standard) {
        guard let today = defaults.object(forKey: todaySurfaceKey) as? Int else { return }
        if defaults.object(forKey: CardAppearancePrefs.opacityKey) == nil {
            defaults.set(min(100, max(0, today)), forKey: CardAppearancePrefs.opacityKey)
        }
        defaults.removeObject(forKey: todaySurfaceKey)
    }

    static func flipOnce(_ defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: flippedKey) else { return }
        defaults.removeObject(forKey: previewKey)
        defaults.set(true, forKey: flippedKey)
    }

    /// Retire the old design: clear the switch once more, whatever it holds (owner, 2026-11-20).
    ///
    /// `flipOnce` on 2026-11-18 deliberately respected an "off" set AFTER it, because an off set then was
    /// a decision rather than the old default. The decision now is that there is no old design to choose:
    /// the switch is gone from Settings, the dashboard styles under it are macOS-only, and the three
    /// installs that had gone back would otherwise sit for ever on screens nobody maintains, reporting
    /// faults from them. The code stays where it is; only the way back is closed.
    ///
    /// Its own marker, for the same reason `flipOnce` has one: without it the clear would run at every
    /// launch, and the DEBUG launch override would be the only way to see anything else ever again.
    static func retireTheOldDesign(_ defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: retiredKey) else { return }
        defaults.removeObject(forKey: previewKey)
        defaults.set(true, forKey: retiredKey)
    }

    /// The day-cycle sky follows the colour profile until the person sets it: on under a theme that turns it on
    /// (`scene.daySky`, Colorful), off under the calm ones. Choosing a profile also writes the switch, and a person's
    /// own choice stays after that.
    static var skyDefaultInNewDesign: Bool { ThemeStore.current.theme.daySky }

    /// The stored colour profile, read before the first frame and after the wearer's own themes are registered. A
    /// stored id no theme is known by any more (an own theme whose file is gone) is replaced by the fallback's, so the
    /// tiles, the Settings row and the drawn theme name the same theme.
    static func applyStoredProfile(_ defaults: UserDefaults = .standard) {
        let key = NoopVisualStyle.ForgeColorProfile.storageKey
        if let stored = defaults.string(forKey: key), ThemeStore.theme(id: stored) == nil {
            // The fallback is chosen as the wearer would choose it, with the day sky it brings.
            defaults.set(ThemeCatalog.fallbackId, forKey: key)
            defaults.set(ThemeStore.resolve(ThemeCatalog.fallbackId).daySky, forKey: SceneBackgroundPrefs.enabledKey)
        }
        ThemeStore.select(defaults.string(forKey: key))
    }

    /// A theme's name for the wearer: the bundled ones translated (their names are catalogue keys), with "adjusted" after
    /// it once they were changed in place, any other as its file writes it.
    static func themeName(_ theme: Theme) -> String {
        let name = shippedName(theme)
        return ThemeStore.isAdjusted(theme.id) ? String(localized: "\(name), adjusted") : name
    }

    /// The name without the word for a changed one.
    static func shippedName(_ theme: Theme) -> String {
        switch theme.id {
        case "colorful": return String(localized: "Colorful")
        case "lumen": return String(localized: "Lumen")
        case "anvil": return String(localized: "Anvil")
        default: return theme.name
        }
    }

    /// `--new-design` in a DEBUG build turns the design on for simulator checks without writing the switch.
    static var launchOverride: Bool {
        #if DEBUG
        return CommandLine.arguments.contains("--new-design")
        #else
        return false
        #endif
    }

    /// True when the new design should be shown: the stored switch, or the DEBUG launch override.
    static func isEnabled(_ defaults: UserDefaults = .standard) -> Bool {
        launchOverride || (defaults.object(forKey: previewKey) as? Bool ?? defaultPreview)
    }

    /// Mirror the switch and the chosen theme into the shared app group, where the watch, the widgets and the Live
    /// Activity read them (they cannot see the app's own defaults). Called at launch and whenever the switch
    /// changes; from the first call on it also follows every later change of the stored theme, wherever a picker
    /// writes it. When either value moved, the widgets are drawn again, so they take the new theme at once.
    static func mirrorToAppGroup(_ defaults: UserDefaults = .standard) {
        _ = themeObserver
        guard let group = UserDefaults(suiteName: WatchScoreSnapshot.appGroupId) else { return }
        let design = isEnabled(defaults)
        let profileKey = NoopVisualStyle.ForgeColorProfile.storageKey
        let profile = defaults.string(forKey: profileKey)
        let changed = (group.object(forKey: WatchScoreSnapshot.forgeDesignKey) as? Bool) != design
            || group.string(forKey: profileKey) != profile
        guard changed else { return }
        group.set(design, forKey: WatchScoreSnapshot.forgeDesignKey)
        group.set(profile, forKey: profileKey)
        #if canImport(WidgetKit) && os(iOS)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    /// Mirrors again whenever the app's own defaults change, so a theme chosen in any picker reaches the widgets.
    /// A no-op when nothing the widgets read moved (`mirrorToAppGroup` compares first).
    private static let themeObserver: NSObjectProtocol = NotificationCenter.default.addObserver(
        forName: UserDefaults.didChangeNotification, object: UserDefaults.standard, queue: .main
    ) { _ in
        ForgeDesignPrefs.mirrorToAppGroup()
    }
}
