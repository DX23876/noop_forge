#if os(iOS)
import SwiftUI
import WhoopStore

/// From a workout's map to the map of all ways. Shown under the map of the workout page (W1), and only for a workout that has a way.
///
/// Analysis migration required: no.
struct WorkoutWaysLink: View {
    let row: WorkoutRow
    @State private var route = RouteCheck()

    var body: some View {
        let _ = route.request(row)
        if route.exists {
            ForgeGroup {
                NavigationLink(destination: ForgeWaysPage()) {
                    ForgeRow(systemImage: "map", tint: ForgeColor.trainingAccent, title: String(localized: "All your ways"), plainMark: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
#endif
