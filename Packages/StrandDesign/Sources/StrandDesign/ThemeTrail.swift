import SwiftUI

/// The one scale every pulse is coloured on: the resting pulse, zone 3 and zone 5 (`Themes/SCHEMA.md`, `pulse`). Without
/// all three the app keeps its own scale from blue to red.
public struct ThemePulse: Hashable, Codable, Sendable {
    public let calm, hot, peak: ThemeColorPair?

    public init(calm: ThemeColorPair? = nil, hot: ThemeColorPair? = nil, peak: ThemeColorPair? = nil) {
        self.calm = calm
        self.hot = hot
        self.peak = peak
    }

    public static let standard = ThemePulse()

    /// The scale's six steps, level 0 to 5; nil without all three colours.
    public var levels: [ThemeColorPair]? {
        guard let calm, let hot, let peak else { return nil }
        return [calm, calm.mixed(hot, 1.0 / 3), calm.mixed(hot, 2.0 / 3), hot, hot.mixed(peak, 0.5), peak]
    }

    static var activeLevels: [Color]? { NoopVisualStyle.skin == .forge ? ThemeStore.current.pulseLevels : nil }
}

extension ThemeColorPair {
    /// This colour with `share` of `other` in it, in each appearance.
    func mixed(_ other: ThemeColorPair, _ share: Double) -> ThemeColorPair {
        func mix(_ a: String, _ b: String) -> String {
            func parts(_ s: String) -> [Double] {
                let digits = Array(s.dropFirst())
                return stride(from: 0, to: 6, by: 2).map { Double(Int(String(digits[$0...$0 + 1]), radix: 16) ?? 0) }
            }
            return "#" + zip(parts(a), parts(b)).map { String(format: "%02X", Int(($0 + ($1 - $0) * share).rounded())) }.joined()
        }
        return ThemeColorPair(light: mix(light, other.light), dark: mix(dark, other.dark))
    }
}

/// The material the day page's line is drawn in.
public enum ThemeTrailStyle: String, Codable, Sendable, CaseIterable {
    case line
    /// Glowing ember, wide and bright where the pulse was high.
    case ember
    /// Fine strands of light that open with the pulse.
    case thread
    /// Short strokes across, longer with the pulse.
    case strokes
}

/// The line of the day page: the wearer's pulse from top to bottom (`Themes/SCHEMA.md`, `trail`).
public struct ThemeTrail: Hashable, Codable, Sendable {
    public let style: ThemeTrailStyle
    public let width: Double
    public let glow: Double
    /// The line in sleep; nil is the colour of Rest.
    public let asleep: ThemeColorPair?

    public init(style: ThemeTrailStyle = ThemeDefaults.Trail.style, width: Double = ThemeDefaults.Trail.width,
                glow: Double = ThemeDefaults.Trail.glow, asleep: ThemeColorPair? = nil) {
        self.style = style
        self.width = width
        self.glow = glow
        self.asleep = asleep
    }

    private enum CodingKeys: String, CodingKey { case style, width, glow, asleep }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.Trail.self
        self.init(style: try c.decodeIfPresent(ThemeTrailStyle.self, forKey: .style) ?? d.style,
                  width: try c.decodeIfPresent(Double.self, forKey: .width) ?? d.width,
                  glow: try c.decodeIfPresent(Double.self, forKey: .glow) ?? d.glow,
                  asleep: try c.decodeIfPresent(ThemeColorPair.self, forKey: .asleep))
    }

    public static let standard = ThemeTrail()
    public static var active: ThemeTrail { NoopVisualStyle.skin == .forge ? ThemeStore.current.trail : .standard }

    func clamped() -> ThemeTrail {
        ThemeTrail(style: style, width: min(max(width, ThemeLimits.trailWidth.lowerBound), ThemeLimits.trailWidth.upperBound),
                   glow: min(max(glow, 0), 1), asleep: asleep)
    }
}
