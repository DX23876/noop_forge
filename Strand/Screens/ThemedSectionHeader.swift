import SwiftUI
import StrandDesign

/// `SectionHeader` for a real section header over a group of cards: under a theme with its own section label
/// (`ThemeSectionLabel`) the title takes that label and the trailing text stays beside it; under the standard label,
/// every older theme and the shipped design, it is exactly `SectionHeader` as before.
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
        if ThemeSectionLabel.active.isStandard {
            SectionHeader(title, overline: overline, trailing: trailing)
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(title).themedSectionLabel(otherwise: StrandFont.headline, color: StrandPalette.textPrimary)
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
