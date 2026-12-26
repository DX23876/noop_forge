import SwiftUI

/// Figure weights, a figure's unit and the header title's size (`typography` in a theme file, optional, every key
/// optional). The defaults are what the screens drew before themes, so a theme without the group, and every theme in
/// the shipped design, draws as before.
public struct ThemeTypography: Hashable, Codable, Sendable {
    /// The tab header's title against its own text style (title3): 1 draws it as before.
    public let headerTitleScale: Double
    /// A figure's unit (ms, bpm, h) as a share of the figure's size; nil is half of it.
    public let unitScale: Double?
    /// The unit's weight; nil is regular.
    public let unitWeight: ThemeFontWeight?
    /// The unit's colour while `unitScale` is set; nil keeps the call site's.
    public let unitTone: ThemeTextTone?
    /// How many weights heavier a themed figure draws per size step (from 24 and under 24 points, `ThemeFonts.figureWeight`):
    /// 1 before this key, 0 draws every figure at the theme's figure weight.
    public let figureWeightStep: Int
    /// A themed figure's size against the call site's: over 1 for a condensed face, whose figures read small at the
    /// size the system face needs.
    public let figureScale: Double

    public init(headerTitleScale: Double = ThemeDefaults.Typography.headerTitleScale,
                unitScale: Double? = ThemeDefaults.Typography.unitScale,
                unitWeight: ThemeFontWeight? = ThemeDefaults.Typography.unitWeight,
                unitTone: ThemeTextTone? = ThemeDefaults.Typography.unitTone,
                figureWeightStep: Int = ThemeDefaults.Typography.figureWeightStep,
                figureScale: Double = ThemeDefaults.Typography.figureScale) {
        self.headerTitleScale = headerTitleScale
        self.unitScale = unitScale
        self.unitWeight = unitWeight
        self.unitTone = unitTone
        self.figureWeightStep = figureWeightStep
        self.figureScale = figureScale
    }

    private enum CodingKeys: String, CodingKey { case headerTitleScale, unitScale, unitWeight, unitTone, figureWeightStep, figureScale }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ThemeDefaults.Typography.self
        self.init(headerTitleScale: try c.decodeIfPresent(Double.self, forKey: .headerTitleScale) ?? d.headerTitleScale,
                  unitScale: try c.decodeIfPresent(Double.self, forKey: .unitScale) ?? d.unitScale,
                  unitWeight: try c.decodeIfPresent(ThemeFontWeight.self, forKey: .unitWeight) ?? d.unitWeight,
                  unitTone: try c.decodeIfPresent(ThemeTextTone.self, forKey: .unitTone) ?? d.unitTone,
                  figureWeightStep: try c.decodeIfPresent(Int.self, forKey: .figureWeightStep) ?? d.figureWeightStep,
                  figureScale: try c.decodeIfPresent(Double.self, forKey: .figureScale) ?? d.figureScale)
    }

    /// The drawing before themes.
    public static let standard = ThemeTypography()

    public var isStandard: Bool { self == .standard }

    /// The typography the new design draws with now: the active theme's, the standard one in the shipped design.
    public static var active: ThemeTypography {
        NoopVisualStyle.skin == .forge ? ThemeStore.current.typography : .standard
    }

    /// Every number moved into `ThemeLimits`.
    public func clamped() -> ThemeTypography {
        func c(_ v: Double, _ r: ClosedRange<Double>) -> Double { min(max(v, r.lowerBound), r.upperBound) }
        return ThemeTypography(headerTitleScale: c(headerTitleScale, ThemeLimits.titleScale),
                               unitScale: unitScale.map { c($0, ThemeLimits.unitScale) }, unitWeight: unitWeight,
                               unitTone: unitTone, figureWeightStep: min(max(figureWeightStep, 0), 2),
                               figureScale: c(figureScale, ThemeLimits.figureScale))
    }

    /// The size of a unit beside a figure of `figureSize` points: the theme's share of it, half where the theme names
    /// none, and never under 11 points, below which a unit cannot be read.
    public func unitSize(figureSize: CGFloat) -> CGFloat { max(11, figureSize * CGFloat(unitScale ?? 0.5)) }

    /// A figure's unit beside a figure drawn at `figureSize` points (already scaled for the text size), in the figure
    /// face. One rule for every theme since 2026-12: before, only a theme with `unitScale` had it and each page chose
    /// its own size elsewhere.
    public func unitFont(figureSize: CGFloat) -> Font {
        ThemeFonts.font(.figure, size: unitSize(figureSize: figureSize),
                        weight: (unitWeight ?? .regular).fontWeight, defaultDesign: .rounded)
    }

    /// The unit's colour: the theme's tone, else exactly `literal`.
    public func unitColor(otherwise literal: Color) -> Color {
        guard unitScale != nil, let unitTone else { return literal }
        return ThemeSectionLabel(tone: unitTone).color
    }
}

public extension Text {
    /// A real section header over a group of cards (not a card's own title): the theme's section label
    /// (`ThemeSectionLabel`) when the theme sets one, else exactly `font` in `color`, as the call site drew it.
    /// `group` names a small heading over a list of settings: only a theme's own capitals change it, never a size.
    @ViewBuilder func themedSectionLabel(otherwise font: Font, color: Color, group: Bool = false) -> some View {
        let label = ThemeSectionLabel.active
        if label.isStandard || (group && !label.uppercase) {
            self.font(font).foregroundStyle(color)
        } else {
            self.font(label.font).tracking(CGFloat(label.tracking))
                .textCase(label.uppercase ? .uppercase : nil)
                .foregroundStyle(label.color)
        }
    }
}
