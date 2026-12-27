#if os(iOS)
import SwiftUI

/// A figure of a way with what it is. Under each other when the text is large.
struct WayFactRow: View {
    let fact: ShownWay.Fact

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                label
                Spacer(minLength: 12)
                value
            }
            VStack(alignment: .leading, spacing: 2) { label; value }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var label: some View { Text(verbatim: fact.label).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
    private var value: some View { Text(verbatim: fact.value).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text) }
}
#endif
