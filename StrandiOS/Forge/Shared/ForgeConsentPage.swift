#if os(iOS)
import SwiftUI
import StrandDesign

/// The page before something is switched on that a person should know about first: what happens, who gets what, how to take
/// it back, and one yes. Who shows it keeps the answer where the matter itself lives (`PastWeather`, the sober counter's
/// notice, the cycle's), never here.
///
/// Analysis migration required: no.
struct ForgeConsentPage: View {
    struct Point: Identifiable {
        let symbol: String
        let text: String
        var id: String { text }
    }

    let title: String
    let text: String
    /// What it means one by one: what is asked for, who sees it, how much.
    var points: [Point] = []
    /// A study or service with its page.
    var source: (name: String, url: URL)?
    /// Further ones, where a single page does not carry every sentence.
    var moreSources: [(name: String, url: URL)] = []
    let yes: String
    var no = String(localized: "No, thanks")
    /// Where the yes can be taken back.
    var takenBack: String?
    var tint: Color = ForgeColor.accent
    var onYes: () -> Void
    var onNo: () -> Void
    @State private var scrolledPast = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgeDetailHeader(overline: nil, title: title, scrolledPast: $scrolledPast)
                Text(verbatim: text).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(points) { point in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Image(systemName: point.symbol).font(ForgeFont.rowLabel).foregroundStyle(tint.legibleText)
                            .frame(minWidth: 24).accessibilityHidden(true)
                        Text(verbatim: point.text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                if let source { ForgeSourceLine(name: source.name, url: source.url) }
                ForEach(moreSources, id: \.url) { ForgeSourceLine(name: $0.name, url: $0.url) }
                if let takenBack {
                    Text(verbatim: takenBack).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(ForgeSpacing.gutterDetail)
        }
        .safeAreaInset(edge: .bottom) {
            ForgeCardButtons(first: yes, second: no, tint: tint, onFirst: onYes, onSecond: onNo)
                .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 12)
                .background(ForgeColor.canvas)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .forgeDetailBar(title: title, showsTitle: scrolledPast)
    }
}
#endif
