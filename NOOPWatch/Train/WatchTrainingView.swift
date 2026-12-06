import SwiftUI
import StrandDesign

/// Page 3: planned today, routines, cardio, free strength, and the phone's live session (companion mode).
struct WatchTrainingView: View {
    var body: some View { WatchWorkoutView() }
}

#if DEBUG
enum WatchTrainingDemo {
    static func seedIfNeeded() {}
    static func view(for key: String) -> AnyView? { nil }
}
#endif
