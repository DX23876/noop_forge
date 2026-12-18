import SwiftUI

// MARK: - Menu symbol colours by position (owner decision 2026-12-18)
//
// Every menu row (Settings pages and hubs, the You page, the "More about" lists, the log sheet, About,
// Notifications, Help, the journal's lists) draws its symbol plain, without a tile or disc, in one colour
// from this fixed sequence, chosen by the row's position on the page. The count runs across the groups of
// one page, so a page with up to ten coloured rows never repeats a colour. Rows whose colour carries a
// meaning (destructive red, a score colour, a status) keep their own colour and do not advance the count.
// Android mirrors the order in `ForgeMenuHues.kt`; `Tools/test_menu_hues_parity.py` pins the two.

/// The position sequence for menu row symbols.
public enum MenuHues {
    /// The ten hues in page order; index 10 starts again at blue.
    public static let order: [AppleInspiredColorRole] = [
        .blue, .orange, .green, .pink, .indigo, .teal, .red, .purple, .brown, .mint,
    ]

    /// The role for a row at `index` (0-based) on its page. Wraps past the end; a negative index clamps to 0.
    public static func role(at index: Int) -> AppleInspiredColorRole {
        order[max(0, index) % order.count]
    }

    /// The colour for a row at `index` (0-based) on its page.
    public static func color(at index: Int) -> Color {
        role(at: index).color
    }

    /// The colour for a row at `index` honouring the "App icon colours" switch: off draws every menu
    /// symbol in the secondary text colour.
    public static func color(at index: Int, enabled: Bool) -> Color {
        enabled ? color(at: index) : StrandPalette.textSecondary
    }
}
