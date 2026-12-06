import SwiftUI
import StrandDesign

/// Page 1: today's rings, live heart rate and tiles; each opens its detail page.
struct WatchTodayView: View {
    var body: some View { WatchGlanceView() }
}

#if DEBUG
enum WatchTodayDemo {
    static func seedIfNeeded() {}
    static func view(for key: String) -> AnyView? { nil }
}
#endif
