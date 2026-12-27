#if os(iOS)
import SwiftUI
import StrandDesign

/// One thing on the Extras page: its name, one sentence, its switch, and the way in once it is on.
///
/// Analysis migration required: no.
struct ForgeExtraRow: View {
    let symbol: String
    let hue: AppleInspiredColorRole
    let title: String
    let text: String
    @Binding var isOn: Bool
    /// Its page; the figure has none.
    var opens: ForgeRoute?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Toggle(isOn: $isOn) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: symbol).font(ForgeFont.bodyStrong).foregroundStyle(hue.menuColor)
                        .frame(minWidth: 26).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                        Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .tint(ForgeColor.accent)
            .padding(.horizontal, 16).padding(.vertical, 12)
            if isOn, let opens {
                NavigationLink(value: opens) {
                    HStack(spacing: 8) {
                        Text("Open").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                            .accessibilityHidden(true)
                    }
                    .padding(.leading, 54).padding(.trailing, 16)
                    .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Open \(title)"))
            }
        }
    }
}
#endif
