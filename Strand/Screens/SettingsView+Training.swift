// The Training card of Settings, split out of SettingsView.swift.
// Members are internal so the rest of SettingsPageContent reaches them.


import SwiftUI
import StrandCore
#if os(macOS)
import AppKit
#endif
#if os(iOS)
import UIKit
#endif
import UniformTypeIdentifiers
import PhotosUI
import StrandDesign
import StrandAnalytics
import WhoopStore
import StrandTraining
import WhoopProtocol

// Menu colours (2026-12-18): nearly every row on Training is the training topic, more rows than there are hues.
// Each group keeps its colours apart: the first training row of a group keeps orange and the others name a free
// hue (`hue:`) by what they are, a bell red, a sun yellow.
extension SettingsPageContent {
    // MARK: - Training

    @ViewBuilder
    var trainingCard: some View {
        if NoopVisualStyle.skin == .forge {
            trainingGroups
        } else {
            trainingClassicCard
        }
    }

    var trainingSetEffortRow: some View {
        SettingsChoiceRow(icon: SettingsIcon("gauge.with.needle"), title: "Set effort",
                          info: Text("“Reps left” (RIR) counts how many more you could have done, “1 to 10” (RPE) rates how hard the set was. Off hides the question and keeps the ratings you already logged."),
                          caption: Text("Asks after each set how hard it was."), options: [
            (TrainingEffortPreference.off.rawValue, Text("Off")),
            (TrainingEffortPreference.rir.rawValue, Text("Reps left")),
            (TrainingEffortPreference.rpe.rawValue, Text("1 to 10"))],
                          selection: $trainingEffortRaw) {
            FormRow(icon: SettingsIcon("gauge.with.needle"), label: "Set effort") {
                Picker("Set effort", selection: $trainingEffortRaw) {
                    Text("Off").tag(TrainingEffortPreference.off.rawValue)
                    Text("RIR").tag(TrainingEffortPreference.rir.rawValue)
                    Text("RPE").tag(TrainingEffortPreference.rpe.rawValue)
                }.labelsHidden().pickerStyle(.menu)
            }
        }
    }

    var trainingSessionRatingRow: some View {
        SettingsChoiceRow(icon: SettingsIcon("star.fill"), title: "Session rating",
                          info: Text("A session rating improves load estimates when heart rate misses muscular effort. “When useful” asks after strength, swimming and other demanding sessions. You can always rate a session later."),
                          caption: Text("Asks after a workout how hard it was. With rated sets the answer is already filled in."), options: [
            (SessionRatingPrompt.off.rawValue, Text("Off")),
            (SessionRatingPrompt.whenUseful.rawValue, Text("When useful")),
            (SessionRatingPrompt.always.rawValue, Text("Always"))],
                          selection: $sessionRatingPromptRaw) {
            FormRow(icon: SettingsIcon("star.fill"), label: "Session rating") {
                Picker("Session rating", selection: $sessionRatingPromptRaw) {
                    Text("Off").tag(SessionRatingPrompt.off.rawValue)
                    Text("When useful").tag(SessionRatingPrompt.whenUseful.rawValue)
                    Text("Always").tag(SessionRatingPrompt.always.rawValue)
                }.labelsHidden().pickerStyle(.menu)
            }
        }
        .onChange(of: sessionRatingPromptRaw) { _ in
            Task { await model.repo.refreshSessionRatingReminders() }
        }
    }

    /// Drawn with the other units on Language & Units, its one place; Training links to it.
    var trainingWeightUnitRow: some View {
        SettingsChoiceRow(icon: SettingsIcon("dumbbell.fill", hue: .green), title: "Weights in training",
                          caption: Text("Your saved workouts stay the same."), options: TrainingWeightUnit.allCases.map { ($0.rawValue, Text($0.label)) },
                          selection: trainingWeightUnitBinding) {
            FormRow(icon: SettingsIcon("scalemass.fill"), label: "Weights in training") {
                Picker("Weights in training", selection: trainingWeightUnitBinding) {
                    ForEach(TrainingWeightUnit.allCases) { unit in
                        Text(unit.label).tag(unit.rawValue)
                    }
                }.labelsHidden().pickerStyle(.menu)
            }
        }
    }

    var trainingWeightStepRow: some View {
        FormRow(icon: SettingsIcon("plusminus", hue: .green), label: "Weight step",
                info: Text("Used by the − and + buttons for dumbbells, machines and cables. Barbell exercises step by two of the smallest plates saved in the plate calculator. You can also type any weight directly."),
                caption: Text("How much each tap on − and + changes a weight.")) {
            Picker("Weight step", selection: trainingWeightIncrementBinding) {
                ForEach(trainingWeightUnit == .pounds
                        ? TrainingPreferences.imperialWeightIncrementChoicesKg
                        : TrainingPreferences.weightIncrementChoices, id: \.self) { value in
                    Text(TrainingPreferences.formattedWeight(value, unit: trainingWeightUnit)).tag(value)
                }
            }.labelsHidden().pickerStyle(.menu).settingsMenuTint(classic: StrandPalette.accent)
        }
    }

    /// One step per kind of equipment (round-2 plan D.4); "Same as weight step" leaves the kind on the step above. The choice is one short word, so the four rows look alike.
    var trainingWeightStepsRows: some View {
        SettingsRowStack {
            trainingWeightStepsRow("Dumbbells", "dumbbell.fill", \.dumbbellKg, hue: .indigo)
            trainingWeightStepsRow("Machines", "gearshape.fill", \.machineKg, hue: .blue)
            trainingWeightStepsRow("Kettlebells", "scalemass", \.kettlebellKg, hue: .brown)
            trainingWeightStepsRow("Cables", "cable.connector", \.cableKg, hue: .teal)
        }
    }

    func trainingWeightStepsRow(_ label: LocalizedStringKey, _ symbol: String,
                                        _ path: WritableKeyPath<WeightSteps, Double?>,
                                        hue: AppleInspiredColorRole? = nil) -> some View {
        let binding = Binding<Double>(
            get: { TrainingPreferences.weightSteps[keyPath: path] ?? 0 },
            set: { value in
                var steps = TrainingPreferences.weightSteps
                steps[keyPath: path] = value > 0 ? value : nil
                TrainingPreferences.setWeightSteps(steps)
                trainingWeightStepsRevision += 1
            })
        return FormRow(icon: SettingsIcon(symbol, hue: hue), label: label) {
            Picker(label, selection: binding) {
                Text("As above").tag(0.0)
                ForEach(trainingWeightUnit == .pounds
                        ? TrainingPreferences.imperialWeightIncrementChoicesKg
                        : TrainingPreferences.weightIncrementChoices, id: \.self) { value in
                    Text(TrainingPreferences.formattedWeight(value, unit: trainingWeightUnit)).tag(value)
                }
            }.labelsHidden().pickerStyle(.menu).settingsMenuTint(classic: StrandPalette.accent)
        }
        // A new value redraws the menu. The symbol is part of the id: the settings card reads its rows by id, and four
        // rows with one id were drawn as the third of them, four times.
        .id("\(symbol)-\(trainingWeightStepsRevision)")
    }

    var trainingNewExerciseSetsStepper: some View {
        Stepper(value: $trainingNewExerciseSets,
                in: 1...6) {
            trainingLabel("Sets for a new exercise: \(trainingNewExerciseSets)", "square.stack.fill", hue: .purple,
                          caption: "Ready when you add an exercise.")
        }.font(SettingsRowFont.value)
    }

    var trainingDefaultRestStepper: some View {
        Stepper(value: $trainingRestSeconds,
                in: 0...600, step: 15) {
            trainingLabel("Default rest: \(trainingRestSeconds) sec", "timer")
        }.font(SettingsRowFont.value)
    }

    var trainingWarmupRestStepper: some View {
        Stepper(value: $trainingWarmupRestSeconds, in: 0...300, step: 15) {
            trainingLabel("Warm-up rest: \(trainingWarmupRestSeconds) sec", "flame.fill", hue: .red)
        }.font(SettingsRowFont.value)
    }

    var trainingRestPauseStepper: some View {
        Stepper(value: $trainingRestPauseSeconds, in: 5...60, step: 5) {
            trainingLabel("Rest-pause: \(trainingRestPauseSeconds) sec", "pause.fill", hue: .mint,
                          caption: "The short breath inside one hard set.")
        }.font(SettingsRowFont.value)
    }

    /// A training setting's name: with its tile in the new design, as plain text in the classic look.
    @ViewBuilder
    func trainingLabel(_ title: LocalizedStringKey, _ symbol: String, hue: AppleInspiredColorRole? = nil,
                       caption: LocalizedStringKey? = nil) -> some View {
        if NoopVisualStyle.skin == .forge {
            SettingsRowLabel(icon: SettingsIcon(symbol, hue: hue), title: Text(title), caption: caption.map { Text($0) })
        } else {
            Text(title)
        }
    }

    var trainingTimerToggles: some View {
        SettingsRowStack {
            Toggle(isOn: $trainingTimerFeedback) {
                trainingLabel("Show a notification", "bell.fill", hue: .red, caption: "Notifies you when rest or a timed set ends")
            }
            Toggle(isOn: $trainingSound) { trainingLabel("Play a sound", "speaker.wave.2.fill", hue: .pink) }.disabled(!trainingTimerFeedback)
            Toggle(isOn: $trainingHaptics) {
                trainingLabel("Vibration", "iphone.radiowaves.left.and.right",
                              caption: "Vibrates when you complete a set and, with the notification on, when a timer ends")
            }
            Toggle(isOn: $trainingStrapRestBuzz) {
                trainingLabel("Buzz the strap 5 seconds early", "waveform", hue: .cyan,
                              caption: "The strap vibrates three times five seconds before a rest ends")
            }
        }
    }

    var trainingDoubleTapToggle: some View {
        Toggle(isOn: $trainingStrapDoubleTap) {
            trainingLabel("Strap double-tap completes a set", "hand.tap.fill",
                          caption: "One buzz confirms it. A quick second tap is ignored.")
        }
    }

    /// The level in force: nothing stored reads as everything.
    var trainingDetail: Binding<String> {
        Binding(get: { WorkoutDetail.resolve(trainingDetailRaw).rawValue }, set: { trainingDetailRaw = $0 })
    }

    var trainingDetailRow: some View {
        FormRow(label: "How much to show") {
            Picker("How much to show", selection: trainingDetail) {
                ForEach(WorkoutDetail.allCases, id: \.self) { Text(WorkoutDetailText.title($0)).tag($0.rawValue) }
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    var trainingWorkoutViewRow: some View {
        FormRow(label: "Workout view") {
            Picker("Workout view", selection: $trainingLayoutRaw) {
                Text("Focus").tag("focus"); Text("List").tag("list"); Text("Compact").tag("compact")
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    var trainingExerciseMediaRow: some View {
        FormRow(label: "Exercise media") {
            Picker("Exercise media", selection: $trainingMediaRaw) {
                Text("Large").tag(TrainingMediaPresentation.large.rawValue)
                Text("Small").tag(TrainingMediaPresentation.small.rawValue)
                Text("Hidden").tag(TrainingMediaPresentation.hidden.rawValue)
            }.labelsHidden().pickerStyle(.menu)
        }
    }

    var trainingKeepScreenOnToggle: some View {
        Toggle(isOn: $workoutKeepScreenOn) { trainingLabel("Keep screen on during a workout", "sun.max.fill", hue: .yellow,
                                                                caption: "Uses more battery and leaves the unlocked screen visible.") }
    }

    /// The new design's training page: four titled cards, and every setting that is not plain by its name says in one
    /// sentence what it does.
    var trainingGroups: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.sectionSpacing) {
            SettingsListGroup(title: "Logging sets") {
                trainingSetEffortRow
                trainingSessionRatingRow
                trainingWeightStepRow
                trainingWeightStepsRows
                trainingNewExerciseSetsStepper
                SettingsNavRow(icon: (symbol: "scalemass.fill", id: "training"), title: "Weight unit",
                               value: trainingWeightUnit.label, page: .languageUnits)
            }
            SettingsListGroup(title: "Rest times") {
                trainingDefaultRestStepper
                trainingWarmupRestStepper
                trainingRestPauseStepper
                SettingsNavRow(icon: (symbol: "timer", id: "training"), hue: .teal, title: "Rest timer", route: .restRules)
                SettingsNavRow(icon: (symbol: "flame", id: "training"), hue: .yellow, title: "Warm-up steps", route: .warmupSteps)
            }
            SettingsListGroup(title: "When a timer ends",
                              info: Text("While the workout is open, a timer ends with the sound only, without a banner. While it is minimized, the notification shows as usual.")) {
                trainingTimerToggles
                #if os(iOS)
                // The Lock Screen display is a Live Activity whose one switch lives on the Notifications
                // page; this row leads there rather than repeating it (its default follows live heart rate).
                SettingsNavRow(icon: (symbol: "lock.iphone", id: "notifications"), hue: .indigo,
                               title: "Lock Screen display",
                               page: .notifications)
                #endif
            }
            SettingsListGroup(title: "During a workout") {
                trainingDoubleTapToggle
                trainingKeepScreenOnToggle
                SettingsPreviewTiles(title: "How much to show",
                                     info: Text(WorkoutDetailText.all),
                                     options: WorkoutDetail.allCases.map { ($0.rawValue, Text(WorkoutDetailText.title($0))) },
                                     selection: trainingDetail) { raw in
                    LayoutPreview(blocks: raw == WorkoutDetail.guided.rawValue ? [46] : raw == WorkoutDetail.normal.rawValue ? [14, 14, 14]
                                    : [8, 8, 8, 8, 8])
                }
                SettingsPreviewTiles(title: "Workout view", options: [
                    ("focus", Text("Focus")), ("list", Text("List")), ("compact", Text("Compact")),
                ], selection: $trainingLayoutRaw) { raw in
                    LayoutPreview(blocks: raw == "focus" ? [40, 8, 8] : raw == "list" ? [14, 14, 14] : [7, 7, 7, 7, 7])
                }
                SettingsPreviewTiles(title: "Exercise media", options: [
                    (TrainingMediaPresentation.large.rawValue, Text("Large")),
                    (TrainingMediaPresentation.small.rawValue, Text("Small")),
                    (TrainingMediaPresentation.hidden.rawValue, Text("Hidden")),
                ], selection: $trainingMediaRaw) { raw in
                    LayoutPreview(blocks: raw == TrainingMediaPresentation.large.rawValue ? [36, 10, 10]
                                  : raw == TrainingMediaPresentation.small.rawValue ? [16, 14, 14] : [12, 12])
                }
                SettingsNavRow(icon: (symbol: "arrow.down.circle", id: "exerciseMedia"),
                               title: "Manage offline exercise media",
                               accessibilityLabel: "Manage offline exercise media",
                               route: .exerciseMedia)
                SettingsNavRow(icon: (symbol: "dumbbell", id: "training"),
                               title: "Available equipment",
                               route: .equipment)
                SettingsNavRow(icon: (symbol: "scalemass.fill", id: "training"), hue: .green,
                               title: "Weights I have",
                               route: .ownedWeights)
            }
        }
        .font(StrandFont.body)
        .toggleStyle(SwitchToggleStyle(tint: StrandPalette.chargeColor))
        .toggleStyle(.switch)
        .appleInspiredTint("settings.controls")
    }

    /// The classic look's training card (the new design draws `trainingGroups`).
    var trainingClassicCard: some View {
        SettingsSection(icon: "dumbbell.fill", title: "Training",
                        blurb: "Logging sets, rest timers and the workout screen.") {
            SettingsRowStack {
                trainingGroupLabel("Logging sets")
                trainingSetEffortRow
                Text("RIR counts the repetitions left in reserve; RPE rates the set from 1 to 10. Off hides per-set effort entry and keeps ratings you already logged.")
                    .settingsCaption()
                rowDivider
                trainingSessionRatingRow
                Text("A session rating improves load estimates when heart rate misses muscular effort. “When useful” asks after strength, swimming and other demanding sessions. You can always rate a session later.")
                    .settingsCaption()
                rowDivider
                trainingWeightStepRow
                Text("Used by the − and + buttons for dumbbells, machines and cables. Barbell exercises step by two of the smallest plates saved in the plate calculator. You can also type any weight directly.")
                    .settingsCaption()
                rowDivider
                trainingGroupLabel("Weight steps")
                trainingWeightStepsRows
                Text("The smallest jump each kind of equipment allows. The barbell uses two of your smallest plates.")
                    .settingsCaption()
                rowDivider
                trainingNewExerciseSetsStepper
                rowDivider
                trainingGroupLabel("Rest times")
                trainingDefaultRestStepper
                rowDivider
                trainingWarmupRestStepper
                rowDivider
                trainingRestPauseStepper
                rowDivider
                SettingsNavRow(title: "Rest timer", route: .restRules)
                rowDivider
                SettingsNavRow(title: "Warm-up steps", route: .warmupSteps)
                rowDivider
                SettingsNavRow(title: "Weights I have", route: .ownedWeights)
                rowDivider
                trainingGroupLabel("When a timer ends")
                trainingTimerToggles
                Text("While the workout is open, a timer ends with the sound only, without a banner. While it is minimized, the notification shows as usual.")
                    .settingsCaption()
                #if os(iOS)
                rowDivider
                // The Lock Screen display is a Live Activity whose one switch lives on the Notifications
                // page; this row leads there rather than repeating it (its default follows live heart rate).
                SettingsNavRow(icon: (symbol: "lock.iphone", id: "notifications"), hue: .indigo,
                               title: "Lock Screen display",
                               subtitle: "Sets and rest countdown while a workout runs. Separate from the notification.",
                               page: .notifications)
                #endif
                rowDivider
                trainingGroupLabel("Strap")
                trainingDoubleTapToggle
                Text("One buzz confirms it. A quick second tap is ignored.")
                    .settingsCaption()
                rowDivider
                trainingGroupLabel("During a workout")
                trainingDetailRow
                rowDivider
                trainingWorkoutViewRow
                rowDivider
                trainingExerciseMediaRow
                rowDivider
                SettingsNavRow(icon: (symbol: "arrow.down.circle", id: "exerciseMedia"),
                               title: "Manage offline exercise media",
                               accessibilityLabel: "Manage offline exercise media",
                               route: .exerciseMedia)
                rowDivider
                SettingsNavRow(icon: (symbol: "dumbbell", id: "training"),
                               title: "Available equipment",
                               route: .equipment)
                rowDivider
                trainingKeepScreenOnToggle
                Text("Uses more battery and leaves the unlocked screen visible.")
                    .settingsCaption()
                rowDivider
                Text("Every unit, also the one for weights in training, is under Language & Units.")
                    .settingsCaption()
            }
            .toggleStyle(.switch)
            .appleInspiredTint("settings.controls")
        }
    }

    /// A small heading over one group of the Training card, so its long list reads in parts.
    func trainingGroupLabel(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(StrandFont.overline)
            .tracking(StrandFont.overlineTracking)
            // Upper case like every other group name in the new design (Android draws it the same way).
            .textCase(NoopVisualStyle.skin == .forge ? .uppercase : nil)
            .foregroundStyle(StrandPalette.textTertiary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, NoopMetrics.space2)
            .padding(.bottom, NoopMetrics.space1)
            .accessibilityAddTraits(.isHeader)
    }
}
