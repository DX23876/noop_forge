#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// One own way for a session: its outline, length, climb and time, why it fits, and how far off it starts.
struct FittingWayRow: View {
    @FollowsSettings private var followed
    let suggestion: OwnRoutes.Suggestion
    let way: SessionWay

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WayRow(way: shown)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: RouteSuggestionText.why(suggestion, way).words)
                if let away = suggestion.awayM { Text("Starts \(RaceUnits.distance(away)) from you") }
            }
            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, 76).padding(.trailing, 16).padding(.bottom, 12)
        }
    }

    private var shown: ShownWay { ShownWay(suggestion, way: way) }
}
#endif
