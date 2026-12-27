import SwiftUI
import StrandDesign
import StrandCore

/// What belongs to "Start or finish a workout" as the double tap: which sport it starts, what the strap answers, and
/// what the phone can and cannot do from a pocket.
struct DoubleTapWorkoutRows: View {
    /// Empty is "Last used".
    @AppStorage(StrapWorkoutControl.sportKey) private var sport = ""

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            HStack {
                if NoopVisualStyle.skin == .forge {
                    SettingsRowLabel(icon: SettingsIcon("figure.run"), title: Text("Workout it starts"))
                } else {
                    Text("Workout it starts").font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                }
                Spacer()
                Picker("", selection: $sport) {
                    Text("Last used").tag("")
                    ForEach(sports) { Text($0.displayName).tag($0.name) }
                }
                .labelsHidden().fixedSize()
                .settingsMenuTint(classic: StrandPalette.accent)
            }
            note("One buzz: the workout runs. Three buzzes: it is finished. No buzz: nothing happened.")
            note("Tapped by mistake? Double-tap again within 10 seconds. The workout goes on, or the start is taken back. Under a minute is not kept.")
            #if os(iOS)
            note("Your phone records a route from the pocket only if you opened the workout on the phone before: choose it and tap “Start with a double tap”. Otherwise time and heart rate are recorded, and the route begins when you open Forge.")
            #endif
            note("A running strength workout keeps the double tap for its sets.")
        }
    }

    private var sports: [WorkoutCatalog.Sport] { WorkoutCatalog.all.filter { !WorkoutCatalog.isStrength($0.name) } }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(StrandFont.footnote)
            .foregroundStyle(StrandPalette.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
