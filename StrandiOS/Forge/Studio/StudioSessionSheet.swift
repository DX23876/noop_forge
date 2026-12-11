#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// One session opened from the week board (ui-brief.md §4): its day, its length and its content in the editor of its
// kind. Done hands the edited session back; the plan page writes it as that week's override and the validator judges
// it like any other change. Remove leaves a rest day.
//
// Analysis migration required: no.

struct StudioSessionSheet: View {
    @State var session: StudioSession
    let detailed: Bool
    let exercises: [TrainingExercise]
    var onSave: (StudioSession) -> Void
    var onRemove: () -> Void
    var onStart: ((StudioSession) -> Void)? = nil
    /// The plan's setup, for swaps; nil offers none.
    var setup: StudioSetup? = nil
    /// A swap for every week of the plan.
    var onSwapWholePlan: ((StudioExercise, StudioSwapChoice) -> Void)? = nil
    var onRate: ((String, Bool) -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .scrollContentBackground(.hidden)
                .background(ForgeColor.canvas.ignoresSafeArea())
                .navigationTitle(StudioSessionText.title(session))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(String(localized: "Cancel")) { dismiss() }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done")) { onSave(session); dismiss() }
                            .fontWeight(.semibold)
                    }
                }
                .safeAreaInset(edge: .bottom) { actions }
        }
    }

    @ViewBuilder private var content: some View {
        switch session.content {
        case .strength:
            StudioStrengthEditor(session: $session, detailed: detailed, exercises: exercises, setup: setup,
                                 onSwapWholePlan: onSwapWholePlan, onRate: onRate)
                .safeAreaInset(edge: .top) { header }
        case .endurance:
            StudioEnduranceEditor(session: $session, detailed: detailed)
                .safeAreaInset(edge: .top) { header }
        case .mobility(let drills):
            List {
                Section { dayAndLength }
                Section(String(localized: "Drills")) {
                    ForEach(Array(drills.enumerated()), id: \.offset) { _, drill in
                        HStack {
                            Text(StudioDrillText.name(drill, exerciseName: exerciseName))
                            Spacer()
                            Text(StudioDrillText.dose(drill)).foregroundStyle(ForgeColor.secondary).monospacedDigit()
                        }
                    }
                    .onDelete { offsets in
                        var copy = drills
                        copy.remove(atOffsets: offsets)
                        session.content = .mobility(copy)
                    }
                }
            }
        default:
            List { Section { dayAndLength } }
        }
    }

    /// Day and length above the kind's editor.
    private var header: some View {
        VStack(spacing: 0) { dayAndLength }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(ForgeColor.canvas)
    }

    private var dayAndLength: some View {
        VStack(spacing: 10) {
            HStack {
                Text(String(localized: "Day"))
                Spacer()
                Picker(String(localized: "Day"), selection: $session.weekday) {
                    ForEach(TrainingWeekday.allCases, id: \.self) { Text(StudioWeekdayText.name($0)).tag($0) }
                }
                .labelsHidden()
                .tint(ForgeColor.tabTint(.training))
            }
            if !isEndurance {
                Stepper(value: $session.minutes, in: 10...240, step: 5) {
                    HStack {
                        Text(String(localized: "Length"))
                        Spacer()
                        Text(String(localized: "\(session.minutes) min")).monospacedDigit()
                            .foregroundStyle(ForgeColor.secondary)
                    }
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 12) {
            Button(role: .destructive) { onRemove(); dismiss() } label: {
                Label(String(localized: "Remove"), systemImage: "trash")
                    .frame(maxWidth: .infinity).padding(.vertical, 12)
            }
            .buttonStyle(.bordered)
            if let onStart, isEndurance {
                Button { onStart(session); dismiss() } label: {
                    Label(String(localized: "Start guided"), systemImage: "play.fill")
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(StudioKind.tint(session.family))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    private var isEndurance: Bool { if case .endurance = session.content { return true } else { return false } }

    private func exerciseName(_ id: String) -> String { exercises.first { $0.id == id }?.title ?? id }
}

enum StudioDrillText {
    static func name(_ d: StudioDrill, exerciseName: (String) -> String) -> String {
        if let id = d.exerciseId { return exerciseName(id) }
        return d.key.map { $0.replacingOccurrences(of: "-", with: " ").capitalized } ?? String(localized: "Drill")
    }

    static func dose(_ d: StudioDrill) -> String {
        let time = d.seconds >= 60 ? String(localized: "\(d.seconds / 60) min") : String(localized: "\(d.seconds) s")
        let side = d.perSide ? String(localized: " per side") : ""
        return d.rounds > 1 ? "\(d.rounds) × \(time)\(side)" : "\(time)\(side)"
    }
}
#endif
