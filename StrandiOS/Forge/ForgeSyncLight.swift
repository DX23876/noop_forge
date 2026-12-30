#if os(iOS)
import SwiftUI
import StrandDesign

// Analysis migration required: no. Android's twin is `ForgeSyncLight.kt`.

/// A soft light along the top of the screen while the strap's history is being fetched, on every tab (owner, 2026-12-30),
/// in place of the words that stood in the header. Its colours are the theme's: the accent with sleep's and recovery's.
/// It drifts slowly; with reduced motion or low power it stands still. It says nothing while it is dark, and the strap's
/// page has the sync in words.
struct ForgeSyncLight: View {
    @WatchedStrap(.sync) private var live: LiveState
    @State private var shown = false

    var body: some View {
        let fetching = isFetching
        ZStack {
            if shown { ForgeSyncLightBand().transition(.opacity) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        // The signal drops between two pieces of one history, so the light goes only once it has stayed off.
        .task(id: fetching) {
            if !fetching { try? await Task.sleep(nanoseconds: StrandMotion.syncIndicatorSignalDebounceNanoseconds) }
            guard !Task.isCancelled, shown != fetching else { return }
            withAnimation(.easeInOut(duration: fetching ? 0.8 : 1.6)) { shown = fetching }
        }
    }

    private var isFetching: Bool {
        #if DEBUG
        if DemoSyncHarness.active { return true }
        #endif
        return live.backfilling
    }
}

private struct ForgeSyncLightBand: View {
    @ObservedObject private var motion = NoopMotionState.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drifted = false
    @State private var covered = false

    private static let height: CGFloat = 132

    var body: some View {
        GeometryReader { geo in
            let colors = [ForgeColor.accent, ForgeColor.rest, ForgeColor.charge, ForgeColor.accent]
            // Twice as wide as the screen, so half of it can drift past without an edge.
            LinearGradient(colors: colors + colors.dropFirst(), startPoint: .leading, endPoint: .trailing)
                .frame(width: geo.size.width * 2)
                .offset(x: drifted ? -geo.size.width : 0)
        }
        .frame(height: Self.height)
        .mask(LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.3), location: 0.45), // theme-ok: the light's falloff
                                     .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .forgeCovered($covered)
        // A sync can take many minutes: it stands still behind a sheet and once low power is switched on.
        .onChange(of: covered || motion.poseStill(reduceMotion), initial: true) { _, still in
            if still {
                var stop = Transaction()
                stop.disablesAnimations = true
                withTransaction(stop) { drifted = false }
            } else {
                withAnimation(.linear(duration: 9).repeatForever(autoreverses: false)) { drifted = true }
            }
        }
    }
}
#endif
