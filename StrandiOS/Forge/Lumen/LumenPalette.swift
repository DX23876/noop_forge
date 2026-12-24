#if os(iOS)
import SwiftUI
import StrandDesign

/// The Lumen widget set's own colours: the one place its literal colours live.
///
/// Text, surfaces, the accent and the Charge, Effort and Rest colours come from the theme engine (`ForgeColor`). What
/// stays literal is the set's drawing: each tile's gradient icon, the three stress steps, the heart-rate zones, the
/// day curve's warm-to-cool line and the breathing orb's glass. They are part of the widgets' look, not of a theme,
/// so a theme does not restyle them, and they appear only while a theme offering the set is chosen.
///
/// Copied with attribution (ATTRIBUTION.md, "NOOP Forge: work adopted from other people").
enum LumenPalette {
    /// A gradient icon's top and bottom colour.
    struct Tint {
        let top: Color
        let bottom: Color
    }

    private static func tint(_ top: String, _ bottom: String) -> Tint { Tint(top: Color(hex: top), bottom: Color(hex: bottom)) } // theme-ok: the set's own drawing colour

    // MARK: Tile icons

    static let heart = tint("FF8A98", "D93A55")
    static let effort = tint("A8F0F2", "1FA6B8")
    static let steps = tint("D4F27A", "7AA81E")
    static let calories = tint("FFB56E", "E0622A")
    static let stress = tint("7FE6D6", "1F9C8F")
    static let bedtime = tint("B7C0FF", "5B52E0")
    static let debt = tint("D2B3FF", "7B4FD6")
    static let workout = tint("8FE39B", "2F9A47")
    static let weight = tint("8FDCEB", "2A8FB0")
    static let cycle = tint("FFA3CC", "D2468C")
    static let breathe = tint("9BE7FF", "1E9BD7")
    static let charge = tint("A6F0B8", "2FA85A")
    static let sleep = tint("A9C8F5", "3F78C9")
    static let food = tint("9FF0C4", "23A866")
    static let foodOver = tint("FFD08A", "D98A1E")
    static let rhythm = tint("FFC9A8", "D9743A")

    /// The three stress steps as a tile icon: low, medium, high.
    static let stressSteps = [tint("8FC2FF", "2F6FD6"), tint("8FE8B8", "2E9E6A"), tint("FFC48A", "D9781A")]

    // MARK: Stress steps on cards

    static let stressLow = Color(hex: "5B9BE0") // theme-ok: the set's own drawing colour
    static let stressMedium = Color(hex: "5FCF9A") // theme-ok: the set's own drawing colour
    static let stressHigh = Color(hex: "F2A65C") // theme-ok: the set's own drawing colour

    // MARK: Ink beyond the theme's three text tones

    /// The set's quiet grey for labels and axis words.
    static let faint = Color(hex: "7F8A85") // theme-ok: the set's own drawing colour
    /// A chevron that sits back from the text.
    static let chevronDim = Color(hex: "57605C") // theme-ok: the set's own drawing colour
    /// A softer ink for a one-line card.
    static let inkSoft = Color(hex: "C6CEC9") // theme-ok: the set's own drawing colour
    /// Running copy under a title.
    static let copy = Color(hex: "ABB3AE") // theme-ok: the set's own drawing colour
    /// A muted grey for a reading that is not live.
    static let muted = Color(hex: "6C7570") // theme-ok: the set's own drawing colour
    /// The lighter night tone, for a moon over the sleep band.
    static let nightLight = Color(hex: "9AA7E0") // theme-ok: the set's own drawing colour
    /// The light blue of active energy and the orb's highlight.
    static let blueLight = Color(hex: "9FE2FB") // theme-ok: the set's own drawing colour
    /// The heart card's live dot.
    static let red = Color(hex: "F0605D") // theme-ok: the set's own drawing colour
    /// Pure white for gloss, strokes and the tile glyph: the same under every theme the set is drawn in.
    static let white = Color.white // theme-ok: gloss and glyph white, the set's own drawing
    /// The shadow under a tile glyph.
    static let black = Color.black // theme-ok: glyph shadow, the set's own drawing

    // MARK: Heart-rate zones (below zone 1, then zones 1 to 5)

    static let zones = [Color(hex: "7C8C96"), Color(hex: "4FB8E8"), Color(hex: "6FCFB4"), Color(hex: "D2F04A"), // theme-ok: the set's own drawing colour
                        Color(hex: "F2B45C"), Color(hex: "EF7A5A")] // theme-ok: the set's own drawing colour

    // MARK: The day curve

    static let dayLine = [Color(hex: "F29A5C"), Color(hex: "C8B27A"), Color(hex: "6FCFB4"), Color(hex: "5FB8A8")] // theme-ok: the set's own drawing colour
    static let dayArea = Color(hex: "6FCFB4") // theme-ok: the set's own drawing colour

    // MARK: The breathing orb

    static let orbBall = [Color(hex: "9FE2FB"), Color(hex: "2FB2F0"), Color(hex: "0A5F92")] // theme-ok: the set's own drawing colour
    static let orbShadow = Color(hex: "0B6FA8") // theme-ok: the set's own drawing colour
    static let orbDeep = Color(hex: "042A42") // theme-ok: the set's own drawing colour
    static let orbLabel = Color(hex: "F6FDFF") // theme-ok: the set's own drawing colour
}
#endif
