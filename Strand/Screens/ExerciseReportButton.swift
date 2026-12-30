import SwiftUI
import StrandDesign
import StrandTraining

/// The way to say that an exercise is wrong: the problem report with the exercise named in it. The wearer writes and sends it;
/// nothing goes out by itself.
///
/// Analysis migration required: no.
struct ExerciseReportButton: View {
    let exercise: TrainingExercise
    @StateObject private var reports = ProjectReportModel()
    @State private var isOpen = false

    var body: some View {
        Button {
            let name = ExerciseNameText.title(exercise)
            reports.draft = String(localized: "Exercise: \(name) (\(exercise.id))") + "\n"
            isOpen = true
        } label: {
            Text("Something wrong with this exercise?").font(StrandFont.subhead.weight(.semibold))
                .foregroundStyle(StrandPalette.textSecondary)
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isOpen) {
            NavigationStack {
                ReportProblemView(model: reports)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { isOpen = false } } }
            }
            .task { await reports.load() }
        }
    }
}
