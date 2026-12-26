import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Strand Typography (§9.2)
//
// Native Apple typography: semantic system roles for prose and navigation, SF Rounded
// for the score/numeric identity, and SF Mono for raw/log views. System roles preserve
// Dynamic Type's complete scaling curve and language-specific font fallback.
//
// All numeric styles use `.monospacedDigit()` so live values don't reflow.

public enum StrandFont {

    // MARK: Family

    /// Fixed-geometry score numerals use SF Rounded. Prose never comes through this helper; it uses
    /// semantic system roles below so Larger Text receives the native scaling curve.
    private static func roundedSystem(_ size: CGFloat, weight: Font.Weight) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    // MARK: Theme roles
    //
    // In the new design a token whose role the active theme sets draws in the theme's face (`ThemeFonts`); a role the
    // theme leaves at its default draws exactly the literal below, so the older themes and the shipped design are
    // unchanged.

    /// Whether the new design draws `role` in a theme's own face.
    static func themes(_ role: ThemeFonts.Role) -> Bool {
        NoopVisualStyle.skin == .forge && !ThemeFonts.isDefault(role)
    }

    /// `literal`, or in the new design the theme's face for `role` at `style` when the theme sets that role. Written as
    /// one wrapper around the literal, so `Tools/design_tokens.py` still reads the literal as the token.
    static func themedOr(_ role: ThemeFonts.Role, _ style: Font.TextStyle, _ weight: Font.Weight?, _ literal: Font) -> Font {
        // The only figure set this way is a page's main one (`heroNumber`), so it takes the theme's header role too.
        guard themes(role) else { return role == .figure ? ThemeHeader.active.figure(literal) : literal }
        if role == .figure {
            return ThemeHeader.active.figure(
                ThemeFonts.font(.figure, style: style, defaultWeight: weight, defaultDesign: .rounded,
                                themedWeight: ThemeFonts.figureWeight(size: ThemeFonts.baseSize(style))).monospacedDigit())
        }
        return ThemeFonts.font(role, style: style, defaultWeight: weight)
    }

    /// A figure at a fixed size in the theme's figure face and the figure weight for that size.
    static func themedFigure(_ size: CGFloat) -> Font {
        ThemeFonts.font(.figure, size: size, weight: ThemeFonts.figureWeight(size: size).fontWeight).monospacedDigit()
    }

    // MARK: Scale (§9.2)

    /// Display 64–80 / Bold — the SF Rounded gauge score number. Fixed geometry and tabular digits
    /// keep a changing live value from reflowing its ring or tile.
    public static func display(_ size: CGFloat = 72) -> Font {
        ThemeHeader.active.figure(themes(.figure) ? themedFigure(size) : roundedSystem(size, weight: .bold).monospacedDigit())
    }

    /// The tight tracking for big display numbers (≈ -0.04em). Apply alongside
    /// `display(_:)` at the use site, e.g. `.tracking(StrandFont.displayTracking(72))`.
    public static func displayTracking(_ size: CGFloat = 72) -> CGFloat {
        -size * 0.02
    }

    /// SF Rounded at an arbitrary fixed size/weight — the house score numeral.
    /// Without a weight the new design writes large figures regular and small ones medium, the classic one bold.
    public static func rounded(_ size: CGFloat, weight: Font.Weight? = nil) -> Font {
        if themes(.figure) { return themedFigure(size) }
        return roundedSystem(size, weight: weight ?? (NoopVisualStyle.skin == .forge ? (size >= 28 ? .regular : .medium) : .bold)).monospacedDigit()
    }

    /// Native rounded title. Scales through the complete Dynamic Type curve.
    /// The new design writes headings in SF Pro, as Apple's apps do; the rounded face stays for figures.
    public static var title1: Font { themedOr(.title, .title, .bold, NoopVisualStyle.skin == .forge ? Font.title.weight(.bold) : Font.system(.title, design: .rounded).weight(.bold)) }

    /// The one figure a detail screen exists for. A step above `title1` and monospaced, for the
    /// single number a screen is opened to read — not for headings, which `title1` still owns.
    /// The new design sets it light: the one large number on the page, large rather than heavy.
    public static var heroNumber: Font { themedOr(.figure, .largeTitle, .light, NoopVisualStyle.skin == .forge ? Font.system(.largeTitle, design: .rounded).weight(.light).monospacedDigit() : Font.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit()) }

    /// Native rounded secondary title. The new design sets section headings one step down, as Apple's
    /// apps do, so the one large figure in a card is the loudest thing under them.
    public static var title2: Font { themedOr(.section, .title3, .bold, NoopVisualStyle.skin == .forge ? Font.title3.weight(.bold) : Font.system(.title2, design: .rounded).weight(.semibold)) }

    /// Native UI headline.
    public static var headline: Font { themedOr(.headline, .headline, .semibold, Font.headline.weight(.semibold)) }

    #if os(iOS)
    /// Compact iPhone body text (15pt at the default content-size category). Mapping the app's body
    /// role to Apple's next smaller semantic role restores the denser phone layout while preserving
    /// Dynamic Type, locale fallback and the user's Larger Text setting.
    public static var body: Font { themedOr(.body, .subheadline, nil, Font.subheadline) }

    /// Compact iPhone secondary prose (13pt at the default content-size category).
    public static var subhead: Font { themedOr(.body, .footnote, nil, Font.footnote) }
    #else
    /// Native platform body text. watchOS and macOS keep their platform-tuned semantic scale.
    public static let body = Font.body

    /// Native platform secondary prose.
    public static let subhead = Font.subheadline
    #endif

    /// Native caption.
    public static var caption: Font { themedOr(.caption, .caption, nil, Font.caption) }

    #if os(iOS)
    /// Compact iPhone footnote (11pt at the default content-size category). The new design reads it at
    /// 13 pt: 11 pt explanations under every setting sat below the readable minimum on a phone.
    public static var footnote: Font { themedOr(.caption, .footnote, nil, NoopVisualStyle.skin == .forge ? Font.footnote : Font.caption2) }
    #else
    /// Native platform footnote.
    public static let footnote = Font.footnote
    #endif

    /// Text at any text style for a screen shared with macOS: in the new design the theme's face by
    /// `ThemeFonts.role(style:weight:design:)` (exactly the system font while the theme leaves that role alone), and
    /// always `.system(style, design:, weight:)` in the shipped design.
    public static func text(_ style: Font.TextStyle, weight: Font.Weight? = nil, design: Font.Design = .default) -> Font {
        guard NoopVisualStyle.skin == .forge else { return .system(style, design: design, weight: weight) }
        return ThemeFonts.text(style, weight: weight, design: design)
    }

    /// Compact section overline. Semibold rather than bold, with restrained tracking below.
    ///
    /// This fork keeps its own face here (upstream ryanbr/noop uses `.rounded` at +1.4 tracking); the
    /// lighter tracking in `overlineTracking` is part of the same deliberate divergence. Also the face
    /// for compact status copy in constrained chrome (the Today header's sync capsule), used there
    /// WITHOUT the tracking — that is sentence case, not an overline.
    public static let overline = Font.caption2.weight(.semibold)

    /// A deliberately fixed compact SF label for gauges and watch layouts. Ordinary section labels
    /// should use `overline`, which scales semantically; this escape hatch is only for bounded chrome.
    public static func overlineScaled(_ size: CGFloat) -> Font {
        .system(size: size, weight: .semibold, design: .default)
    }

    /// Mono 13 (SF Mono) — raw / log views. Tabular by nature.
    public static let mono = Font.system(size: 13, weight: .regular, design: .monospaced)

    // MARK: Numeric variants (tabular digits)

    /// A rounded numeric style at an arbitrary size/weight for live values.
    /// Without a weight the new design writes figures at medium weight, the classic one semibold.
    public static func number(_ size: CGFloat, weight: Font.Weight? = nil) -> Font {
        if themes(.figure) { return themedFigure(size) }
        return roundedSystem(size, weight: weight ?? (NoopVisualStyle.skin == .forge ? .medium : .semibold)).monospacedDigit()
    }

    #if os(iOS)
    /// Compact iPhone body number, kept in lockstep with the 15pt body role.
    public static let bodyNumber = Font.subheadline.weight(.medium).monospacedDigit()
    #else
    /// Native platform body number for inline live values that should align.
    public static let bodyNumber = Font.body.weight(.medium).monospacedDigit()
    #endif

    /// Native caption number for small live values (sparklines, chips).
    public static let captionNumber = Font.caption.weight(.medium).monospacedDigit()

    /// Fixed compact numeral for labels embedded in a fixed-radius diagram. Unlike semantic captions,
    /// this does not scale beyond the geometry that owns it; ordinary text must keep using `caption`.
    public static let diagramLabel = roundedSystem(10, weight: .regular).monospacedDigit()

    /// Mono at an arbitrary size.
    public static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    /// Restrained but legible tracking for compact section overlines. The extra fraction of a point
    /// restores the precise, instrument-like rhythm without returning to the older wide 1.4pt spacing.
    public static let overlineTracking: CGFloat = 1.0
}

// MARK: - Text helpers

public extension Text {
    /// Style as a compact section overline: uppercase, semibold, restrained tracking.
    func strandOverline() -> some View {
        // Under the redesign's chrome an overline reads as a quiet label in sentence case: its uppercase
        // kicker over every block was one of the patterns the redesign drops.
        let forge = NoopVisualStyle.skin == .forge
        // A theme with its own section label (`ThemeSectionLabel`) sets the overline the same way.
        let label = ThemeSectionLabel.active
        if forge && label.uppercase {
            return self.font(label.font).tracking(CGFloat(label.tracking))
                .textCase(label.uppercase ? .uppercase : nil)
                .foregroundStyle(label.color)
        }
        return self.font(forge ? StrandFont.overline.weight(.semibold) : StrandFont.overline)
            .tracking(forge ? 0 : StrandFont.overlineTracking)
            .textCase(forge ? nil : .uppercase)
            .foregroundStyle(StrandPalette.textSecondary)
    }
}

public extension String {
    /// A small label's case: capitals in the shipped design, as written in the new one, which has no capitals.
    var labelCase: String { NoopVisualStyle.skin == .forge ? self : uppercased() }
}

public extension View {
    /// `String.labelCase` for a text that is built from a key.
    func labelCase() -> some View { textCase(NoopVisualStyle.skin == .forge ? nil : .uppercase) }

    /// Convenience: an overline-styled label string.
    static func strandOverline(_ string: String) -> some View {
        Text(string).strandOverline()
    }
}

#if DEBUG
#Preview("Typography") {
    ScrollView {
        VStack(alignment: .leading, spacing: 18) {
            Text("88").font(StrandFont.display(72)).tracking(StrandFont.displayTracking(72)).foregroundStyle(StrandPalette.textPrimary)
            Text("Title 1 / Bold 28").font(StrandFont.title1).foregroundStyle(StrandPalette.textPrimary)
            Text("Title 2 / Semibold 22").font(StrandFont.title2).foregroundStyle(StrandPalette.textPrimary)
            Text("Headline / Semibold 17").font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
            Text("Body / Regular 15 — the thread of you, read in full.")
                .font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
            Text("Subhead 13").font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
            Text("Caption 12").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
            Text("Footnote 11").font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
            Text("Overline").strandOverline()
            Text("0xAA 41 00 1c crc32=f3a1  mono 13").font(StrandFont.mono).foregroundStyle(StrandPalette.textSecondary)
            HStack(spacing: 4) {
                Text("HRV").font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                Text("62").font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.textPrimary)
                Text("ms").font(StrandFont.caption).foregroundStyle(StrandPalette.textTertiary)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .frame(width: 520, height: 620)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif
