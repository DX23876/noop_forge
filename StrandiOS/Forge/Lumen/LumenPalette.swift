#if os(iOS)
import SwiftUI
import StrandDesign

/// The Lumen widget set's own colours: the one place its literal colours live.
///
/// Text, surfaces, the accent and the Charge, Effort and Rest colours come from the theme engine (`ForgeColor`). What
/// stays literal is the set's drawing: each measure's colour, the three stress steps, the heart-rate zones, the
/// day curve's warm-to-cool line and the breathing orb's glass. They are part of the widgets' look, not of a theme,
/// so a theme does not restyle them, and they appear only while a theme offering the set is chosen.
///
/// Copied with attribution (ATTRIBUTION.md, "NOOP Forge: work adopted from other people").
enum LumenPalette {
    private static func tint(_ hex: String) -> Color { Color(hex: hex) } // theme-ok: the set's own drawing colour

    // MARK: Measures (a tile's symbol, its ring and a figure that asks for something)

    static let heart = tint("FF8A98")
    static let effort = tint("A8F0F2")
    static let steps = tint("D4F27A")
    static let calories = tint("FFB56E")
    static let stress = tint("7FE6D6")
    static let bedtime = tint("B7C0FF")
    static let debt = tint("D2B3FF")
    static let workout = tint("8FE39B")
    static let weight = tint("8FDCEB")
    static let cycle = tint("FFA3CC")
    static let breathe = tint("9BE7FF")
    static let charge = tint("A6F0B8")
    static let sleep = tint("A9C8F5")
    static let food = tint("9FF0C4")
    static let foodOver = tint("FFD08A")
    static let rhythm = tint("FFC9A8")

    /// The three stress steps on a tile: low, medium, high.
    static let stressSteps = [tint("8FC2FF"), tint("8FE8B8"), tint("FFC48A")]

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
    /// Pure white for strokes and the orb's glass: the same under every theme the set is drawn in.
    static let white = Color.white // theme-ok: strokes and glass, the set's own drawing
    /// The opaque stop of the orb's rim mask.
    static let black = Color.black // theme-ok: a mask stop, never seen as a colour

    // MARK: Heart-rate zones (below zone 1, then zones 1 to 5)

    static let zones = [Color(hex: "7C8C96"), Color(hex: "4FB8E8"), Color(hex: "6FCFB4"), Color(hex: "D2F04A"), // theme-ok: the set's own drawing colour
                        Color(hex: "F2B45C"), Color(hex: "EF7A5A")] // theme-ok: the set's own drawing colour

    // MARK: The day curve

    static let dayLine = [Color(hex: "F29A5C"), Color(hex: "C8B27A"), Color(hex: "6FCFB4"), Color(hex: "5FB8A8")] // theme-ok: the set's own drawing colour
    static let dayArea = Color(hex: "6FCFB4") // theme-ok: the set's own drawing colour

    // MARK: The breathing orb

    static let orbBall = [Color(hex: "9FE2FB"), Color(hex: "2FB2F0"), Color(hex: "0A5F92")] // theme-ok: the set's own drawing colour
    static let orbDeep = Color(hex: "042A42") // theme-ok: the set's own drawing colour
    static let orbLabel = Color(hex: "F6FDFF") // theme-ok: the set's own drawing colour
}
#endif
