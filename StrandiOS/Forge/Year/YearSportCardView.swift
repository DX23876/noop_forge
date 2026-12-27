#if os(iOS)
import SwiftUI
import StrandDesign

/// One card of the year: the photo with its figure in the quiet half, under it the drawing.
///
/// Analysis migration required: no.
struct YearSportCardView: View {
    let card: YearSportDeck.Card
    @State private var all = false
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            if hasDrawing {
                VStack(alignment: .leading, spacing: 16) {
                    YearSportDrawing(card: card, limit: all ? .max : 5)
                    if card.rows.count > 5 {
                        Button { all.toggle() } label: {
                            Text(verbatim: all ? String(localized: "Show less") : String(localized: "Show all \(card.rows.count)"))
                                .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                                .frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(ForgeSpacing.cardPadding)
            }
        }
        .forgeCard(padding: 0)
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
    }

    private var hasDrawing: Bool { card.chart != nil || !card.grid.isEmpty || !card.rows.isEmpty }

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: card.title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto)
                .accessibilityAddTraits(.isHeader)
            if let value = card.value {
                Text.figure(value, font: ForgeFont.figure(40), unitFont: ForgeFont.unit(figure: 40), unitColor: ForgeColor.onDarkPhotoSecondary)
                    .foregroundStyle(ForgeColor.onDarkPhoto).minimumScaleFactor(0.6)
            }
            if let aside = card.aside { Text(verbatim: aside).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto) }
            ForEach(Array(card.figures.enumerated()), id: \.offset) { _, figure in
                VStack(alignment: .leading, spacing: 0) {
                    Text.figure(figure.value, font: ForgeFont.figure(28), unitFont: ForgeFont.unit(figure: 28), unitColor: ForgeColor.onDarkPhotoSecondary)
                        .foregroundStyle(ForgeColor.onDarkPhoto)
                    Text(verbatim: figure.label).font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
                }
                .accessibilityElement(children: .combine)
            }
            if let line = card.line { Text(verbatim: line).font(ForgeFont.body).foregroundStyle(ForgeColor.onDarkPhoto) }
            if let before = card.before {
                Text(verbatim: "\(before.label): \(before.value)").font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        // The words keep to the quiet left side; with very large text they need the whole width.
        .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 230, alignment: .leading)
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 250, alignment: .topLeading)
        .background { YearSportPhoto(name: card.photo) }
        .clipped()
    }
}

/// A card as a picture to share, always drawn dark and at one text size. It is built from the shared year only, so what may
/// not leave the phone is not in it.
struct YearSportPicture: View {
    let deck: YearSportDeck
    let card: YearSportDeck.Card
    let format: ForgePictureFormat

    /// Only the first few rows fit; a drawing stands on the tall picture alone.
    private var drawn: Bool { format == .tall && (card.chart != nil || !card.grid.isEmpty || !card.rows.isEmpty) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            words
                .padding(20)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: format == .tall && !drawn ? .bottomLeading : .topLeading)
                .background { YearSportPhoto(name: card.photo, fromBelow: format == .tall && !drawn) }
                .clipped()
            if drawn {
                YearSportDrawing(card: card, limit: 3, height: 116)
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
            HStack {
                Text(verbatim: card.id == "cover" ? "" : deck.title)
                Spacer(minLength: 8)
                Text(verbatim: "NOOP Forge")
            }
            .font(ForgeFont.fixed(12, .medium)).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
            .padding(.horizontal, 20).padding(.vertical, 12)
        }
        .frame(width: format.size.width, height: format.size.height)
        .background(ForgeColor.guidedStage)
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: card.title).font(ForgeFont.fixed(17, .semibold))
            if let value = card.value { figure(value, 44).lineLimit(2).minimumScaleFactor(0.5) }
            if let aside = card.aside { Text(verbatim: aside).font(ForgeFont.fixed(17, .semibold)) }
            if !card.figures.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), alignment: .leading), GridItem(.flexible(), alignment: .leading)], alignment: .leading, spacing: 10) {
                    ForEach(Array(card.figures.enumerated()), id: \.offset) { _, f in
                        VStack(alignment: .leading, spacing: 0) {
                            figure(f.value, 28).lineLimit(1).minimumScaleFactor(0.6)
                            Text(verbatim: f.label).font(ForgeFont.fixed(13)).opacity(0.8).lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
            }
            if let line = card.line { Text(verbatim: line).font(ForgeFont.fixed(14)).opacity(0.9).lineLimit(3) }
        }
        .foregroundStyle(ForgeColor.onDarkPhoto)
        .frame(maxWidth: card.figures.isEmpty ? 220 : .infinity, alignment: .leading)
    }

    private func figure(_ value: String, _ size: CGFloat) -> Text {
        Text.figure(value, font: ForgeFont.fixed(size, .semibold, design: .rounded).monospacedDigit(), unitFont: ForgeFont.fixed(size / 2, design: .rounded),
                    unitColor: ForgeColor.onDarkPhotoSecondary)
    }
}
#endif
