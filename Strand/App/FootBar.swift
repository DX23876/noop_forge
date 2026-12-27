import SwiftUI

/// The bars pages hold at the foot of a tab ("Add food", "Mark all read", the coach's writing line). A theme with a fade
/// above the tab bar (`ForgeTabBarFade`) draws it over the whole stack, so it drew over those buttons too and left them
/// half black with a label nobody could read (photo round 2026-12-27). While one stands there the fade stays below it.
///
/// One per tab, handed down in the environment; a page says so with `footBar()` on the bar itself.
@MainActor
final class FootBars: ObservableObject {
    @Published fileprivate(set) var standing: Set<UUID> = []

    var isEmpty: Bool { standing.isEmpty }
}

private struct FootBarsKey: EnvironmentKey {
    static let defaultValue: FootBars? = nil
}

extension EnvironmentValues {
    var footBars: FootBars? {
        get { self[FootBarsKey.self] }
        set { self[FootBarsKey.self] = newValue }
    }
}

private struct FootBar: ViewModifier {
    @Environment(\.footBars) private var bars
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { bars?.standing.insert(id) }
            .onDisappear { bars?.standing.remove(id) }
    }
}

extension View {
    /// Marks a bar a page holds above the tab bar, so the theme's fade does not darken it.
    func footBar() -> some View { modifier(FootBar()) }
}
