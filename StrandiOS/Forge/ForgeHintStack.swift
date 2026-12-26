#if os(iOS)
import SwiftUI
import StrandCore

/// The hints above Today's rings (usability round, 2026-12-26): every warning and the first other hint that has something
/// to say stand in full, the rest waits behind "2 more hints" (`HintFold`), so a new wearer's first day does not open on
/// four cards. Every hint decides for itself whether it is there; this view only measures which ones are.
struct ForgeHintStack: View {
    /// In the order they matter; the first `warnings` of them never wait.
    let hints: [AnyView]
    let warnings: Int
    @State private var present: Set<Int> = []
    @State private var expanded = false

    var body: some View {
        let shown = HintFold.shown(present: present, warnings: warnings)
        let waiting = present.count - shown.count
        VStack(alignment: .leading, spacing: 0) {
            ForEach(hints.indices, id: \.self) { i in
                let shows = expanded || shown.contains(i) || present.isEmpty
                VStack(alignment: .leading, spacing: 0) { hints[i] }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    // Measured before it is folded away, so a waiting hint still says that it is there.
                    .onGeometryChange(for: Bool.self) { $0.size.height > 1 } action: { there in
                        if there { present.insert(i) } else { present.remove(i) }
                    }
                    .padding(.bottom, present.contains(i) && shows ? ForgeSpacing.cardGap : 0)
                    .frame(height: shows ? nil : 0, alignment: .top)
                    .clipped()
                    .opacity(shows ? 1 : 0)
                    .accessibilityHidden(!shows)
                    .allowsHitTesting(shows)
            }
            if waiting > 0 {
                Button { withAnimation(.snappy) { expanded.toggle() } } label: {
                    HStack(spacing: 6) {
                        Text(expanded ? "Show less" : waiting == 1 ? "1 more hint" : "\(waiting) more hints")
                        Image(systemName: "chevron.down").rotationEffect(.degrees(expanded ? 180 : 0)).accessibilityHidden(true)
                    }
                    .font(ForgeFont.captionStrong).foregroundStyle(ForgeColor.secondary)
                    .frame(minHeight: 44).contentShape(Rectangle())
                    .padding(.vertical, -8)
                }
                .buttonStyle(.plain)
                .legibleOnPhoto()
            }
        }
        // Each hint brings the page's gap itself, so the stack takes none: with nothing to say it leaves no hole.
        .padding(.bottom, waiting > 0 ? 0 : -ForgeSpacing.cardGap)
    }
}
#endif
