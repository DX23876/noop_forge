import SwiftUI

/// The parts of a day's energy (`Themes/SCHEMA.md`, `burn`).
public struct ThemeBurn: Hashable, Codable, Sendable {
    public let resting, everyday, active, movement, training: ThemeColorPair?

    public init(resting: ThemeColorPair? = nil,
                everyday: ThemeColorPair? = nil,
                active: ThemeColorPair? = nil,
                movement: ThemeColorPair? = nil,
                training: ThemeColorPair? = nil) {
        self.resting = resting
        self.everyday = everyday
        self.active = active
        self.movement = movement
        self.training = training
    }

    public static let standard = ThemeBurn()

    /// The active theme's colour for one part; nil keeps the app's own.
    static func activeColor(_ part: KeyPath<ThemeBurn, ThemeColorPair?>) -> Color? {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.burn[keyPath: part]?.color : nil
    }
}

/// Body age: a little younger, much younger, older (`Themes/SCHEMA.md`, `age`).
public struct ThemeAge: Hashable, Codable, Sendable {
    public let young, youngDeep, old: ThemeColorPair?

    public init(young: ThemeColorPair? = nil,
                youngDeep: ThemeColorPair? = nil,
                old: ThemeColorPair? = nil) {
        self.young = young
        self.youngDeep = youngDeep
        self.old = old
    }

    public static let standard = ThemeAge()

    /// The active theme's colour for one part; nil keeps the app's own.
    static func activeColor(_ part: KeyPath<ThemeAge, ThemeColorPair?>) -> Color? {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.age[keyPath: part]?.color : nil
    }
}
