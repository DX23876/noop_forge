#if os(iOS)
import SwiftUI
import StrandDesign

/// The Today set's own colours: the one place its literal colours live, once for Lumen and once for Forge.
///
/// Text, surfaces, the accent and the Charge, Effort and Rest colours come from the theme engine (`ForgeColor`). What
/// stays literal is the set's drawing: each measure's colour, the three stress steps, the heart-rate zones, the
/// day curve's line and the breathing orb's glass. A theme picks one of the two by the set it names
/// (`Theme.widgetSet`): Lumen's colours are made for its dark canvas alone, Forge's glow from steel over amber to orange
/// and carry a darker tone for the light appearance. Android has the same values (`LumenPalette.kt`).
///
/// Lumen's are copied with attribution (ATTRIBUTION.md, "NOOP Forge: work adopted from other people").
@dynamicMemberLookup
enum LumenPalette {
    /// The colours of the set the chosen theme names: `LumenPalette.heart`.
    static subscript<Value>(dynamicMember tone: KeyPath<LumenTones, Value>) -> Value {
        (LumenSet.isForge ? LumenTones.forge : LumenTones.lumen)[keyPath: tone]
    }

    /// Pure white for the orb's glass and the light on it: the same under every theme the set is drawn in.
    static let white = Color.white // theme-ok: glass, the set's own drawing
    /// The opaque stop of the orb's rim mask.
    static let black = Color.black // theme-ok: a mask stop, never seen as a colour
}

struct LumenTones {

    // MARK: Measures: a tile's symbol, its ring and a figure that asks for something

    let heart: Color
    let effort: Color
    let steps: Color
    let calories: Color
    let stress: Color
    let bedtime: Color
    let debt: Color
    let workout: Color
    let weight: Color
    let cycle: Color
    let breathe: Color
    let charge: Color
    let sleep: Color
    let food: Color
    let foodOver: Color
    let rhythm: Color
    /// The three stress steps on a tile: low, medium, high.
    let stressSteps: [Color]

    // MARK: Stress steps on cards

    let stressLow: Color
    let stressMedium: Color
    let stressHigh: Color

    // MARK: Ink beyond the theme's three text tones

    /// The set's quiet grey for labels and axis words.
    let faint: Color
    /// A chevron that sits back from the text.
    let chevronDim: Color
    /// A softer ink for a one-line card.
    let inkSoft: Color
    /// Running copy under a title.
    let copy: Color
    /// A muted grey for a reading that is not live.
    let muted: Color
    /// The lighter night tone, for a moon over the sleep band.
    let nightLight: Color
    /// Active energy's part of the day.
    let activeEnergy: Color
    /// The heart card's live dot.
    let red: Color
    /// Hairlines, grid lines and empty tracks, drawn faint over a card.
    let stroke: Color

    // MARK: Heart-rate zones: below zone 1, then zones 1 to 5. By day the same hues, dark enough for a white card

    let zones: [Color]

    // MARK: The day curve, top to bottom

    let dayLine: [Color]
    let dayArea: Color

    // MARK: The breathing orb

    let orbBall: [Color]
    /// The ring around the orb.
    let orbRim: Color
    let orbDeep: Color
    let orbLabel: Color

    static let lumen = LumenTones(
        heart: Color(hex: "FF8A98"), // theme-ok: the set's own drawing colour
        effort: Color(hex: "A8F0F2"), // theme-ok: the set's own drawing colour
        steps: Color(hex: "D4F27A"), // theme-ok: the set's own drawing colour
        calories: Color(hex: "FFB56E"), // theme-ok: the set's own drawing colour
        stress: Color(hex: "7FE6D6"), // theme-ok: the set's own drawing colour
        bedtime: Color(hex: "B7C0FF"), // theme-ok: the set's own drawing colour
        debt: Color(hex: "D2B3FF"), // theme-ok: the set's own drawing colour
        workout: Color(hex: "8FE39B"), // theme-ok: the set's own drawing colour
        weight: Color(hex: "8FDCEB"), // theme-ok: the set's own drawing colour
        cycle: Color(hex: "FFA3CC"), // theme-ok: the set's own drawing colour
        breathe: Color(hex: "9BE7FF"), // theme-ok: the set's own drawing colour
        charge: Color(hex: "A6F0B8"), // theme-ok: the set's own drawing colour
        sleep: Color(hex: "A9C8F5"), // theme-ok: the set's own drawing colour
        food: Color(hex: "9FF0C4"), // theme-ok: the set's own drawing colour
        foodOver: Color(hex: "FFD08A"), // theme-ok: the set's own drawing colour
        rhythm: Color(hex: "FFC9A8"), // theme-ok: the set's own drawing colour
        stressSteps: [Color(hex: "8FC2FF"), Color(hex: "8FE8B8"), Color(hex: "FFC48A")], // theme-ok: the set's own drawing colour
        stressLow: Color(hex: "5B9BE0"), // theme-ok: the set's own drawing colour
        stressMedium: Color(hex: "5FCF9A"), // theme-ok: the set's own drawing colour
        stressHigh: Color(hex: "F2A65C"), // theme-ok: the set's own drawing colour
        faint: Color(hex: "7F8A85"), // theme-ok: the set's own drawing colour
        chevronDim: Color(hex: "57605C"), // theme-ok: the set's own drawing colour
        inkSoft: Color(hex: "C6CEC9"), // theme-ok: the set's own drawing colour
        copy: Color(hex: "ABB3AE"), // theme-ok: the set's own drawing colour
        muted: Color(hex: "6C7570"), // theme-ok: the set's own drawing colour
        nightLight: Color(hex: "9AA7E0"), // theme-ok: the set's own drawing colour
        activeEnergy: Color(hex: "9FE2FB"), // theme-ok: the set's own drawing colour
        red: Color(hex: "F0605D"), // theme-ok: the set's own drawing colour
        stroke: Color(hex: "FFFFFF"), // theme-ok: the set's own drawing colour
        zones: [Color(hex: "7C8C96"), Color(hex: "4FB8E8"), Color(hex: "6FCFB4"), Color(hex: "D2F04A"), Color(hex: "F2B45C"), Color(hex: "EF7A5A")], // theme-ok: the set's own drawing colour
        dayLine: [Color(hex: "F29A5C"), Color(hex: "C8B27A"), Color(hex: "6FCFB4"), Color(hex: "5FB8A8")], // theme-ok: the set's own drawing colour
        dayArea: Color(hex: "6FCFB4"), // theme-ok: the set's own drawing colour
        orbBall: [Color(hex: "9FE2FB"), Color(hex: "2FB2F0"), Color(hex: "0A5F92")], // theme-ok: the set's own drawing colour
        orbRim: Color(hex: "9FE2FB"), // theme-ok: the set's own drawing colour
        orbDeep: Color(hex: "042A42"), // theme-ok: the set's own drawing colour
        orbLabel: Color(hex: "F6FDFF")) // theme-ok: the set's own drawing colour

    static let forge = LumenTones(
        heart: Color(light: "#C8382A", dark: "#FF8268"), // theme-ok: the set's own drawing colour
        effort: Color(light: "#F04800", dark: "#FF5A14"), // theme-ok: the set's own drawing colour
        steps: Color(light: "#9A6400", dark: "#FFC56B"), // theme-ok: the set's own drawing colour
        calories: Color(light: "#C2520A", dark: "#FF9A4D"), // theme-ok: the set's own drawing colour
        stress: Color(light: "#85592F", dark: "#E8BC92"), // theme-ok: the set's own drawing colour
        bedtime: Color(light: "#56657A", dark: "#B4C2D6"), // theme-ok: the set's own drawing colour
        debt: Color(light: "#646E8A", dark: "#A9B4CC"), // theme-ok: the set's own drawing colour
        workout: Color(light: "#C43B00", dark: "#FF7A40"), // theme-ok: the set's own drawing colour
        weight: Color(light: "#7A6350", dark: "#D9C7B2"), // theme-ok: the set's own drawing colour
        cycle: Color(light: "#B03A4E", dark: "#FF9BB3"), // theme-ok: the set's own drawing colour
        breathe: Color(light: "#4E6E82", dark: "#A9CBDD"), // theme-ok: the set's own drawing colour
        charge: Color(light: "#9A6400", dark: "#FFD08A"), // theme-ok: the set's own drawing colour
        sleep: Color(light: "#4F6480", dark: "#AFC1DA"), // theme-ok: the set's own drawing colour
        food: Color(light: "#806300", dark: "#F0CF7A"), // theme-ok: the set's own drawing colour
        foodOver: Color(light: "#C2410C", dark: "#FF8A5C"), // theme-ok: the set's own drawing colour
        rhythm: Color(light: "#A8561A", dark: "#FFB98A"), // theme-ok: the set's own drawing colour
        stressSteps: [Color(light: "#55708A", dark: "#9FBAD2"), Color(light: "#9A6400", dark: "#FFC56B"), Color(light: "#D24000", dark: "#FF6A2E")], // theme-ok: the set's own drawing colour
        stressLow: Color(light: "#5D7890", dark: "#7FA3C4"), // theme-ok: the set's own drawing colour
        stressMedium: Color(light: "#B27300", dark: "#F2B04A"), // theme-ok: the set's own drawing colour
        stressHigh: Color(light: "#E04400", dark: "#FF5A14"), // theme-ok: the set's own drawing colour
        faint: Color(light: "#75675B", dark: "#94887E"), // theme-ok: the set's own drawing colour
        chevronDim: Color(light: "#B8A99B", dark: "#62564D"), // theme-ok: the set's own drawing colour
        inkSoft: Color(light: "#4A3F37", dark: "#D3C9C1"), // theme-ok: the set's own drawing colour
        copy: Color(light: "#5E5248", dark: "#B8ADA4"), // theme-ok: the set's own drawing colour
        muted: Color(light: "#857769", dark: "#7D7268"), // theme-ok: the set's own drawing colour
        nightLight: Color(light: "#6C7F99", dark: "#9FB0C8"), // theme-ok: the set's own drawing colour
        activeEnergy: Color(light: "#E0661A", dark: "#FFB070"), // theme-ok: the set's own drawing colour
        red: Color(light: "#D2331F", dark: "#FF5A45"), // theme-ok: the set's own drawing colour
        stroke: Color(light: "#3A2415", dark: "#FFE4D0"), // theme-ok: the set's own drawing colour
        zones: [Color(light: "#6B7A84", dark: "#7C8C96"), Color(light: "#1F86B8", dark: "#4FB8E8"), Color(light: "#2A8F72", dark: "#6FCFB4"), Color(light: "#7C8F00", dark: "#D2F04A"), Color(light: "#B87400", dark: "#F2B45C"), Color(light: "#C94A28", dark: "#EF7A5A")], // theme-ok: the set's own drawing colour
        dayLine: [Color(hex: "FF4D00"), Color(light: "#D9660F", dark: "#FF9A3D"), Color(light: "#B8791A", dark: "#FFC870"), Color(light: "#8A7A6C", dark: "#D9CFC6")], // theme-ok: the set's own drawing colour
        dayArea: Color(light: "#FF4D00", dark: "#FF6A2E"), // theme-ok: the set's own drawing colour
        orbBall: [Color(hex: "FFC9A0"), Color(hex: "F04800"), Color(light: "#8A2400", dark: "#6E1C00")], // theme-ok: the set's own drawing colour
        orbRim: Color(light: "#FF4D00", dark: "#FF8A54"), // theme-ok: the set's own drawing colour
        orbDeep: Color(light: "#4A1503", dark: "#3A0F02"), // theme-ok: the set's own drawing colour
        orbLabel: Color(hex: "1C0A00")) // theme-ok: the set's own drawing colour
}
#endif
