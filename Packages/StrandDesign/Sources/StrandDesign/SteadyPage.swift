import SwiftUI

/// Keeps a page as it is while its parent is rebuilt.
///
/// SwiftUI cannot compare closures, so a page that takes actions (`onProfile: { ... }`) is rebuilt every time its parent
/// is, also while another tab covers it. The page still follows everything it observes itself: its settings, its models,
/// its environment.
///
/// Only for a page whose inputs stay the same for its lifetime: the content of the first build is kept. An action may read
/// the parent's `@State`, settings and services, which are looked up when it runs; a plain value of the parent inside an
/// action would stay the first one.
///
/// Analysis migration required: no.
public struct SteadyPage<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View { Kept(content: content).equatable() }

    private struct Kept: View, Equatable {
        let content: Content
        nonisolated static func == (lhs: Kept, rhs: Kept) -> Bool { true }
        var body: some View { content }
    }
}
