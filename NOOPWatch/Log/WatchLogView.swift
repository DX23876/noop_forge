import SwiftUI
import StrandDesign

/// Page 2: quick entries (water, caffeine, mood, status, journal, weight) and voice.
struct WatchLogView: View {
    var body: some View { Text("Log") }
}

/// Page 4: Breathe, with Intervals as a sub-page.
struct WatchBreathePage: View {
    var body: some View { WatchBreatheView() }
}

#if DEBUG
enum WatchLogDemo {
    static func view(for key: String) -> AnyView? { nil }
}
#endif
