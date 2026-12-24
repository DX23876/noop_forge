#if os(iOS)
import SwiftUI
import UIKit
import StrandDesign

/// The editor's and the importer's live preview: a small Today page drawn from the edited theme's own data, in the
/// appearance it forces. It shows what the theme changes in the app: the canvas and its page glow (the app's own
/// `ForgePageGlow`, fed the draft's glow), the page margin, the title face, the section label (case, tracking, role,
/// tone), a card with its corner, rim, padding and shadow, the three rings through the theme's own ring helpers
/// (`ThemeRingStyle.track` and `stroke`, as `FlatScoreRing` draws them), the figure face, the score's ink, text in its
/// three tones, the main button as the theme's controls fill it, and the tab bar with the chosen tab in the theme's
/// tint. It reads only `theme`, never the theme the app draws with, so nothing outside changes until it is saved.
struct ThemeDraftPreview: View {
    let theme: Theme
    let dark: Bool

    var body: some View {
        let c = theme.colors
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 8) {
                    // The theme's name in its title face, so a change of the title font shows here as the figure
                    // font shows in the score below.
                    Text(verbatim: theme.name.isEmpty ? String(localized: "My theme") : theme.name)
                        .font(ThemeFonts.font(.title, style: .title3, defaultWeight: .bold, defaultDesign: .rounded,
                                              theme: theme))
                        .foregroundStyle(color(c.primaryText))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    mainButton
                }
                sectionLabel
                card
            }
            .padding(.horizontal, CGFloat(theme.spacing.gutter))
            .padding(.top, 12)
            .padding(.bottom, 10)
            tabBar
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .top) {
                color(c.canvas)
                if let glow = theme.pageGlow {
                    ForgePageGlow(glow: glow, tab: .today)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: CGFloat(theme.radii.panel), style: .continuous))
        .environment(\.colorScheme, dark ? .dark : .light)
        // A fixed size, so the preview keeps to its quarter of the screen under large text.
        .dynamicTypeSize(.medium)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the theme"))
    }

    // MARK: Parts

    /// The section label as `ThemeSectionLabel.font` and `color` draw it, from this theme instead of the active one.
    private var sectionLabel: some View {
        let label = theme.sectionLabel ?? .standard
        let text = String(localized: "Today")
        let font = label.isStandard
            ? ThemeFonts.font(.section, style: .headline, defaultWeight: .bold, theme: theme)
            : ThemeFonts.font(label.role, style: label.style.textStyle, defaultWeight: .semibold, theme: theme)
        return Text(verbatim: label.uppercase ? text.uppercased() : text)
            .font(font)
            .tracking(CGFloat(label.tracking))
            .foregroundStyle(tone(label.tone))
            .lineLimit(1)
    }

    private var card: some View {
        let c = theme.colors
        let shape = RoundedRectangle(cornerRadius: CGFloat(theme.radii.card), style: .continuous)
        return HStack(alignment: .center, spacing: 12) {
            rings
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(verbatim: "72")
                        .font(ThemeFonts.font(.figure, style: .title2, defaultWeight: .semibold,
                                              defaultDesign: .rounded, theme: theme))
                        .monospacedDigit()
                        .foregroundStyle(color(c.primaryText))
                    Text("Charge")
                        .font(ThemeFonts.font(.headline, style: .subheadline, defaultWeight: .semibold, theme: theme))
                        .foregroundStyle(color(c.chargeInk))
                }
                Text("Ready for a hard day.")
                    .font(ThemeFonts.font(.body, style: .footnote, defaultWeight: nil, theme: theme))
                    .foregroundStyle(color(c.secondaryText))
                Text("You slept well.")
                    .font(ThemeFonts.font(.caption, style: .caption, defaultWeight: nil, theme: theme))
                    .foregroundStyle(color(c.tertiaryText))
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(min(CGFloat(theme.spacing.cardPadding), 18))
        .background(shape.fill(LinearGradient(colors: [color(c.surfaceTop), color(c.surfaceBottom)],
                                              startPoint: .top, endPoint: .bottom)))
        .overlay {
            if theme.card.borderWidth > 0 {
                shape.strokeBorder(Color.white.opacity(theme.card.borderOpacity), lineWidth: CGFloat(theme.card.borderWidth))
            }
        }
        // Cards cast their shadow only in light, as `StrandCard` does.
        .shadow(color: theme.card.shadow && !dark ? color(theme.resolvedChrome.shadowTint).opacity(0.12) : .clear,
                radius: 10, y: 4)
    }

    /// Charge, Effort and Rest as the score rings draw them, through this theme's ring style.
    private var rings: some View {
        let style = theme.ring
        let colours = [theme.palette?.chargeLine ?? theme.colors.charge,
                       theme.palette?.ringEffort ?? theme.palette?.effortLine ?? theme.colors.effort,
                       theme.palette?.ringRest ?? theme.palette?.restLine ?? theme.colors.rest]
        let base: CGFloat = 5
        return ZStack {
            ForEach(0..<3, id: \.self) { index in
                let inset = CGFloat(index) * (style.lineWidth(base) + 2.5)
                Circle()
                    .stroke(style.track(StrandPalette.coloredRingTrack), lineWidth: style.lineWidth(base))
                    .padding(inset)
                Circle()
                    .trim(from: 0, to: [0.72, 0.55, 0.84][index])
                    .rotation(.degrees(-90))
                    .stroke(color(colours[index]), style: style.stroke(base))
                    .padding(inset)
            }
        }
        .padding(style.lineWidth(base) / 2)
        .frame(width: 58, height: 58)
    }

    /// The main button as the theme's controls fill it: the accent filling a capsule (`filledPill`), or the accent
    /// washed behind accent text (`tinted`), as `NoopButtonAppearance` draws a primary button.
    private var mainButton: some View {
        let filled = (theme.controls ?? .standard).buttons == .filledPill
        return Text("Start")
            .font(ThemeFonts.font(.label, style: .subheadline, defaultWeight: .semibold, theme: theme))
            .foregroundStyle(filled ? onAccent : accent.legibleText)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(Capsule().fill(filled ? accent : accent.opacity(NoopButtonMetrics.forgeTintOpacity)))
    }

    /// The tab bar with Today chosen: the canvas at the bar's fill and its hairline when the theme sets them, the
    /// chosen tab in the accent, or in Today's own blue under a theme whose tabs take their area's colour.
    private var tabBar: some View {
        let bar = theme.resolvedTabBar
        let chrome = theme.resolvedChrome
        let chosen = bar.tint == .areas ? Color(uiColor: .systemBlue) : accent
        let symbols = ["sun.max.fill", "figure.run", "moon.fill", "heart.fill"]
        return HStack(spacing: 0) {
            ForEach(symbols.indices, id: \.self) { index in
                Image(systemName: symbols[index])
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(index == 0 ? chosen : color(theme.colors.tertiaryText))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 34)
        .background(color(bar.fillOpacity == nil ? theme.colors.surface : theme.colors.canvas)
            .opacity(bar.fillOpacity ?? 0.9))
        .overlay(alignment: .top) {
            Rectangle().fill(color(chrome.tabBarBorder).opacity(bar.strokeOpacity ?? 0.5)).frame(height: 0.5)
        }
    }

    // MARK: Colours

    /// The theme's accent, or the wearer's own accent when the theme follows it.
    private var accent: Color { theme.colors.accent.map(color) ?? StrandPalette.accentChoice.accent }

    private var onAccent: Color { theme.colors.onAccent.map(color) ?? StrandPalette.wearerOnAccent }

    private func color(_ pair: ThemeColorPair) -> Color { Color(hex: dark ? pair.dark : pair.light) }

    private func tone(_ tone: ThemeTextTone) -> Color {
        switch tone {
        case .primary: return color(theme.colors.primaryText)
        case .secondary: return color(theme.colors.secondaryText)
        case .tertiary: return color(theme.colors.tertiaryText)
        }
    }
}
#endif
