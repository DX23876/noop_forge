import SwiftUI
import StrandDesign

/// The surfaces the journal draws on, set by its host: the iPhone's Forge page hands in its glass card and fill
/// so the journal sits on the same picture and in the same cards as Today; the Mac keeps the plain surfaces.
///
/// Analysis migration required: no.
struct JournalStyle {
    /// The fill of a section card.
    var card: Color = StrandPalette.surfaceRaised
    /// The fill of a tile or control inside a card.
    var fill: Color = StrandPalette.surfaceInset
    /// The fine light edge around a card or row.
    var edge: Color = StrandPalette.hairline
    var cardRadius: CGFloat = 22
    var tileRadius: CGFloat = 16
}

private struct JournalStyleKey: EnvironmentKey {
    static let defaultValue = JournalStyle()
}

extension EnvironmentValues {
    var journalStyle: JournalStyle {
        get { self[JournalStyleKey.self] }
        set { self[JournalStyleKey.self] = newValue }
    }
}

/// One section of the journal in its host's card, with an optional wash of the section's colour from the top.
struct JournalCard<Content: View>: View {
    var wash: Color?
    @ViewBuilder var content: () -> Content
    @Environment(\.journalStyle) private var style

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: style.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 12) { content() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // Today's card: the fill and an optional wash, no rim, so the journal reads as part of the same app.
                ZStack {
                    shape.fill(style.card)
                    if let wash {
                        shape.fill(LinearGradient(colors: [wash.opacity(0.22), wash.opacity(0)],
                                                  startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.7)))
                    }
                }
            }
    }
}

/// No and yes side by side, the chosen one raised: what a tap does is always in view. The host takes an answer
/// back when its chosen side is tapped again (`pick` gets that side), so an unanswered row needs no third mark;
/// VoiceOver reaches the same through a Clear action, which calls `pick(.open)`. A suggestion shows its proposed
/// answer with a dashed edge until it is confirmed.
struct JournalAnswerSwitch: View {
    enum Choice { case no, open, yes }
    let state: Choice
    var suggested = false
    let tint: Color
    let pick: (Choice) -> Void
    @Environment(\.journalStyle) private var style
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 0) {
            segment(.no, symbol: "xmark", label: String(localized: "No"))
            segment(.yes, symbol: "checkmark", label: String(localized: "Yes"))
        }
        .padding(2)
        // A dark well on dark cards; on a light card a faint ink well instead of a grey slab.
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(colorScheme == .dark ? Color.black.opacity(0.22) : StrandPalette.textPrimary.opacity(0.06)))
        .accessibilityElement(children: .contain)
        .accessibilityActions {
            if state != .open && !suggested {
                Button(String(localized: "Clear")) { pick(.open) }
            }
        }
    }

    private func segment(_ choice: Choice, symbol: String, label: String) -> some View {
        let on = state == choice
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { pick(choice) } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: on ? .bold : .medium))
                .foregroundStyle(on ? (choice == .yes ? tint : StrandPalette.textPrimary) : StrandPalette.textSecondary)
                .frame(width: 44, height: 36)
                .background {
                    if on {
                        shape.fill(choice == .yes ? tint.opacity(0.22) : style.fill)
                    }
                }
                .overlay {
                    if on && suggested {
                        shape.strokeBorder(tint.opacity(0.8), style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A drawn face for the mood and tension scales: a ring, two eyes and a mouth whose curve runs from a frown
/// (-1) to a smile (1). Drawn in one line weight, so the five steps read as one set instead of five emoji.
struct JournalFace: Shape {
    /// -1 frown, 0 straight, 1 smile.
    var curve: CGFloat
    /// A wavy mouth for the tense end of the tension scale.
    var wavy = false

    func path(in rect: CGRect) -> Path {
        var p = Path()
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        p.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        let eyeY = c.y - r * 0.22
        for dx in [-r * 0.34, r * 0.34] {
            p.addEllipse(in: CGRect(x: c.x + dx - r * 0.07, y: eyeY - r * 0.07, width: r * 0.14, height: r * 0.14))
        }
        let mouthY = c.y + r * 0.32
        let half = r * 0.40
        p.move(to: CGPoint(x: c.x - half, y: mouthY))
        if wavy {
            p.addCurve(to: CGPoint(x: c.x + half, y: mouthY),
                       control1: CGPoint(x: c.x - half * 0.3, y: mouthY - r * 0.22),
                       control2: CGPoint(x: c.x + half * 0.3, y: mouthY + r * 0.22))
        } else {
            p.addQuadCurve(to: CGPoint(x: c.x + half, y: mouthY),
                           control: CGPoint(x: c.x, y: mouthY + curve * r * 0.34))
        }
        return p
    }
}

/// The glyph for one step of a feeling scale: a drawn face for mood and tension, the battery for energy.
struct JournalScaleGlyph: View {
    let scale: String
    let step: Int
    let color: Color

    var body: some View {
        switch scale {
        case "energy":
            Image(systemName: Self.battery[max(0, min(4, step - 1))])
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(color)
        default:
            let curves: [CGFloat] = JournalTint.lowIsGood.contains(scale) ? [0.9, 0.45, 0, -0.45, -0.9] : [-0.9, -0.45, 0, 0.45, 0.9]
            let i = max(0, min(4, step - 1))
            JournalFace(curve: curves[i], wavy: scale == "tension" && i == 4)
                .stroke(color, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                .frame(width: 22, height: 22)
        }
    }

    private static let battery = ["battery.0percent", "battery.25percent", "battery.50percent",
                                  "battery.75percent", "battery.100percent"]
}
