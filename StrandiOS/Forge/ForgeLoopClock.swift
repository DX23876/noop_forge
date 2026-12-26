#if os(iOS)
import SwiftUI
import StrandDesign

/// The frames of a small endless picture (the breathing orb, a beating heart, the AgeLess ring).
///
/// They run only while the picture can be seen, its tab is the open one, the app is active and motion is wanted. While
/// the page scrolls, or while the picture is out of sight, it keeps the pose it has and goes on from there
/// (`HeldClock`), so nothing jumps. `content` gets the loop's own seconds, or nil for the resting picture
/// (Reduce Motion, Low Power Mode, "Reduce motion in NOOP").
struct ForgeLoopClock<Content: View>: View {
    var interval = 1.0 / 30
    @ViewBuilder let content: (Double?) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dashboardIsActive) private var tabIsOpen
    @Environment(\.scenePhase) private var scenePhase
    @ObservedObject private var motion = NoopMotionState.shared
    @ObservedObject private var scrolling = ScoreRingHold.shared
    /// The pages' scroll views do not build lazily, so the picture says itself whether it can be seen.
    @State private var onScreen = true
    @State private var clock = HeldClock()

    var body: some View {
        Group {
            if motion.poseStill(reduceMotion) {
                content(nil)
            } else {
                let held = scrolling.held || !onScreen || !tabIsOpen || scenePhase != .active
                TimelineView(OrganicScoreSchedule(held: held, interval: interval)) { context in
                    content(clock.phase(context.date.timeIntervalSinceReferenceDate, held: held))
                }
            }
        }
        .forgeTracksOnScreen($onScreen)
    }
}
#endif
