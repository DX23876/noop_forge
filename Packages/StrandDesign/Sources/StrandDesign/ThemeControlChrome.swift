import SwiftUI
#if canImport(UIKit) && !os(watchOS)
import UIKit
#endif

/// The system controls SwiftUI draws through UIKit (a segmented `Picker`) take their chosen colour from the appearance
/// proxy, not from `.tint`. A theme with filled controls (`ThemeButtonFill.filledPill`) fills the chosen segment with its
/// accent and writes its label in `onAccent`; every other theme, and the shipped design, leaves the proxy unset, so the
/// system's grey segment stays exactly as before. Applied with the profile (`noopForgeProfile`), which rebuilds the tree,
/// so every control made after it takes the new colours.
public enum ThemeControlChrome {
    public static func apply() {
        #if canImport(UIKit) && !os(watchOS)
        let proxy = UISegmentedControl.appearance()
        guard ThemeControls.active.buttons == .filledPill else {
            proxy.selectedSegmentTintColor = nil
            proxy.setTitleTextAttributes(nil, for: .selected)
            return
        }
        proxy.selectedSegmentTintColor = UIColor(StrandPalette.forgeAccent)
        proxy.setTitleTextAttributes([.foregroundColor: UIColor(StrandPalette.forgeOnAccent)], for: .selected)
        #endif
    }
}
