#if os(iOS)
import SwiftUI
import StrandCore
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
    /// Starts this strength session's routine in the logger; nil when it has none open today.
    var onStartStrength: (() -> Void)? = nil
    /// The plan's setup, for swaps; nil offers none.
    var setup: StudioSetup? = nil
    /// A swap for every week of the plan.
    var onSwapWholePlan: ((StudioExercise, StudioSwapChoice) -> Void)? = nil
    var onRate: ((String, Bool) -> Void)? = nil
    /// The session's one nutrition line (round-2 plan C.P3.4), nil when none applies.
    var nutrition: StudioNutrition.SessionLine? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            content
                .scrollContentBackground(.hidden)
                .background(ForgeColor.canvas.ignoresSafeArea())
                // The photo carries the title; the bar keeps only Cancel and Done.
                .navigationTitle(isEditor ? "" : StudioSessionText.title(session))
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
        // Training's one control colour, as on the Training page; the kinds keep their colours for data.
        .tint(ForgeColor.trainingAccent)
    }

    @ViewBuilder private var content: some View {
        switch session.content {
        case .strength:
            StudioStrengthEditor(session: $session, detailed: detailed, exercises: exercises, setup: setup,
                                 onSwapWholePlan: onSwapWholePlan, onRate: onRate, top: AnyView(header))
        case .endurance:
            StudioEnduranceEditor(session: $session, detailed: detailed, top: AnyView(header))
        case .mobility(let drills):
            List {
                Section { dayAndLength }
                if session.reasons.contains(.balance) {
                    Section {
                        Label(String(localized: "Stand next to a counter or a sturdy chair."), systemImage: "hand.raised.fill")
                            .foregroundStyle(ForgeColor.text)
                        Text(String(localized: "Recommended by the WHO for people over 65."))
                            .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                }
                Section(String(localized: "Drills")) {
                    ForEach(Array(drills.enumerated()), id: \.offset) { _, drill in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(StudioDrillText.name(drill, exerciseName: exerciseName))
                                if let cue = drill.cue.flatMap(StudioBalanceText.cue) {
                                    Text(cue).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                                }
                            }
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

    /// The session's photo with its title and figures, then day and length, at the head of the kind's editor
    /// (design round 2026-12-11).
    private var header: some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: StudioKind.photo(session.family),
                              eyebrow: StudioWeekdayText.name(session.weekday),
                              title: StudioSessionText.title(session),
                              figures: figures, height: 210)
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
            details
                .padding(.top, 12)
        }
    }

    /// Minutes and the count of exercises or steps, as the plan's photo shows its week.
    private var figures: [(value: String, label: String)] {
        var out: [(value: String, label: String)] = [(StudioStrategyText.duration(session.minutes), String(localized: "studio.hero.length", defaultValue: "length"))]
        switch session.content {
        case .strength(let st):
            out.append(("\(st.exercises.count)", String(localized: "studio.hero.exercises", defaultValue: "exercises")))
            let sets = st.exercises.reduce(0) { $0 + $1.sets.filter { $0.kind != .warmup }.count }
            out.append(("\(sets)", String(localized: "studio.hero.sets", defaultValue: "sets")))
        case .endurance(let e) where e.flattened.count > 1:
            // A steady session is one step; the count only says something once there are several.
            out.append(("\(e.flattened.count)", String(localized: "studio.hero.steps", defaultValue: "steps")))
        default: break
        }
        return out
    }

    /// Day and length, and the session's nutrition line.
    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            dayAndLength
            if let nutrition {
                Label {
                    Text(StudioNutritionText.line(nutrition)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "fork.knife").foregroundStyle(ForgeColor.nutritionInk)
                }
            }
        }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity)
            .background(ForgeColor.card, in: RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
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
                .tint(ForgeColor.trainingAccent)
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

    /// One filled button per sheet: the start, in the session's colour. Removing stays quiet, a red symbol beside it
    /// (or a red word on a plain capsule when there is nothing to start), so it is never the button the eye finds first.
    private var actions: some View {
        HStack(spacing: 12) {
            if let start = startAction {
                Button(role: .destructive) { onRemove(); dismiss() } label: {
                    Image(systemName: "trash")
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(ForgeColor.destructive)
                        .frame(width: 52, height: 52)
                        .background(Circle().fill(ForgeColor.fill))
                }
                .buttonStyle(StudioPressStyle())
                .accessibilityLabel(Text(String(localized: "Remove")))
                Button(action: start.run) {
                    Label(start.title, systemImage: "play.fill")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(ForgeColor.onTrainingAccent)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        // The one colour to press on every Studio page; the kind's colour stays with the data.
                        .background(Capsule().fill(ForgeColor.trainingAccent))
                        .contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle())
            } else {
                Button(role: .destructive) { onRemove(); dismiss() } label: {
                    Label(String(localized: "Remove"), systemImage: "trash")
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(ForgeColor.destructive)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().fill(ForgeColor.fill))
                        .contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle())
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }

    /// The sheet's start, if this session can start from here.
    private var startAction: (title: String, run: () -> Void)? {
        if let onStart, isEndurance {
            return (String(localized: "Start guided"), { onStart(session); dismiss() })
        }
        if let onStartStrength, case .strength = session.content {
            return (String(localized: "Start"), { dismiss(); onStartStrength() })
        }
        return nil
    }

    private var isEndurance: Bool { if case .endurance = session.content { return true } else { return false } }
    private var isEditor: Bool {
        switch session.content {
        case .strength, .endurance: return true
        default: return false
        }
    }

    private func exerciseName(_ id: String) -> String {
        exercises.first { $0.id == id }.map { ExerciseNameText.title($0) } ?? StudioDrillText.keyName(id) ?? id
    }
}

enum StudioDrillText {
    static func name(_ d: StudioDrill, exerciseName: (String) -> String) -> String {
        if let id = d.exerciseId { return exerciseName(id) }
        guard let key = d.key else { return String(localized: "Drill") }
        return keyName(key) ?? key.replacingOccurrences(of: "-", with: " ").capitalized
    }

    /// The engine's fixed drill keys in the app's language (the mobility set and the Otago balance moves).
    static func keyName(_ key: String) -> String? {
        switch key {
        case "hip-90-90": return String(localized: "Hip 90/90")
        case "thoracic-rotation": return String(localized: "Upper back rotation")
        case "worlds-greatest-stretch": return String(localized: "World's greatest stretch")
        case "ankle-rocks": return String(localized: "Ankle rocks")
        case "couch-stretch": return String(localized: "Couch stretch")
        case "cat-cow": return String(localized: "Cat and cow")
        case "knee-bend": return String(localized: "Knee bends")
        case "sit-to-stand": return String(localized: "Sit to stand")
        case "heel-raise": return String(localized: "Heel raises")
        case "toe-raise": return String(localized: "Toe raises")
        case "tandem-stand": return String(localized: "Heel-to-toe stand")
        case "one-leg-stand": return String(localized: "Stand on one leg")
        case "sideways-walk": return String(localized: "Sideways walking")
        case "backward-walk": return String(localized: "Backwards walking")
        case "heel-walk": return String(localized: "Heel walking")
        case "toe-walk": return String(localized: "Toe walking")
        case "tandem-walk": return String(localized: "Heel-to-toe walking")
        case "walk-and-turn": return String(localized: "Walk and turn around")
        case "wall-slide": return String(localized: "Wall slides")
        case "hip-circles": return String(localized: "Hip circles")
        case "wrist-circles": return String(localized: "Wrist and finger circles")
        case "side-lunge-stretch": return String(localized: "Side lunge stretch")
        default: return nil
        }
    }

    static func dose(_ d: StudioDrill) -> String {
        let time = d.seconds >= 60 ? String(localized: "\(d.seconds / 60) min") : String(localized: "\(d.seconds) s")
        let side = d.perSide ? String(localized: " per side") : ""
        return d.rounds > 1 ? "\(d.rounds) × \(time)\(side)" : "\(time)\(side)"
    }
}

/// The balance levels' words (round-2 plan E slice 6).
enum StudioBalanceText {
    static func level(_ level: Int) -> String {
        switch level {
        case 2: return String(localized: "Level 2: hold on with one hand only, as lightly as you can.")
        case 3: return String(localized: "Level 3: hold the standing moves longer, 90 seconds each.")
        default: return String(localized: "Level 4: while you balance, turn your head and look around now and then.")
        }
    }

    static func cue(_ key: String) -> String? {
        switch key {
        case "one-hand": return String(localized: "One hand on the counter, lightly")
        case "eyes": return String(localized: "Turn your head and look around")
        default: return nil
        }
    }
}

/// The sentences behind `StudioNutrition.SessionLine`.
enum StudioNutritionText {
    static func line(_ l: StudioNutrition.SessionLine) -> String {
        switch l {
        case .lowEnergy:
            return String(localized: "Training a lot while eating little for a while can hurt health and performance. If it lasts, talk to a doctor or sports dietitian.")
        case .raceLoading(let days):
            return String(localized: "Race in \(days) days: more carbohydrate for the last 36 to 48 hours, about 10 to 12 g per kg.")
        case .longTomorrow:
            return String(localized: "Long session tomorrow: a carbohydrate-rich dinner helps.")
        case .fuelOnTheWay(let grams):
            return grams.upperBound > 60
                ? String(localized: "Up to 90 g an hour, from mixed sugars.")
                : String(localized: "On the way: 30 to 60 g of carbohydrate an hour.")
        case .protein:
            return String(localized: "A strength day: reach your protein target. Above about 1.6 g per kg, more protein adds little muscle.")
        }
    }
}
#endif
