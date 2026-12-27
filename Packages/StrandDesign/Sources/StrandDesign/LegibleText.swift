import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Accent and state colours are chosen to read as fills, rings and dots. As words on a light card the brighter ones
/// (yellow, orange, mint, teal) fall well below a readable contrast, and further below it on a pale wash of themselves,
/// where a tinted button writes its label. Words and small symbols in such a colour go through here:
///
///   - `Color.legibleText` for words on a card or the page,
///   - `Color.legibleOnWash(_:)` for words on a wash of the same colour (a tinted button, a chip).
///
/// Both darken in light appearance only, as little as reaches 4.5:1 on the darkest of the surfaces the active theme
/// puts words on, so a theme with tinted cards, or one the wearer wrote, is measured on its own colours and not on
/// white. In dark appearance they return the colour unchanged: there the same colours are bright on a dark surface.
public enum LegibleText {
    public typealias RGB = (r: Double, g: Double, b: Double)

    /// WCAG contrast words must reach against what they stand on.
    public static let minimumContrast: Double = 4.5
    /// How strongly iOS washes a tinted button (`.bordered`) with its tint, measured on screen: 18 %.
    public static let systemWashOpacity: Double = 0.18

    static func luminance(r: Double, g: Double, b: Double) -> Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let l1 = luminance(r: a.r, g: a.g, b: a.b), l2 = luminance(r: b.r, g: b.g, b: b.b)
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }

    /// `color` laid over `ground` at `opacity`, as a wash is drawn.
    static func blended(_ color: RGB, over ground: RGB, opacity: Double) -> RGB {
        (color.r * opacity + ground.r * (1 - opacity), color.g * opacity + ground.g * (1 - opacity),
         color.b * opacity + ground.b * (1 - opacity))
    }

    /// `color` moved in 2 % steps until it reads on `ground` washed with the original colour at `wash` (0 for no
    /// wash): towards black, or towards white on a ground too dark for black. A colour that already reads is
    /// returned unchanged, and the hue is kept.
    public static func readable(_ color: RGB, on ground: RGB, wash: Double = 0,
                                minimumContrast: Double = LegibleText.minimumContrast) -> RGB {
        let behind = blended(color, over: ground, opacity: wash)
        let black: RGB = (0, 0, 0), white: RGB = (1, 1, 1)
        let end = contrast(black, behind) >= contrast(white, behind) ? black : white
        var step = 0
        var c = color
        while contrast(c, behind) < minimumContrast && step < 50 {
            step += 1
            c = blended(end, over: color, opacity: Double(step) / 50)
        }
        return c
    }

    /// The fill of a solid button under words in `ink`: `fill` moved away from the ink in 2 % steps until the ink
    /// reads on it, so white words get a deeper blue or orange. A fill that already carries its ink stays as it is.
    public static func fill(_ fill: RGB, under ink: RGB) -> RGB {
        let black: RGB = (0, 0, 0), white: RGB = (1, 1, 1)
        let away = contrast(ink, black) >= contrast(ink, white) ? black : white
        var step = 0
        var c = fill
        while contrast(ink, c) < minimumContrast && step < 50 {
            step += 1
            c = blended(away, over: fill, opacity: Double(step) / 50)
        }
        return c
    }

    /// The words on a solid button in a colour chosen by its page: `ink`, or black in dark where the fill is too bright
    /// for a light ink (orange, mint, yellow), as Training's own buttons are drawn there.
    public static func ink(_ ink: RGB, on fill: RGB, dark: Bool) -> RGB {
        let black: RGB = (0, 0, 0)
        return dark && contrast(ink, fill) < 3 && contrast(black, fill) > contrast(ink, fill) ? black : ink
    }

    /// The darkest surface the theme on screen puts words on in light appearance: canvas, card (both ends of its
    /// gradient) or inset. A colour that reads there reads on the other ones.
    static func lightGround() -> RGB {
        let hexes: [String]
        if NoopVisualStyle.skin == .forge {
            let c = ThemeStore.current.colors
            hexes = [c.canvas.light, c.surface.light, c.surfaceTop.light, c.surfaceBottom.light, c.inset.light]
        } else {
            let c = NoopVisualStyle.ChromeHex.self
            hexes = [c.canvas.light, c.surface.light, c.surfaceTop.light, c.surfaceBottom.light, c.inset.light]
        }
        return GroundMemo.shared.ground(hexes)
    }

    static func darkest(_ hexes: [String]) -> RGB {
        let grounds = hexes.map { hex -> RGB in
            let c = Color.sRGBComponents(hex: hex)
            return (c.r, c.g, c.b)
        }
        return grounds.min { luminance(r: $0.r, g: $0.g, b: $0.b) < luminance(r: $1.r, g: $1.g, b: $1.b) } ?? (1, 1, 1)
    }

    /// The last theme's darkest surface, so a page full of tinted words parses its colours once.
    private final class GroundMemo: @unchecked Sendable {
        static let shared = GroundMemo()
        private let lock = NSLock()
        private var key: [String] = []
        private var value: RGB = (1, 1, 1)

        func ground(_ hexes: [String]) -> RGB {
            lock.lock()
            defer { lock.unlock() }
            if hexes != key { key = hexes; value = LegibleText.darkest(hexes) }
            return value
        }
    }
}

public extension Color {
    /// This colour as words on a card or the page: darkened in light appearance until it reads, unchanged in dark.
    var legibleText: Color { legible(wash: 0) }

    /// This colour as words on a wash of itself at `opacity`: darkened in light appearance until it reads on the wash
    /// as it lies on the theme's darkest surface, unchanged in dark. The wash keeps the bright colour, so the button
    /// or chip keeps its hue.
    func legibleOnWash(_ opacity: Double = LegibleText.systemWashOpacity) -> Color { legible(wash: opacity) }

    /// This colour as the fill of a solid button or a chosen chip whose words are in `ink`: as deep as the ink needs to
    /// read. Symbols, lines and rings keep the colour itself.
    func solidFill(under ink: Color) -> Color {
        combined(with: ink, plain: self) { fill, ink, _ in LegibleText.fill(fill, under: ink) }
    }

    /// The words on a solid button in this colour: `ink`, or black where the fill is too bright for it in dark.
    func solidInk(_ ink: Color) -> Color {
        combined(with: ink, plain: ink) { fill, ink, dark in LegibleText.ink(ink, on: fill, dark: dark) }
    }

    private func combined(with other: Color, plain: Color,
                          _ pick: @escaping (LegibleText.RGB, LegibleText.RGB, Bool) -> LegibleText.RGB) -> Color {
        let source = self
        #if os(watchOS)
        return plain
        #elseif canImport(UIKit)
        return Color(UIColor { trait in
            func rgb(_ color: Color) -> LegibleText.RGB {
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
                UIColor(color).resolvedColor(with: trait).getRed(&r, green: &g, blue: &b, alpha: &a)
                return (Double(r), Double(g), Double(b))
            }
            let c = pick(rgb(source), rgb(other), trait.userInterfaceStyle == .dark)
            return UIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 1)
        })
        #elseif canImport(AppKit)
        return Color(nsColor: NSColor(name: nil) { appearance in
            func rgb(_ color: Color) -> LegibleText.RGB {
                var out: LegibleText.RGB = (0, 0, 0)
                appearance.performAsCurrentDrawingAppearance {
                    guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
                    out = (Double(c.redComponent), Double(c.greenComponent), Double(c.blueComponent))
                }
                return out
            }
            let c = pick(rgb(source), rgb(other), appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
            return NSColor(srgbRed: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 1)
        })
        #else
        return plain
        #endif
    }

    private func legible(wash: Double) -> Color {
        #if os(watchOS)
        return self
        #else
        let source = self
        let ground = LegibleText.lightGround()
        #if canImport(UIKit)
        return Color(UIColor { trait in
            let resolved = UIColor(source).resolvedColor(with: trait)
            guard trait.userInterfaceStyle != .dark else { return resolved }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard resolved.getRed(&r, green: &g, blue: &b, alpha: &a) else { return resolved }
            let d = LegibleText.readable((Double(r), Double(g), Double(b)), on: ground, wash: wash)
            return UIColor(red: CGFloat(d.r), green: CGFloat(d.g), blue: CGFloat(d.b), alpha: a)
        })
        #elseif canImport(AppKit)
        return Color(nsColor: NSColor(name: nil) { appearance in
            var resolved = NSColor(source)
            appearance.performAsCurrentDrawingAppearance {
                resolved = NSColor(source).usingColorSpace(.sRGB) ?? resolved
            }
            guard appearance.bestMatch(from: [.aqua, .darkAqua]) != .darkAqua,
                  resolved.colorSpace == .sRGB else { return resolved }
            let d = LegibleText.readable((Double(resolved.redComponent), Double(resolved.greenComponent),
                                          Double(resolved.blueComponent)), on: ground, wash: wash)
            return NSColor(srgbRed: CGFloat(d.r), green: CGFloat(d.g), blue: CGFloat(d.b), alpha: resolved.alphaComponent)
        })
        #else
        return self
        #endif
        #endif
    }
}
