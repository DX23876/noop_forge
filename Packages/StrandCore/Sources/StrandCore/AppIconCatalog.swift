import Foundation

/// The app icons a person can choose from, once for both phones. The iPhone sets the alternate icon a choice names,
/// Android enables the launcher entry it names; the gallery on both draws this list in this order.
///
/// An id is stored by the phone (through the icon it has set), so it never changes. A new icon needs: a row here, its
/// name in `AppIconText`, the iPhone's `<appleIcon>.appiconset` with its entry in `project.yml` and
/// `icon-preview-<id>`, Android's launcher alias and mipmap. `Tools/test_app_icons.py` checks that none is missing.
///
/// Analysis migration required: no. Presentation only.
public enum AppIconCatalog {
    public struct Choice: Identifiable, Equatable, Sendable {
        public let id: String
        /// The name iOS knows the alternate icon by; nil is the app's own icon.
        public let appleIcon: String?
        /// The launcher entry (`activity-alias`) that carries the icon on Android.
        public let androidAlias: String

        /// The small picture in the iPhone's gallery.
        public var applePreview: String { "icon-preview-\(id)" }
    }

    /// The first is the one a new install has.
    public static let all: [Choice] = [
        Choice(id: "default", appleIcon: nil, androidAlias: "com.noop.IconDefault"),
        Choice(id: "forged", appleIcon: "AppIcon-Forged", androidAlias: "com.noop.IconForged"),
        Choice(id: "chrome", appleIcon: "AppIcon-Chrome", androidAlias: "com.noop.IconChrome"),
        Choice(id: "titanium", appleIcon: "AppIcon-Titanium", androidAlias: "com.noop.IconTitanium"),
        Choice(id: "lumen", appleIcon: "AppIcon-Lumen", androidAlias: "com.noop.IconLumen"),
        Choice(id: "copper", appleIcon: "AppIcon-Copper", androidAlias: "com.noop.IconCopper"),
        Choice(id: "black", appleIcon: "AppIcon-Black", androidAlias: "com.noop.IconBlack"),
        Choice(id: "navy", appleIcon: "AppIcon-Navy", androidAlias: "com.noop.IconNavy"),
    ]

    public static var standard: Choice { all[0] }

    /// The choice behind an id; an unknown one is the app's own icon.
    public static func choice(id: String) -> Choice { all.first { $0.id == id } ?? standard }

    /// The choice the iPhone shows now, from the alternate icon the system names.
    public static func choice(appleIcon: String?) -> Choice { all.first { $0.appleIcon == appleIcon } ?? standard }
}
