#if os(iOS)
import SwiftUI
import StrandDesign

/// A pushed page: the large title, the cards under it, and the title in the bar once it has scrolled away. The frame of
/// every page of round B, so that none of them brings its own margins.
///
/// Analysis migration required: no.
struct ForgePlainPage<Content: View>: View {
    let title: String
    let tab: ForgeTab
    /// Pulling down reads the page again.
    var refresh: (() async -> Void)?
    @ViewBuilder var content: () -> Content
    @State private var scrolledPast = false

    init(title: String, tab: ForgeTab, refresh: (() async -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.tab = tab
        self.refresh = refresh
        self.content = content
    }

    var body: some View {
        if let refresh { page.refreshable { await refresh() } } else { page }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeSpacing.cardGapDetail) {
                ForgeDetailHeader(overline: nil, title: title, scrolledPast: $scrolledPast)
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ForgeSpacing.gutterDetail)
            .padding(.bottom, 32)
        }
        .background(ForgeBackground(tab: tab))
        .forgeDetailBar(title: title, showsTitle: scrolledPast)
    }
}

/// The two buttons of a card: side by side while both fit on one line each, else one under the other. The first is the one
/// to press, the second is quiet.
struct ForgeCardButtons: View {
    let first: String
    var second: String?
    var tint: Color = ForgeColor.accent
    var busy = false
    let onFirst: () -> Void
    var onSecond: () -> Void = {}

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { buttons }
            VStack(spacing: 8) { buttons }
        }
        .disabled(busy)
    }

    @ViewBuilder private var buttons: some View {
        Button(action: onFirst) {
            Text(verbatim: first).font(ForgeFont.calloutStrong).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.noopBordered).noopTint(tint)
        if let second {
            Button(action: onSecond) {
                Text(verbatim: second).font(ForgeFont.text(.callout)).foregroundStyle(ForgeColor.text)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.noopBordered).noopTint(ForgeColor.secondary)
        }
    }
}
#endif
