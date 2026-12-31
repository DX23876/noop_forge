#if os(iOS)
import SwiftUI
import StrandDesign

/// One answer of several on a private page: a word in a capsule, filled once it is chosen.
///
/// Analysis migration required: no.
struct ForgeChoiceChip: View {
    let title: String
    let isOn: Bool
    /// The colour of the area the chip stands in.
    var tint: Color = ForgeColor.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(verbatim: title).font(ForgeFont.rowLabel)
                .foregroundStyle(isOn ? tint.legibleOnWash(0.18) : ForgeColor.text)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 36)
                .background(Capsule().fill(isOn ? tint.opacity(0.18) : ForgeColor.fill))
                // The finger gets the full height, the eye the capsule.
                .padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The answers under each other as far as they fit, none or one of them chosen.
struct ForgeChoiceChips: View {
    let choices: [(id: String, text: String)]
    @Binding var chosen: String?

    var body: some View {
        ForgeFlowLayout(spacing: 8) {
            ForEach(choices, id: \.id) { choice in
                ForgeChoiceChip(title: choice.text, isOn: chosen == choice.id) { chosen = chosen == choice.id ? nil : choice.id }
            }
        }
        .padding(.vertical, 2)
    }
}
#endif
