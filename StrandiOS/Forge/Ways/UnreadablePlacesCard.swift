#if os(iOS)
import SwiftUI
import StrandCore

/// A place that is stored but cannot be read. Nothing is shared while it is there, so it is named and can be removed.
struct UnreadablePlacesCard: View {
    let ids: [String]
    let onDelete: (String) -> Void
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: WayText.refusal(.unreadable).words).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            ForEach(ids, id: \.self) { id in
                ForgeCardButtons(first: String(localized: "Delete"), second: String(localized: "Try again"), tint: ForgeColor.destructive, onFirst: { onDelete(id) }, onSecond: onRetry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}
#endif
