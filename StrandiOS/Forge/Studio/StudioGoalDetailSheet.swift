#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining
import StrandCore

// A goal's details (ui-brief.md §2): only what its kind needs. A race asks distance, day and an optional time; an
// endurance goal its sport; a strength goal up to three lifts; a muscle goal the regions; weight loss a target weight
// in the wearer's unit; a sport goal which sport. Every field is optional except a race's day: the engine plans
// without a target and says so.
//
// Analysis migration required: no.

struct StudioGoalDetailSheet: View {
    @State var goal: StudioGoal
    let exercises: [TrainingExercise]
    /// The days a sport goal is played and how long, kept as fixed sessions of the week (S23).
    @State var played: Set<TrainingWeekday> = []
    @State var playedMinutes = StudioAvailability.defaultSportMinutes
    /// The played days that are matches (round-2 plan E slice 4a).
    @State var matches: Set<TrainingWeekday> = []
    var onSave: (StudioGoal, Set<TrainingWeekday>, Int, Set<TrainingWeekday>) -> Void
    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue

    @State private var date = Calendar.current.date(byAdding: .weekOfYear, value: 12, to: Date()) ?? Date()
    @State private var hasTime = false
    @State private var hours = 0
    @State private var minutes = 50

    private static let distances: [(String, Double)] = [
        ("5 km", 5_000), ("10 km", 10_000), (String(localized: "Half marathon"), 21_097.5),
        (String(localized: "Marathon"), 42_195),
    ]
    private static let endurance: [PlannedDay.Family] = [.running, .walking, .cycling, .swimming, .rowing, .hiking]

    var body: some View {
        NavigationStack {
            Form { fields.listRowBackground(ForgeColor.card) }
                .scrollContentBackground(.hidden)
                .background(ForgeColor.canvas.ignoresSafeArea())
                .navigationTitle(StudioGoalText.title(goal))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(String(localized: "Done")) { onSave(finished(), played, playedMinutes, matches.intersection(played)); dismiss() }.fontWeight(.semibold)
                    }
                }
                .onAppear(perform: read)
        }
        .tint(ForgeColor.trainingAccent)
    }

    @ViewBuilder private var fields: some View {
        switch goal.kind {
        case .race:
            Section(String(localized: "Race")) {
                Picker(String(localized: "Distance"), selection: distance) {
                    ForEach(Self.distances, id: \.1) { Text($0.0).tag(Optional($0.1)) }
                }
                Picker(String(localized: "Sport"), selection: family) {
                    ForEach([PlannedDay.Family.running, .cycling, .swimming], id: \.self) {
                        Text(StudioKind.name($0)).tag(Optional($0))
                    }
                }
                DatePicker(String(localized: "Race day"), selection: $date, in: Date()..., displayedComponents: .date)
                Picker(String(localized: "Importance"), selection: tier) {
                    Text(String(localized: "Main race")).tag(Optional(StudioGoal.EventTier.a))
                    Text(String(localized: "Important")).tag(Optional(StudioGoal.EventTier.b))
                    Text(String(localized: "Training race")).tag(Optional(StudioGoal.EventTier.c))
                }
            }
            Section {
                Toggle(String(localized: "Target time"), isOn: $hasTime)
                if hasTime {
                    Stepper(value: $hours, in: 0...9) { Text(String(localized: "\(hours) h")).monospacedDigit() }
                    Stepper(value: $minutes, in: 0...59) { Text(String(localized: "\(minutes) min")).monospacedDigit() }
                }
            } footer: {
                Text(String(localized: "Without a target the plan trains for your best on the day."))
            }
        case .endurance:
            Section(String(localized: "Sport")) {
                Picker(String(localized: "Sport"), selection: family) {
                    ForEach(Self.endurance, id: \.self) { Text(StudioKind.name($0)).tag(Optional($0)) }
                }
                .pickerStyle(.inline).labelsHidden()
            }
        case .strength:
            Section {
                ForEach(mainLifts, id: \.id) { exercise in
                    Toggle(ExerciseNameText.title(exercise), isOn: lift(exercise.id))
                }
            } header: {
                Text(String(localized: "Lifts to get stronger in"))
            } footer: {
                Text(String(localized: "Up to three. Without a choice the plan uses the main lifts of each movement."))
            }
        case .muscle:
            Section(String(localized: "Where to build")) {
                ForEach(TrainingBodyRegion.allCases.filter { $0 != .other }, id: \.self) { region in
                    Toggle(StudioRegionText.name(region), isOn: regionBinding(region))
                }
            }
        case .weightLoss:
            // One target weight for the app (C.P3.1, S49): the weight goal's, read through `WeightGoalSource`; the
            // Studio goal keeps none of its own.
            Section {
                if let target = weightTarget {
                    LabeledContent(String(localized: "Target weight")) {
                        Text(weightText(target)).monospacedDigit()
                    }
                }
                NavigationLink {
                    LongTermGoalSetupView(onDone: readWeightTarget, dismissesItself: true)
                } label: {
                    Text(weightTarget == nil ? String(localized: "Set a target weight")
                                             : String(localized: "Change the target weight"))
                }
            } header: {
                Text(String(localized: "Target weight"))
            } footer: {
                Text(String(localized: "The same target as on the weight page."))
            }
            .onAppear(perform: readWeightTarget)
        case .sport:
            Section(String(localized: "Sport")) {
                Picker(String(localized: "Sport"), selection: sport) {
                    ForEach(StudioGoal.Sport.allCases, id: \.self) { Text(StudioSportText.name($0)).tag(Optional($0)) }
                }
                // A menu, so the days below are in view without scrolling past every sport.
                .pickerStyle(.menu)
            }
            Section {
                // A grid rather than a row, so seven days wrap instead of squeezing at the large text sizes.
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 6) {
                    ForEach(TrainingWeekday.allCases, id: \.self) { day in dayChip(day) }
                }
                .padding(.vertical, 4)
                Stepper(value: $playedMinutes, in: 30...240, step: 15) {
                    Text(String(localized: "\(playedMinutes) min each time")).monospacedDigit()
                }
            } header: {
                Text(String(localized: "When do you play?"))
            } footer: {
                Text(played.isEmpty
                     ? String(localized: "Without days your sport does not show in the plan. The plan builds around the days you pick.")
                     : String(localized: "The plan builds around these days and keeps hard sessions away from them."))
            }
            if !played.isEmpty {
                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: 6)], spacing: 6) {
                        ForEach(TrainingWeekday.allCases.filter(played.contains), id: \.self) { day in
                            chip(day, on: matches.contains(day)) {
                                if matches.contains(day) { matches.remove(day) } else { matches.insert(day) }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text(String(localized: "Which of these days are matches?"))
                } footer: {
                    Text(String(localized: "The day before a match stays light and the day after is for recovery."))
                }
            }
            Section {
                Toggle(String(localized: "Season dates"), isOn: hasSeason)
                if goal.seasonStart != nil {
                    DatePicker(String(localized: "Season starts"), selection: seasonDay(\.seasonStart),
                               displayedComponents: .date)
                    DatePicker(String(localized: "Season ends"), selection: seasonDay(\.seasonEnd),
                               displayedComponents: .date)
                }
            } footer: {
                Text(String(localized: "With dates the plan runs a pre-season before the start and holds strength with one session a week in season."))
            }
        case .health, .mobility, .maintain:
            Section {
                Text(String(localized: "Nothing to set. The plan doses this goal from your week and your data."))
                    .foregroundStyle(ForgeColor.secondary)
            }
        }
    }

    private func dayChip(_ day: TrainingWeekday) -> some View {
        chip(day, on: played.contains(day)) {
            if played.contains(day) { played.remove(day); matches.remove(day) } else { played.insert(day) }
        }
    }

    private func chip(_ day: TrainingWeekday, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(StudioWeekdayText.short(day))
                .font(.system(.footnote, weight: on ? .semibold : .regular))
                .frame(maxWidth: .infinity, minHeight: 36)
                .foregroundStyle(on ? ForgeColor.onTrainingAccent : ForgeColor.text)
                .background(Capsule().fill(on ? ForgeColor.trainingAccent : ForgeColor.fill))
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(StudioWeekdayText.name(day))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: Bindings

    private var imperial: Bool { UnitSystem(rawValue: unitSystemRaw) == .imperial }

    private var distance: Binding<Double?> {
        Binding { goal.distanceM ?? 10_000 } set: { goal.distanceM = $0 }
    }
    private var family: Binding<PlannedDay.Family?> {
        Binding { goal.family ?? .running } set: { goal.family = $0 }
    }
    private var tier: Binding<StudioGoal.EventTier?> {
        Binding { goal.tier ?? .a } set: { goal.tier = $0 }
    }
    private var sport: Binding<StudioGoal.Sport?> {
        Binding { goal.sport ?? .football } set: { goal.sport = $0 }
    }
    private var hasSeason: Binding<Bool> {
        Binding { goal.seasonStart != nil } set: { on in
            if on {
                let start = Calendar.current.date(byAdding: .weekOfYear, value: 8, to: Date()) ?? Date()
                let end = Calendar.current.date(byAdding: .month, value: 8, to: start) ?? start
                goal.seasonStart = Repository.localDayKey(start)
                goal.seasonEnd = Repository.localDayKey(end)
            } else {
                goal.seasonStart = nil; goal.seasonEnd = nil
            }
        }
    }
    private func seasonDay(_ key: WritableKeyPath<StudioGoal, String?>) -> Binding<Date> {
        Binding { goal[keyPath: key].flatMap(StudioDateText.localDate) ?? Date() } set: { date in
            goal[keyPath: key] = Repository.localDayKey(date)
        }
    }
    @State private var weightTarget: Double?
    private func readWeightTarget() {
        weightTarget = WeightTrackerPreparation.goal(
            goals: CoachGoalStore.shared, plan: DietPlan.decode(UserDefaults.standard.string(forKey: DietPlan.storageKey))
        )?.target ?? goal.targetWeightKg
    }

    private func regionBinding(_ r: TrainingBodyRegion) -> Binding<Bool> {
        Binding { goal.regions.contains(r) } set: { on in
            if on { if !goal.regions.contains(r) { goal.regions.append(r) } } else { goal.regions.removeAll { $0 == r } }
        }
    }

    private func lift(_ id: String) -> Binding<Bool> {
        Binding { goal.lifts.contains { $0.exerciseId == id } } set: { on in
            if on { if goal.lifts.count < 3 { goal.lifts.append(.init(exerciseId: id)) } }
            else { goal.lifts.removeAll { $0.exerciseId == id } }
        }
    }

    /// The catalogue's main compound lifts, the ones a strength goal is measured on.
    private var mainLifts: [TrainingExercise] {
        let ids = ["noop:back-squat", "noop:barbell-bench-press", "noop:deadlift", "noop:overhead-press",
                   "noop:barbell-row", "noop:pull-up", "noop:front-squat", "noop:romanian-deadlift"]
        return ids.compactMap { id in exercises.first { $0.id == id } }
    }

    private func weightText(_ kg: Double) -> String {
        Measurement(value: kg, unit: UnitMass.kilograms)
            .converted(to: imperial ? .pounds : .kilograms)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                    numberFormatStyle: .number.precision(.fractionLength(imperial ? 0 : 1))))
    }

    // MARK: Reading and writing

    private func read() {
        if let due = goal.dueDay.flatMap(StudioDateText.localDate) { date = due }
        if let t = goal.targetTimeS { hasTime = true; hours = t / 3600; minutes = (t % 3600) / 60 }
        if goal.kind == .race, goal.distanceM == nil { goal.distanceM = 10_000 }
        if goal.kind == .race || goal.kind == .endurance, goal.family == nil { goal.family = .running }
        if goal.kind == .sport, goal.sport == nil { goal.sport = .football }
    }

    private func finished() -> StudioGoal {
        var g = goal
        if g.kind == .race {
            g.dueDay = Repository.localDayKey(date)
            g.tier = g.tier ?? .a
            g.targetTimeS = hasTime ? hours * 3600 + minutes * 60 : nil
        }
        return StudioGoal(id: g.id, kind: g.kind, dueDay: g.dueDay, tier: g.tier, family: g.family,
                          distanceM: g.distanceM, targetTimeS: g.targetTimeS, targetWeightKg: g.targetWeightKg,
                          lifts: g.lifts, regions: g.regions, sport: g.sport,
                          seasonStart: g.kind == .sport ? g.seasonStart : nil,
                          seasonEnd: g.kind == .sport ? g.seasonEnd : nil)
    }
}

enum StudioSportText {
    static func name(_ s: StudioGoal.Sport) -> String {
        switch s {
        case .football: return String(localized: "Football")
        case .basketball: return String(localized: "Basketball")
        case .tennis: return String(localized: "Tennis")
        case .padel: return String(localized: "Padel")
        case .climbing: return String(localized: "Climbing")
        case .skiing: return String(localized: "Skiing")
        case .martialArts: return String(localized: "Martial arts")
        case .hiking: return String(localized: "Hiking")
        case .golf: return String(localized: "Golf")
        case .rugby: return String(localized: "Rugby")
        case .handball: return String(localized: "Handball")
        case .volleyball: return String(localized: "Volleyball")
        case .hockey: return String(localized: "Hockey")
        case .athleticsSprintJump: return String(localized: "Sprints and jumps")
        case .athleticsThrows: return String(localized: "Throwing events")
        case .other: return String(localized: "Another sport")
        }
    }

    /// Why a sport's own exercise is in a strength session (round-2 plan E slice 5). Never an injury promise.
    static func support(_ s: StudioGoal.Sport?) -> String {
        switch s {
        case .climbing?: return String(localized: "Pulling strength and grip for climbing")
        case .golf?: return String(localized: "Rotation and a steady stance for golf")
        case .hiking?: return String(localized: "Legs and carrying for long hikes")
        case .martialArts?: return String(localized: "Power and rounds for your fights")
        case .tennis?, .padel?: return String(localized: "Footwork and rotation for your racket sport")
        default: return String(localized: "For the sport you play")
        }
    }
}
#endif
