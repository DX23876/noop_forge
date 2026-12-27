#if os(iOS)
import SwiftUI

/// One choice out of a few, on one line that scrolls sideways.
struct WaysChipRow: View {
    struct Item: Identifiable {
        let id: String
        let title: String
    }

    /// What is chosen here, for VoiceOver.
    let label: String
    let items: [Item]
    let chosen: String
    let onChoose: (String) -> Void

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items) { item in
                    ForgeChip(title: item.title, prominent: item.id == chosen, tint: ForgeColor.trainingAccent) { onChoose(item.id) }
                        .accessibilityAddTraits(item.id == chosen ? .isSelected : [])
                }
            }
            .frame(minHeight: 44)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: label))
    }
}
#endif
