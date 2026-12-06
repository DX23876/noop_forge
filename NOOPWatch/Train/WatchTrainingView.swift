import SwiftUI
import StrandDesign
import StrandTraining
import StrandWatchLink

// MARK: - WatchTrainingView — page 3: training without the phone
//
// What is planned today, the wearer's routines (read only: they are edited on the phone), cardio sports
// and a free strength session, all of which run on the watch alone and reach the phone afterwards. While
// the phone runs its own strength logger, the page is that session's companion instead (heart rate from
// the wrist, "set done" and pause sent to the phone).
//
// A running session and its summary sit in a full-screen cover above the list, so the crown and the
// pages belong to the workout and the deck cannot be scrolled away by accident.
struct WatchTrainingView: View {
    @Environment(WatchLink.self) private var link
    @Environment(WatchWorkoutSession.self) private var workout

    /// Demo screenshots only: the section the list opens scrolled to ("cardio" or "strength").
    var demoAnchor: String? = nil

    private var strength: WatchStrengthSessionModel { .shared }
    private var launcher: WatchTrainingLauncher { .shared }

    var body: some View {
        // Read here, inside body, so Observation re-renders the page when a session starts or ends.
        let isLive = launcher.hasSessionOnScreen
        Group {
            if link.strengthWorkout != nil || workout.descriptor?.purpose == .companion {
                WatchWorkoutView()
            } else {
                list
            }
        }
        .navigationTitle(Text("Training"))
        .fullScreenCover(isPresented: liveCover(isLive)) {
            WatchLiveSessionHost(strength: strength)
        }
        .onAppear { launcher.wantsTrainingPage = false }
    }

    /// The session drives the cover. A running session cannot be swiped away; the system close button
    /// on a summary does what its Done button does, so the cover and the session never disagree (a
    /// `.constant` binding left the X doing nothing).
    private func liveCover(_ isLive: Bool) -> Binding<Bool> {
        Binding(get: { isLive }, set: { presented in
            guard !presented else { return }
            if strength.finished != nil {
                strength.closeSummary()
            } else if workout.result?.descriptor.purpose == .cardio {
                workout.reset()
            }
        })
    }

    /// The workout list, as Apple's Workout app opens: one large tile per thing to start, a tap starts
    /// it, "…" on a tile offers its choices (indoor or outdoor).
    private var list: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: ForgeWatchPalette.Metrics.spacing) {
                if link.trainingPack == nil {
                    Label("Open NOOP on your iPhone once to bring your routines.", systemImage: "iphone")
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.secondaryText)
                }
                let planned = WatchTrainingLauncher.planned(bundle: link.bundle, pack: link.trainingPack)
                if !planned.isEmpty {
                    header("Planned today")
                    ForEach(planned) { item in plannedTile(item) }
                }
                header("Cardio").id("cardio")
                ForEach(WatchCardioSport.available(pack: link.trainingPack)) { sport in cardioTile(sport).id(sport.id) }
                header("Strength").id("strength")
                Button {
                    launcher.startFree()
                } label: {
                    WatchWorkoutTile(title: String(localized: "Free strength"),
                                     subtitle: String(localized: "Add exercises as you go"),
                                     symbol: "figure.strengthtraining.traditional", color: ForgeWatchPalette.training)
                }
                .buttonStyle(.watchPress)
                if let routines = link.trainingPack?.routines, !routines.isEmpty {
                    ForEach(routines) { routine in
                        NavigationLink {
                            WatchRoutineDetailView(routine: routine)
                        } label: {
                            WatchWorkoutTile(title: routine.title, subtitle: exerciseCountText(routine),
                                             symbol: "dumbbell.fill", color: ForgeWatchPalette.training)
                        }
                        .buttonStyle(.watchPress)
                    }
                }
            }
            .scenePadding(.horizontal)
        }
        .onAppear {
            if let demoAnchor { proxy.scrollTo(demoAnchor, anchor: UnitPoint(x: 0.5, y: 0.3)) }
        }
        }
        .watchCanvas()
    }

    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(ForgeWatchPalette.Font.label)
            .foregroundStyle(ForgeWatchPalette.secondaryText)
            .padding(.leading, 4)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func plannedTile(_ item: WatchPlannedItem) -> some View {
        let time = item.at.map { $0.formatted(date: .omitted, time: .shortened) }
        switch item.target {
        case .routine(let routine):
            Button {
                launcher.startRoutines([routine])
            } label: {
                WatchWorkoutTile(title: item.title, subtitle: time ?? exerciseCountText(routine),
                                 symbol: item.symbol, color: ForgeWatchPalette.training, highlighted: true)
            }
            .buttonStyle(.watchPress)
        case .cardio(let sport):
            cardioTile(sport, title: item.title, subtitle: time, highlighted: true)
        case .unavailable:
            WatchWorkoutTile(title: item.title, subtitle: time ?? String(localized: "Start it on your iPhone"),
                             symbol: item.symbol, color: ForgeWatchPalette.secondaryText)
        }
    }

    /// A tap starts the sport where it is usually done; "…" opens the indoor or outdoor choice.
    private func cardioTile(_ sport: WatchCardioSport, title: String? = nil, subtitle: String? = nil,
                            highlighted: Bool = false) -> some View {
        ZStack(alignment: .topTrailing) {
            Button {
                launcher.startCardio(sport, outdoor: sport.isOutdoor)
            } label: {
                WatchWorkoutTile(title: title ?? sport.name,
                                 subtitle: subtitle ?? (sport.isOutdoor ? String(localized: "Outdoor") : String(localized: "Indoor")),
                                 symbol: sport.symbol, color: ForgeWatchPalette.effort, highlighted: highlighted)
            }
            .buttonStyle(.watchPress)
            if sport.offersIndoorChoice {
                NavigationLink {
                    WatchCardioStartView(sport: sport)
                } label: {
                    Image(systemName: "ellipsis")
                        .font(ForgeWatchPalette.Font.label.weight(.bold))
                        .foregroundStyle(ForgeWatchPalette.primaryText)
                        .frame(width: 30, height: 30)
                        .background(ForgeWatchPalette.tileRaised, in: Circle())
                }
                .buttonStyle(.plain)
                .padding(8)
                .accessibilityLabel(Text("Options"))
            }
        }
    }

    private func exerciseCountText(_ routine: TrainingRoutine) -> String {
        String(localized: "\(routine.exercises.count) exercises")
    }
}

// MARK: - Workout tile

/// One workout to start, as a tile in Apple's Workout app: the symbol in a lit disc, the name large
/// below it. A planned one carries a ring in its colour.
struct WatchWorkoutTile: View {
    let title: String
    let subtitle: String?
    let symbol: String
    let color: Color
    var highlighted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 38, height: 38)
                .background(color.opacity(0.2), in: Circle())
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(ForgeWatchPalette.Font.title)
                    .foregroundStyle(ForgeWatchPalette.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if let subtitle {
                    Text(subtitle)
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.secondaryText)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(ForgeWatchPalette.Metrics.tilePadding)
        .background(ForgeWatchPalette.tile,
                    in: RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner, style: .continuous))
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner, style: .continuous)
                    .strokeBorder(color, lineWidth: 1.5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: ForgeWatchPalette.Metrics.tileCorner, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Routine detail (read only)

struct WatchRoutineDetailView: View {
    @Environment(WatchLink.self) private var link
    let routine: TrainingRoutine

    var body: some View {
        List {
            Button {
                WatchTrainingLauncher.shared.startRoutines([routine])
            } label: {
                Label("Start", systemImage: "play.fill")
                    .font(ForgeWatchPalette.Font.label)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(ForgeWatchPalette.training.opacity(0.25))
            .foregroundStyle(ForgeWatchPalette.training)
            ForEach(routine.exercises) { planned in
                VStack(alignment: .leading, spacing: 0) {
                    Text(title(planned.exerciseId))
                        .font(ForgeWatchPalette.Font.label)
                        .foregroundStyle(ForgeWatchPalette.primaryText)
                    Text(verbatim: prescription(planned))
                        .font(ForgeWatchPalette.Font.caption)
                        .foregroundStyle(ForgeWatchPalette.secondaryText)
                    if planned.supersetId != nil {
                        Text("Superset")
                            .font(ForgeWatchPalette.Font.caption)
                            .foregroundStyle(ForgeWatchPalette.effort)
                    }
                }
            }
            if let notes = routine.notes, !notes.isEmpty {
                Text(notes)
                    .font(ForgeWatchPalette.Font.caption)
                    .foregroundStyle(ForgeWatchPalette.tertiaryText)
            }
        }
        .navigationTitle(routine.title)
        .watchCanvas()
    }

    private func title(_ id: String) -> String {
        link.trainingPack?.exercises.first { $0.id == id }?.title ?? id
    }

    /// "3 × 8–12 · 60 kg": working sets, the repetition range, the target load when the plan names one.
    private func prescription(_ planned: RoutineExercise) -> String {
        let work = planned.sets.filter { $0.phase == .work && $0.intensifier != .dropSet && $0.intensifier != .restPause }
        var text = "\(work.count)"
        if let low = work.compactMap(\.repsMin).min() {
            let high = work.compactMap(\.repsMax).max() ?? low
            text += high > low ? " × \(low)–\(high)" : " × \(low)"
        } else if let seconds = work.compactMap(\.targetDurationS).max() {
            text += " × \(WatchTrainFormat.clock(TimeInterval(seconds)))"
        }
        if let kg = work.compactMap(\.targetWeightKg).max() {
            let pounds = TrainingWeightDisplay.isPounds(link.trainingPack?.settings.weightUnit ?? "kg")
            text += " · \(WatchTrainFormat.weightValue(kg, pounds: pounds)) \(WatchTrainFormat.weightUnit(pounds: pounds))"
        }
        return text
    }
}

// MARK: - The running session's cover

struct WatchLiveSessionHost: View {
    let strength: WatchStrengthSessionModel
    @Environment(WatchWorkoutSession.self) private var workout

    var body: some View {
        // A new stack per state, so a page pushed during the session (End, Add exercise) is gone once
        // the summary shows.
        NavigationStack { content }
            .id(stateKey)
    }

    @ViewBuilder private var content: some View {
        if let finished = strength.finished {
            WatchStrengthSummaryView(model: strength, workout: finished)
        } else if strength.draft != nil {
            WatchStrengthSessionView(model: strength)
        } else if let result = workout.result, result.descriptor.purpose == .cardio {
            WatchCardioSummaryView(result: result)
        } else {
            WatchCardioLiveView()
        }
    }

    private var stateKey: String {
        if strength.finished != nil { return "strength-summary" }
        if strength.draft != nil { return "strength" }
        if workout.result?.descriptor.purpose == .cardio { return "cardio-summary" }
        return "cardio"
    }
}

// MARK: - Demo

#if DEBUG
/// DEBUG-only: a believable training pack when none has synced, and the screenshot screens
/// `training`, `cardio`, `strength`, `rest` and `summary`.
enum WatchTrainingDemo {
    /// Where WatchLink reads the training pack from.
    private static var packURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("training-pack.json")
    }

    static func seedIfNeeded() {
        guard !FileManager.default.fileExists(atPath: packURL.path) else { return }
        let content = Content.make()
        guard let data = try? WatchLinkCoder.encode(WatchEnvelope(kind: WatchTrainingPack.kind,
                                                                   payload: content.pack.stamped()))
        else { return }
        try? data.write(to: packURL, options: .atomic)
    }

    static func view(for key: String) -> AnyView? {
        switch key {
        case "training":
            return AnyView(NavigationStack { WatchTrainingView() })
        case "picker-cardio":
            return AnyView(NavigationStack { WatchTrainingView(demoAnchor: "cardio") })
        case let key where key.hasPrefix("picker-sport-"):
            return AnyView(NavigationStack { WatchTrainingView(demoAnchor: String(key.dropFirst(13))) })
        case "picker-strength":
            return AnyView(NavigationStack { WatchTrainingView(demoAnchor: "strength") })
        case "cardio":
            return AnyView(WatchCardioMetricsPage().environment(WatchWorkoutSession.demo()))
        case "zones":
            return AnyView(WatchZonesPage().environment(WatchWorkoutSession.demo()).environment(WatchLink.shared))
        case "pace":
            return AnyView(WatchPacePage().environment(WatchWorkoutSession.demo()))
        case "music":
            return AnyView(WatchNowPlayingPage())
        case "split":
            let session = WatchWorkoutSession.demo()
            return AnyView(WatchSplitCard(split: session.splits.last ?? WatchSplit(index: 1, duration: 300)))
        case "strength":
            let content = Content.make()
            return AnyView(NavigationStack { WatchStrengthLoggerPage(model: content.strengthModel(resting: false)) }
                .environment(WatchWorkoutSession.demo()))
        case "rest":
            let content = Content.make()
            return AnyView(NavigationStack { WatchStrengthLoggerPage(model: content.strengthModel(resting: true)) }
                .environment(WatchWorkoutSession.demo()))
        case "routine":
            let content = Content.make()
            return AnyView(NavigationStack { WatchRoutineDetailView(routine: content.push) }
                .environment(WatchLink.shared))
        case "cardio-start":
            guard let sport = WatchCardioSport.builtIn.first else { return nil }
            return AnyView(NavigationStack { WatchCardioStartView(sport: sport) }
                .environment(WatchWorkoutSession.demo()))
        case "exercises":
            let content = Content.make()
            return AnyView(NavigationStack {
                WatchStrengthExerciseListPage(model: content.strengthModel(resting: false), onSelect: {})
            }.environment(WatchLink.shared))
        case "media":
            let content = Content.make()
            return AnyView(NavigationStack { WatchStrengthMediaPage(model: content.strengthModel(resting: false)) }
                .environment(WatchLink.shared))
        case "strength-controls":
            let content = Content.make()
            return AnyView(NavigationStack {
                WatchStrengthControlsPage(model: content.strengthModel(resting: false), onAction: {})
            }.environment(WatchWorkoutSession.demo()).environment(WatchLink.shared))
        case "finish":
            let content = Content.make()
            return AnyView(NavigationStack { WatchStrengthFinishView(model: content.strengthModel(resting: false)) }
                .environment(WatchWorkoutSession.demo()).environment(WatchLink.shared))
        case "summary":
            let content = Content.make()
            return AnyView(NavigationStack {
                WatchStrengthSummaryView(model: content.finishedModel(), workout: content.history[0])
            })
        case "cardio-summary":
            let session = WatchWorkoutSession.demo(result: true)
            return session.result.map { result in
                AnyView(NavigationStack { WatchCardioSummaryView(result: result) }.environment(session)
                    .environment(WatchLink.shared))
            }
        default:
            return nil
        }
    }

    /// The demo routines, exercises and history, built from the bundled catalogue's ids.
    struct Content {
        var pack: WatchTrainingPack
        var exercises: [TrainingExercise]
        var history: [NativeWorkout]
        var push: TrainingRoutine

        static func make() -> Content {
            let wanted: [(String, String, TrainingMeasurementMode)] = [
                ("exdb:0025", "Barbell Bench Press", .weightReps),
                ("exdb:0314", "Dumbbell Incline Bench Press", .weightReps),
                ("exdb:0334", "Dumbbell Lateral Raise", .weightReps),
                ("exdb:0201", "Cable Pushdown", .weightReps),
                ("exdb:0032", "Barbell Deadlift", .weightReps),
                ("exdb:0027", "Barbell Bent Over Row", .weightReps),
                ("exdb:0652", "Pull-Up", .bodyweightReps),
                ("exdb:0043", "Barbell Full Squat", .weightReps),
                ("exdb:0336", "Dumbbell Lunge", .weightReps),
            ]
            let catalog = Dictionary(BundledExerciseCatalog.exercises.map { ($0.id, $0) },
                                     uniquingKeysWith: { first, _ in first })
            let exercises = wanted.map { id, title, mode in catalog[id] ?? TrainingExercise(id: id, title: title, mode: mode) }

            func work(_ count: Int, kg: Double?, reps: ClosedRange<Int>) -> [RoutineSetPlan] {
                (0..<count).map { _ in RoutineSetPlan(targetWeightKg: kg, repsMin: reps.lowerBound, repsMax: reps.upperBound) }
            }
            let superset = UUID()
            let push = TrainingRoutine(title: "Push A", exercises: [
                RoutineExercise(exerciseId: "exdb:0025",
                                sets: [RoutineSetPlan(phase: .warmup, targetWeightKg: 40, repsMin: 8, repsMax: 8)]
                                    + work(3, kg: nil, reps: 6...8), restSeconds: 150, warmupRestSeconds: 60),
                RoutineExercise(exerciseId: "exdb:0314", sets: work(3, kg: nil, reps: 8...10), restSeconds: 120),
                RoutineExercise(exerciseId: "exdb:0334", sets: work(3, kg: 8, reps: 12...15), restSeconds: 60,
                                supersetId: superset),
                RoutineExercise(exerciseId: "exdb:0201", sets: work(3, kg: 25, reps: 10...12), restSeconds: 60,
                                supersetId: superset),
            ])
            let pull = TrainingRoutine(title: "Pull A", exercises: [
                RoutineExercise(exerciseId: "exdb:0032", sets: work(3, kg: 120, reps: 5...5), restSeconds: 180),
                RoutineExercise(exerciseId: "exdb:0027", sets: work(3, kg: 70, reps: 8...10), restSeconds: 120),
                RoutineExercise(exerciseId: "exdb:0652", sets: work(3, kg: nil, reps: 6...10), restSeconds: 120),
            ])
            let legs = TrainingRoutine(title: "Legs", exercises: [
                RoutineExercise(exerciseId: "exdb:0043", sets: work(4, kg: 100, reps: 5...5), restSeconds: 180),
                RoutineExercise(exerciseId: "exdb:0336", sets: work(3, kg: 16, reps: 10...12), restSeconds: 90),
            ])

            let start = Int(Date().addingTimeInterval(-6 * 86_400).timeIntervalSince1970)
            func done(_ id: String, _ sets: [(Double?, Int)]) -> NativeWorkoutExercise {
                NativeWorkoutExercise(exerciseId: id, sets: sets.enumerated().map { index, value in
                    NativeWorkoutSet(index: index, weightKg: value.0, reps: value.1, isCompleted: true)
                })
            }
            let lastPush = NativeWorkout(
                id: UUID(), title: "Push A", startedAt: start, endedAt: start + 3_900,
                plannedDay: WatchWrite.dayKey(for: Date(timeIntervalSince1970: TimeInterval(start))),
                routineIds: [push.id], exercises: [
                    done("exdb:0025", [(40, 8), (77.5, 8), (77.5, 7), (77.5, 6)]),
                    done("exdb:0314", [(26, 10), (26, 9), (26, 8)]),
                    done("exdb:0334", [(8, 15), (8, 14), (8, 12)]),
                    done("exdb:0201", [(25, 12), (25, 11), (25, 10)]),
                ], tracker: nil, sessionRPE: 8)
            let lastPull = NativeWorkout(
                id: UUID(), title: "Pull A", startedAt: start + 2 * 86_400, endedAt: start + 2 * 86_400 + 3_600,
                plannedDay: WatchWrite.dayKey(for: Date(timeIntervalSince1970: TimeInterval(start + 2 * 86_400))),
                routineIds: [pull.id], exercises: [
                    done("exdb:0032", [(120, 5), (120, 5), (120, 5)]),
                    done("exdb:0027", [(70, 10), (70, 9), (70, 8)]),
                    done("exdb:0652", [(nil, 9), (nil, 8), (nil, 7)]),
                ], tracker: nil)

            let sports = WatchCardioSport.builtIn.map {
                WatchTrainingPack.CardioSport(id: $0.id, name: $0.name, symbol: $0.symbol,
                                              activityTypeRaw: $0.activityTypeRaw, isOutdoor: $0.isOutdoor,
                                              tracksDistance: $0.tracksDistance)
            }
            let pack = WatchTrainingPack(
                revision: "", routines: [push, pull, legs], exercises: exercises, history: [lastPush, lastPull],
                plannedRoutineIds: [push.id],
                settings: .init(weightUnit: "kg", defaultRestSeconds: 120, autoStartRest: true),
                cardioSports: sports)
            return Content(pack: pack, exercises: exercises, history: [lastPush, lastPull], push: push)
        }

        /// Push A under way: the warm-up and the first bench set done, optionally resting.
        func strengthModel(resting: Bool) -> WatchStrengthSessionModel {
            let defs = Dictionary(exercises.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let now = Int(Date().timeIntervalSince1970)
            var draft = NativeWorkoutEngine.draft(title: push.title, day: WatchWrite.dayKey(for: Date()),
                                                  startTs: now - 900, routines: [push], exerciseDefinitions: defs)
            NativeWorkoutEngine.prefillLastPerformance(&draft, history: history)
            draft.exercises[0].sets[0].isCompleted = true
            draft.exercises[0].sets[1].isCompleted = true
            draft.exercises[0].sets[1].weightKg = 80
            draft.cursor = ActiveExerciseCursor(exerciseId: draft.exercises[0].id, setId: draft.exercises[0].sets[2].id)
            if resting {
                draft.timer = WorkoutTimerState(kind: .rest, exerciseId: draft.exercises[0].id,
                                                setId: draft.exercises[0].sets[1].id,
                                                startedAtTs: now - 55, endsAtTs: now + 95)
            }
            return WatchStrengthSessionModel.demo(draft: draft, definitions: exercises, history: history)
        }

        func finishedModel() -> WatchStrengthSessionModel {
            WatchStrengthSessionModel.demoFinished(history[0], definitions: exercises)
        }
    }
}
#endif
