import SwiftUI
import UIKit
import WatchKit
import StrandDesign
import StrandTraining
import StrandWatchLink

// MARK: - Strength on the wrist
//
// Pages, left to right as in Apple's Workout app: controls, the set logger (or the rest), how the
// exercise is done, the exercise list, Now Playing. The logger is one screen without scrolling, so the
// Digital Crown always turns the number on the card: pick weight or reps with a tap, dial it, "Set done".

struct WatchStrengthSessionView: View {
    let model: WatchStrengthSessionModel
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            WatchStrengthControlsPage(model: model, onAction: { page = 1 }).tag(0)
            WatchStrengthLoggerPage(model: model).tag(1)
            WatchStrengthMediaPage(model: model).tag(2)
            WatchStrengthExerciseListPage(model: model, onSelect: { page = 1 }).tag(3)
            WatchNowPlayingPage().tag(4)
        }
        .tabViewStyle(.page)
        .toolbar(.hidden, for: .navigationBar)
        .watchCanvas()
    }
}

// MARK: Logger

struct WatchStrengthLoggerPage: View {
    let model: WatchStrengthSessionModel
    @Environment(WatchWorkoutSession.self) private var workout
    @State private var field: WatchStrengthSessionModel.Field = .weight

    var body: some View {
        Group {
            if let rest = model.activeRest {
                WatchRestView(model: model, timer: rest)
            } else if let focus = model.position {
                card(focus)
            } else if model.draft?.exercises.isEmpty ?? true {
                emptyState
            } else {
                allDone
            }
        }
        .padding(.horizontal, 2)
        .watchCanvas()
    }

    private func card(_ focus: WatchStrengthSessionModel.Focus) -> some View {
        let fields = model.fields(forExercise: focus.exercise)
        let selected = fields.contains(field) ? field : (fields.first ?? .reps)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(model.title(ofExercise: focus.exercise))
                    .font(ForgeWatchPalette.Font.label)
                    .foregroundStyle(ForgeWatchPalette.training)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 2)
                if let bpm = workout.bpm {
                    Label(String(bpm), systemImage: "heart.fill")
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.heart)
                        .watchDimmable(hides: true)
                }
            }
            Text(progressLine(focus))
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .lineLimit(1)
                .padding(.top, -4)
            // The field being set is the screen's one big number; the Crown turns it.
            WatchCrownStepper(
                value: Binding(get: { model.startValue(selected, at: focus) },
                               set: { model.setValue($0, for: selected, at: focus) }),
                range: model.range(selected), step: model.step(selected), color: ForgeWatchPalette.training,
                unit: Self.unit(selected, pounds: model.pounds), prominent: true,
                format: { value in
                    model.value(selected, at: focus) == nil ? "–" : Self.text(selected, value)
                })
                .id("\(focus.exercise)-\(focus.set)-\(selected.rawValue)")
            // The set's other fields: tap one to put it under the Crown.
            HStack(spacing: 4) {
                ForEach(fields) { f in chip(f, focus: focus, selected: f == selected) }
            }
            Button {
                model.completeCurrentSet()
            } label: {
                Label("Set done", systemImage: "checkmark")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.watchAction(ForgeWatchPalette.training))
            .watchPrimaryHandGesture()
            .disabled(model.isPaused)
            if let last = model.lastTime(focus) {
                Text("Last time: \(WatchTrainFormat.setLine(last, pounds: model.pounds))")
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .watchDimmable(hides: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: focus) { _, _ in field = fields.first ?? .reps }
    }

    /// "Set 2 · 1/4", with "Paused" or "Superset" when they apply.
    private func progressLine(_ focus: WatchStrengthSessionModel.Focus) -> String {
        var parts = [model.label(focus),
                     "\(model.completedCount(ofExercise: focus.exercise))/\(model.draft?.exercises[focus.exercise].sets.count ?? 0)"]
        if model.draft?.exercises[focus.exercise].supersetId != nil { parts.append(String(localized: "Superset")) }
        if model.isPaused { parts.append(String(localized: "Paused")) }
        return parts.joined(separator: " · ")
    }

    private func chip(_ f: WatchStrengthSessionModel.Field, focus: WatchStrengthSessionModel.Focus,
                      selected: Bool) -> some View {
        Button {
            field = f
        } label: {
            // Value first and larger, unit after it on the same baseline: one line, so a tall card can
            // never squeeze the number below its unit.
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(model.value(f, at: focus).map { Self.text(f, $0) } ?? "–")
                    .font(ForgeWatchPalette.Font.label)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                Text(Self.unit(f, pounds: model.pounds))
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(selected ? ForgeWatchPalette.training : ForgeWatchPalette.secondaryText)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(selected ? ForgeWatchPalette.tileRaised : ForgeWatchPalette.tile, in: Capsule())
            .overlay(Capsule().strokeBorder(selected ? ForgeWatchPalette.training : .clear, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
    }

    static func text(_ field: WatchStrengthSessionModel.Field, _ value: Double) -> String {
        switch field {
        case .weight, .rpe, .distance: return TrainingWeightDisplay.trim(value)
        case .reps, .left, .right: return String(Int(value.rounded()))
        case .seconds: return WatchTrainFormat.clock(value)
        }
    }

    static func unit(_ field: WatchStrengthSessionModel.Field, pounds: Bool) -> String {
        switch field {
        case .weight: return WatchTrainFormat.weightUnit(pounds: pounds)
        case .reps: return String(localized: "reps")
        case .left: return String(localized: "left")
        case .right: return String(localized: "right")
        case .seconds: return String(localized: "time")
        case .distance: return String(localized: "m")
        case .rpe: return String(localized: "RPE")
        }
    }

    private var emptyState: some View {
        VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            Image(systemName: "dumbbell.fill")
                .font(.title2)
                .foregroundStyle(ForgeWatchPalette.training)
            Text("Add an exercise to start logging.")
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
                .multilineTextAlignment(.center)
            NavigationLink {
                WatchExercisePickerView(model: model)
            } label: {
                Label("Add exercise", systemImage: "plus").frame(maxWidth: .infinity)
            }
            .buttonStyle(.watchAction(ForgeWatchPalette.training))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var allDone: some View {
        VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            Image(systemName: "checkmark.circle.fill")
                .font(.title)
                .foregroundStyle(ForgeWatchPalette.positive)
            Text("Every set is done")
                .font(ForgeWatchPalette.Font.value)
                .foregroundStyle(ForgeWatchPalette.primaryText)
            NavigationLink {
                WatchStrengthFinishView(model: model)
            } label: {
                Text("Finish").frame(maxWidth: .infinity)
            }
            .buttonStyle(.watchAction(ForgeWatchPalette.training))
            .watchPrimaryHandGesture()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: Rest

struct WatchRestView: View {
    let model: WatchStrengthSessionModel
    let timer: WorkoutTimerState
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = WorkoutTimerCoordinator.remaining(timer, now: Int(context.date.timeIntervalSince1970))
            let total = max(1, timer.endsAtTs - timer.startedAtTs)
            VStack(spacing: 6) {
                ZStack {
                    WatchRing(fraction: Double(remaining) / Double(total), color: ForgeWatchPalette.rest)
                    VStack(spacing: 0) {
                        (timer.kind == .restPause ? Text("Rest-pause") : Text("Rest"))
                            .font(ForgeWatchPalette.Font.label)
                            .foregroundStyle(ForgeWatchPalette.rest)
                        Text(WatchTrainFormat.clock(TimeInterval(remaining)))
                            .font(ForgeWatchPalette.Font.hero)
                            .foregroundStyle(ForgeWatchPalette.primaryText)
                            .monospacedDigit()
                            .minimumScaleFactor(0.6)
                            .contentTransition(.numericText(countsDown: true))
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(4)
                HStack(spacing: 4) {
                    Button { model.adjustRest(by: -15) } label: { Text(verbatim: "−15").frame(width: 34) }
                        .buttonStyle(.watchAction(ForgeWatchPalette.primaryText, filled: false))
                        .accessibilityLabel(Text("15 seconds less"))
                    Button { model.skipRest() } label: { Text("Skip").frame(maxWidth: .infinity) }
                        .buttonStyle(.watchAction(ForgeWatchPalette.rest))
                        .watchPrimaryHandGesture()
                    Button { model.adjustRest(by: 15) } label: { Text(verbatim: "+15").frame(width: 34) }
                        .buttonStyle(.watchAction(ForgeWatchPalette.primaryText, filled: false))
                        .accessibilityLabel(Text("15 seconds more"))
                }
                .watchDimmable(hides: true)
                if let next = model.position {
                    Text("Up next: \(model.title(ofExercise: next.exercise)) · \(model.label(next))")
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .watchDimmable(hides: true)
                }
            }
        }
    }
}

// MARK: Controls

struct WatchStrengthControlsPage: View {
    let model: WatchStrengthSessionModel
    var onAction: () -> Void

    var body: some View {
        let columns = [GridItem(.flexible()), GridItem(.flexible())]
        ScrollView {
            LazyVGrid(columns: columns, spacing: ForgeWatchPalette.Metrics.spacing) {
                NavigationLink {
                    WatchStrengthFinishView(model: model)
                } label: {
                    tile(String(localized: "End"), symbol: "xmark", color: ForgeWatchPalette.negative)
                }
                .buttonStyle(.bordered)
                .tint(ForgeWatchPalette.negative)
                if model.isPaused {
                    button(String(localized: "Resume"), symbol: "play.fill", color: ForgeWatchPalette.positive) {
                        model.togglePause()
                        onAction()
                    }
                } else {
                    button(String(localized: "Pause"), symbol: "pause.fill", color: ForgeWatchPalette.caution) {
                        model.togglePause()
                    }
                }
                button(String(localized: "Add set"), symbol: "plus", color: ForgeWatchPalette.training) {
                    model.addSet()
                    onAction()
                }
                if model.dropSetOrigin != nil {
                    button(String(localized: "Drop set"), symbol: "arrow.down.right", color: ForgeWatchPalette.effort) {
                        model.addDropSet()
                        onAction()
                    }
                }
                button(String(localized: "Skip exercise"), symbol: "forward.end.fill",
                       color: ForgeWatchPalette.secondaryText) {
                    model.skipExercise()
                    onAction()
                }
                NavigationLink {
                    WatchExercisePickerView(model: model)
                } label: {
                    tile(String(localized: "Add exercise"), symbol: "text.badge.plus", color: ForgeWatchPalette.training)
                }
                .buttonStyle(.bordered)
                .tint(ForgeWatchPalette.training)
                button(String(localized: "Lock"), symbol: "drop.fill", color: ForgeWatchPalette.hydration) {
                    WKInterfaceDevice.current().enableWaterLock()
                }
            }
            .padding(.horizontal, 2)
        }
        .watchCanvas()
    }

    private func tile(_ title: String, symbol: String, color: Color) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.title3)
            Text(title)
                .font(ForgeWatchPalette.Font.caption)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(color)
        .frame(maxWidth: .infinity, minHeight: 52)
    }

    private func button(_ title: String, symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) { tile(title, symbol: symbol, color: color) }
            .buttonStyle(.bordered)
            .tint(color)
    }
}

// MARK: Exercise list

struct WatchStrengthExerciseListPage: View {
    let model: WatchStrengthSessionModel
    var onSelect: () -> Void

    var body: some View {
        List {
            if let draft = model.draft {
                ForEach(Array(draft.exercises.enumerated()), id: \.element.id) { index, exercise in
                    Button {
                        model.select(exercise: index)
                        onSelect()
                    } label: {
                        row(index: index, exercise: exercise, current: model.position?.exercise == index)
                    }
                }
            }
            NavigationLink {
                WatchExercisePickerView(model: model)
            } label: {
                Label("Add exercise", systemImage: "plus")
                    .foregroundStyle(ForgeWatchPalette.training)
            }
        }
        .watchCanvas()
    }

    private func row(index: Int, exercise: NativeWorkoutExercise, current: Bool) -> some View {
        let done = model.completedCount(ofExercise: index)
        let total = exercise.sets.count
        return HStack(spacing: ForgeWatchPalette.Metrics.spacing) {
            ZStack {
                WatchRing(fraction: total == 0 ? nil : Double(done) / Double(total),
                          color: done == total && total > 0 ? ForgeWatchPalette.positive : ForgeWatchPalette.training,
                          lineWidth: ForgeWatchPalette.Metrics.ringLineSmall)
                if done == total && total > 0 {
                    Image(systemName: "checkmark")
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.positive)
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.title(ofExercise: index))
                    .font(ForgeWatchPalette.Font.label)
                    .foregroundStyle(current ? ForgeWatchPalette.training : ForgeWatchPalette.primaryText)
                    .lineLimit(2)
                Text("\(done)/\(total) sets")
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.secondaryText)
                if exercise.supersetId != nil {
                    Text("Superset")
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.effort)
                }
            }
        }
    }
}

// MARK: Exercise media

struct WatchStrengthMediaPage: View {
    let model: WatchStrengthSessionModel

    var body: some View {
        if let draft = model.draft, let index = model.position?.exercise ?? draft.exercises.indices.first {
            WatchExerciseMediaView(exerciseId: draft.exercises[index].exerciseId,
                                   definition: model.definition(ofExercise: index))
        } else {
            Text("No exercise yet")
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.tertiaryText)
                .watchCanvas()
        }
    }
}

/// The exercise's animation from the media pack (JPEG frames cycled in a TimelineView), or, without
/// one, the muscles it works.
struct WatchExerciseMediaView: View {
    @Environment(WatchLink.self) private var link
    @Environment(\.isLuminanceReduced) private var isLuminanceReduced
    let exerciseId: String
    let definition: TrainingExercise?
    @State private var frames: [UIImage] = []

    var body: some View {
        VStack(spacing: 4) {
            if frames.isEmpty {
                Image(systemName: "figure.strengthtraining.traditional")
                    .font(.system(size: 40))
                    .foregroundStyle(ForgeWatchPalette.training)
                    .frame(maxHeight: .infinity)
            } else {
                let duration = max(0.05, link.mediaManifest?.items.first { $0.exerciseId == exerciseId }?.frameDuration ?? 0.1)
                TimelineView(.animation(minimumInterval: duration, paused: isLuminanceReduced)) { context in
                    let index = Int(context.date.timeIntervalSinceReferenceDate / duration) % frames.count
                    Image(uiImage: frames[max(0, min(frames.count - 1, index))])
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner, style: .continuous))
                }
            }
            Text(definition?.title ?? exerciseId)
                .font(ForgeWatchPalette.Font.label)
                .foregroundStyle(ForgeWatchPalette.primaryText)
                .lineLimit(2)
                .multilineTextAlignment(.center)
            if let muscles = muscleLine {
                Text(verbatim: muscles)
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.secondaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .watchCanvas()
        .task(id: exerciseId) { await loadFrames() }
    }

    /// The catalogue's names for the muscles worked, primary first.
    private var muscleLine: String? {
        guard let definition else { return nil }
        let ids = [definition.primaryMuscleId].compactMap { $0 } + definition.secondaryMuscleIds
        let names = ids.compactMap { id in TrainingMuscleCatalog.all.first { $0.id == id }?.name }
        return names.isEmpty ? nil : names.prefix(3).joined(separator: " · ")
    }

    private func loadFrames() async {
        guard let url = link.mediaURL(forExercise: exerciseId) else {
            frames = []
            return
        }
        let data: [Data] = await Task.detached(priority: .utility) { () -> [Data] in
            guard let file = try? Data(contentsOf: url) else { return [] }
            return (try? WatchMediaFrames.decode(file)) ?? []
        }.value
        frames = data.compactMap { UIImage(data: $0) }
    }
}

// MARK: Adding an exercise

struct WatchExercisePickerView: View {
    let model: WatchStrengthSessionModel
    @Environment(WatchLink.self) private var link
    @Environment(\.dismiss) private var dismiss
    @State private var choices: [TrainingExercise] = []

    var body: some View {
        List(choices) { exercise in
            Button {
                model.addExercise(exercise)
                dismiss()
            } label: {
                Text(exercise.title)
                    .font(ForgeWatchPalette.Font.label)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
            }
        }
        .navigationTitle(Text("Add exercise"))
        .task {
            // The wearer's own exercises; before the first training pack, the bundled catalogue.
            let own = link.trainingPack?.exercises ?? []
            let source = own.isEmpty ? BundledExerciseCatalog.exercises : own
            choices = source.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        }
    }
}

// MARK: Finishing

struct WatchStrengthFinishView: View {
    let model: WatchStrengthSessionModel
    @Environment(\.dismiss) private var dismiss
    @State private var ratesEffort = false
    @State private var rpe: Double = 7
    @State private var confirmingDiscard = false

    var body: some View {
        ScrollView {
            VStack(spacing: ForgeWatchPalette.Metrics.spacing) {
                Text("\(model.completedSetCount) of \(model.totalSetCount) sets done")
                    .font(ForgeWatchPalette.Font.value)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                    .multilineTextAlignment(.center)
                Toggle("Rate effort", isOn: $ratesEffort)
                    .font(ForgeWatchPalette.Font.label)
                    .tint(ForgeWatchPalette.effort)
                if ratesEffort {
                    WatchCrownStepper(value: $rpe, range: 1...10, step: 0.5, color: ForgeWatchPalette.effort) { value in
                        String(localized: "RPE \(TrainingWeightDisplay.trim(value))")
                    }
                }
                if let notice = model.notice {
                    Text(notice)
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.caution)
                        .multilineTextAlignment(.center)
                }
                Button {
                    model.setSessionRPE(ratesEffort ? rpe : nil)
                    model.finish()
                } label: {
                    if model.isFinishing { ProgressView() } else { Text("Save workout").frame(maxWidth: .infinity) }
                }
                .buttonStyle(.watchAction(ForgeWatchPalette.training))
                .disabled(model.isFinishing)
                Button(role: .destructive) {
                    confirmingDiscard = true
                } label: {
                    Text("Discard").frame(maxWidth: .infinity)
                }
                .buttonStyle(.watchAction(ForgeWatchPalette.negative, filled: false))
                .disabled(model.isFinishing)
            }
        }
        .navigationTitle(Text("End workout"))
        .watchCanvas()
        .onAppear {
            if let rated = model.sessionRPE {
                ratesEffort = true
                rpe = rated
            }
        }
        .onChange(of: model.draft == nil) { _, gone in if gone { dismiss() } }
        .confirmationDialog("Discard this workout?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { model.discard() }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct WatchStrengthSummaryView: View {
    let model: WatchStrengthSessionModel
    let workout: NativeWorkout

    var body: some View {
        let summary = NativeWorkoutEngine.summary(for: workout)
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeWatchPalette.Metrics.spacing) {
                Label(workout.title, systemImage: "dumbbell.fill")
                    .font(ForgeWatchPalette.Font.label)
                    .foregroundStyle(ForgeWatchPalette.training)
                    .lineLimit(2)
                WatchMetricHero(label: String(localized: "Active time"),
                                value: WatchTrainFormat.clock(TimeInterval(summary.activeDurationS)),
                                color: ForgeWatchPalette.effort, placeholder: "–")
                row(String(localized: "Exercises"), "\(summary.exerciseCount)")
                row(String(localized: "Working sets"), "\(summary.workingSetCount)")
                if summary.loadedVolumeKg > 0 {
                    row(String(localized: "Volume"),
                        "\(WatchTrainFormat.weightValue(summary.loadedVolumeKg, pounds: model.pounds)) \(WatchTrainFormat.weightUnit(pounds: model.pounds))")
                }
                if let avg = model.finishedResult?.avgBpm {
                    row(String(localized: "Avg heart rate"), "\(Int(avg)) \(String(localized: "bpm"))")
                }
                if let kcal = model.finishedResult?.activeKcal {
                    row(String(localized: "Active energy"), "\(Int(kcal)) \(String(localized: "kcal"))")
                }
                if let rpe = workout.sessionRPE {
                    row(String(localized: "Effort"), String(localized: "RPE \(TrainingWeightDisplay.trim(rpe))"))
                }
                Text("Saved. Your iPhone receives it when it is in reach.")
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
                Button {
                    model.closeSummary()
                } label: {
                    Text("Done").frame(maxWidth: .infinity)
                }
                .buttonStyle(.watchAction(ForgeWatchPalette.training))
                .watchPrimaryHandGesture()
            }
        }
        .navigationTitle(Text("Summary"))
        .watchCanvas()
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(ForgeWatchPalette.Font.caption)
                .foregroundStyle(ForgeWatchPalette.secondaryText)
            Text(value)
                .font(ForgeWatchPalette.Font.value)
                .foregroundStyle(ForgeWatchPalette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
