import SwiftUI
import StrandDesign

/// `SectionHeader` for a real section header over a group of cards: the new design writes it as every page's section
/// title (the theme's section label, 20 points) with the trailing text beside it; the shipped design keeps
/// `SectionHeader`. A card's own title stays `SectionHeader`, 17 points.
struct ThemedSectionHeader: View {
    let title: LocalizedStringKey
    var overline: LocalizedStringKey? = nil
    var trailing: String? = nil

    init(_ title: LocalizedStringKey, overline: LocalizedStringKey? = nil, trailing: String? = nil) {
        self.title = title
        self.overline = overline
        self.trailing = trailing
    }

    var body: some View {
        if NoopVisualStyle.skin != .forge {
            SectionHeader(title, overline: overline, trailing: trailing)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(title).themedSectionLabel(otherwise: ThemeFonts.font(.section, style: .title3, defaultWeight: .bold), color: StrandPalette.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing).font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
    }
}
