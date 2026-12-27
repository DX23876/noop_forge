#if os(iOS)
import SwiftUI

/// Where something comes from: a study, a food table, a map. A tap opens its page.
///
/// Analysis migration required: no.
struct ForgeSourceLine: View {
    let name: String
    var url: URL?

    var body: some View {
        if let url {
            Link(destination: url) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    line.underline()
                    Image(systemName: "arrow.up.right").font(ForgeFont.micro).accessibilityHidden(true)
                }
                .foregroundStyle(ForgeColor.secondary)
                .frame(minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .accessibilityHint(Text("Opens in the browser"))
        } else {
            line.foregroundStyle(ForgeColor.secondary)
        }
    }

    private var line: Text { Text("Source: \(name)").font(ForgeFont.caption) }
}
#endif
