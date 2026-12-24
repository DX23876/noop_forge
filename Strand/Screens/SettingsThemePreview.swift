#if os(iOS)
import SwiftUI
import StrandDesign

/// The editor's live preview: a small page drawn from the edited theme's own data (background, page glow, a card with
/// its corner, rim and padding, the three rings in the theme's ring style, a figure, a section label, text in its three
/// tones and an accent button), in the appearance the theme forces. It reads the draft and never the theme the app
/// draws with, so nothing outside the editor changes until the theme is saved.
struct ThemeDraftPreview: View {
    let theme: Theme
    let dark: Bool

    var body: some View {
        let c = theme.colors
        let cardShape = RoundedRectangle(cornerRadius: CGFloat(theme.radii.card), style: .continuous)
        let label = theme.sectionLabel ?? .standard
        let labelText = String(localized: "Today")
        VStack(alignment: .leading, spacing: CGFloat(theme.spacing.cardGap) * 0.6) {
            // The theme's name in its title face, so a change of the title font shows here as the figure font
            // shows in the score below.
            Text(verbatim: theme.name.isEmpty ? String(localized: "My theme") : theme.name)
                .font(ThemeFonts.font(.title, size: 24, weight: .bold, theme: theme))
                .foregroundStyle(color(c.primaryText))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: label.uppercase ? labelText.uppercased() : labelText)
                .font(ThemeFonts.font(label.isStandard ? .section : label.role, size: label.isStandard ? 17 : 12,
                                      weight: label.isStandard ? .bold : .semibold, theme: theme))
                .tracking(CGFloat(label.tracking))
                .foregroundStyle(tone(label.tone))
            HStack(alignment: .center, spacing: 14) {
                rings
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "72")
                        .font(ThemeFonts.font(.figure, size: 34, weight: .semibold, defaultDesign: .rounded, theme: theme))
                        .foregroundStyle(color(c.primaryText))
                    Text("Charge")
                        .font(ThemeFonts.font(.headline, size: 15, weight: .semibold, theme: theme))
                        .foregroundStyle(color(theme.palette?.chargeLine ?? c.charge))
                    Text("Ready for a hard day.")
                        .font(ThemeFonts.font(.body, size: 13, weight: .regular, theme: theme))
                        .foregroundStyle(color(c.secondaryText))
                    Text("You slept well.")
                        .font(ThemeFonts.font(.caption, size: 11, weight: .regular, theme: theme))
                        .foregroundStyle(color(c.tertiaryText))
                }
                Spacer(minLength: 0)
            }
            .padding(CGFloat(theme.spacing.cardPadding))
            .background(cardShape.fill(color(c.surface)))
            .overlay {
                if theme.card.borderWidth > 0 {
                    cardShape.strokeBorder(Color.white.opacity(theme.card.borderOpacity), lineWidth: CGFloat(theme.card.borderWidth))
                }
            }
            Text("Start")
                .font(ThemeFonts.font(.label, size: 14, weight: .semibold, theme: theme))
                .foregroundStyle(c.onAccent.map(color) ?? Color.white)
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
                .background(Capsule().fill(c.accent.map(color) ?? StrandPalette.accent))
        }
        .padding(.horizontal, CGFloat(theme.spacing.gutter))
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack(alignment: .top) {
                color(c.canvas)
                if let glow = theme.pageGlow {
                    LinearGradient(colors: [color(glow.color).opacity(glow.opacity), color(glow.color).opacity(0)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(maxHeight: .infinity)
                        .scaleEffect(x: 1, y: CGFloat(glow.height), anchor: .top)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: CGFloat(theme.radii.panel), style: .continuous))
        .environment(\.colorScheme, dark ? .dark : .light)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Preview of the theme"))
    }

    private var rings: some View {
        let ring = theme.ring
        let colours = [theme.palette?.chargeLine ?? theme.colors.charge,
                       theme.palette?.effortLine ?? theme.colors.effort,
                       theme.palette?.restLine ?? theme.colors.rest]
        return ZStack {
            ForEach(0..<3, id: \.self) { index in
                let width = CGFloat(7 * ring.thickness)
                let tint = color(colours[index])
                Circle()
                    .stroke(ring.trackOpacity.map { Color.white.opacity($0) } ?? tint.opacity(0.18), lineWidth: width)
                    .padding(CGFloat(index) * 10)
                Circle()
                    .trim(from: 0, to: [0.72, 0.55, 0.84][index])
                    .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: ring.cap == .round ? .round : .butt))
                    .rotationEffect(.degrees(-90))
                    .padding(CGFloat(index) * 10)
            }
        }
        .frame(width: 76, height: 76)
    }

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
