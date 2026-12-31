#if os(iOS)
import SwiftUI

/// One way in a list: its outline, what it is, and the way to its page.
struct WayRow: View {
    let way: ShownWay
    var isFavourite = false
    /// How far it starts from the wearer, where the list is sorted by that.
    var away: String?

    var body: some View {
        NavigationLink { page } label: {
            HStack(spacing: 12) {
                WayShape(line: way.line).frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: way.title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text(verbatim: way.summary).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    if let away { Text(verbatim: away).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                    if let taken = way.taken { Text(verbatim: taken).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if isFavourite { Image(systemName: "star.fill").font(.system(.footnote)).foregroundStyle(ForgeColor.trainingAccent).accessibilityLabel(Text("Favorite")) }
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var page: some View {
        if let id = way.plannedId { PlannedWayPage(id: id, way: way) } else { WayPage(way: way) }
    }
}
#endif
