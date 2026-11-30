import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The safety record as the iPhone keeps it (`TrainingSafety.settingsKey`), changed in one place so every change
/// reads the guidance again.
enum TrainingSafetyPrefs {
    static func load(_ d: UserDefaults = .standard) -> TrainingSafety.Settings {
        TrainingSafety.Settings.decode(d.string(forKey: TrainingSafety.settingsKey))
    }

    @MainActor
    static func change(repo: Repository, _ edit: (inout TrainingSafety.Settings) -> Void) {
        var s = load()
        edit(&s)
        UserDefaults.standard.set(s.encoded(), forKey: TrainingSafety.settingsKey)
        Task { await repo.refreshTrainingGuidance() }
    }
}

/// "Not feeling well?" (Q67): the warning signs to tick. Saving any of them pauses advice, step ups and tests until
/// the wearer says it has been checked.
struct TrainingUnwellSheet: View {
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var picked: Set<TrainingSafety.WarningSign> = []

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(TrainingSafety.WarningSign.allCases, id: \.self) { sign in
                        Toggle(TrainingFlagshipText.warningSign(sign), isOn: Binding(
                            get: { picked.contains(sign) },
                            set: { on in if on { picked.insert(sign) } else { picked.remove(sign) } }))
                    }
                } header: {
                    Text(TrainingFlagshipText.unwellPrompt)
                } footer: {
                    Text(TrainingFlagshipText.doctorNoteBody)
                }
            }
            .navigationTitle(TrainingFlagshipText.unwellTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(TrainingFlagshipText.cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TrainingFlagshipText.save) {
                        let signs = TrainingSafety.WarningSign.allCases.filter(picked.contains)
                        TrainingSafetyPrefs.change(repo: repo) { $0.report(signs, today: Repository.localDayKey(Date())) }
                        dismiss()
                    }
                    .disabled(picked.isEmpty)
                }
            }
        }
    }
}

/// The notes the safety layer asks a surface to show (`TrainingSafety.Constraints`): the doctor note while a warning
/// sign is open, the pregnancy and postpartum signs, the clearance note, the RED-S note and the pulse question.
struct TrainingSafetyNotes: View {
    let constraints: TrainingSafety.Constraints
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            if constraints.doctorNote {
                note(TrainingFlagshipText.doctorNoteTitle, TrainingFlagshipText.doctorNoteBody,
                     symbol: "cross.case.fill", tint: StrandPalette.statusCritical) {
                    Button(TrainingFlagshipText.clearWarnings) {
                        TrainingSafetyPrefs.change(repo: repo) { $0.clearWarnings() }
                    }
                    .font(StrandFont.subhead.weight(.semibold))
                }
            }
            if constraints.showWarningSigns {
                let postpartum = constraints.reasons.contains(.postpartum)
                note(postpartum ? TrainingFlagshipText.postpartumTitle : TrainingFlagshipText.pregnancyTitle,
                     [TrainingFlagshipText.pregnancyWarningSigns, TrainingFlagshipText.pregnancyHolds,
                      postpartum ? TrainingFlagshipText.postpartumClearance : nil].compactMap { $0 }.joined(separator: " "),
                     symbol: "heart.text.square.fill", tint: StrandPalette.statusWarning) { EmptyView() }
            } else if constraints.clearanceNote {
                note(TrainingFlagshipText.clearanceNote, nil, symbol: "stethoscope", tint: StrandPalette.textSecondary) {
                    EmptyView()
                }
            }
            if constraints.professionalNote {
                note(TrainingFlagshipText.professionalNoteTitle, TrainingFlagshipText.professionalNoteBody,
                     symbol: "leaf.fill", tint: StrandPalette.statusWarning) { EmptyView() }
            }
            if constraints.askPulseMedication {
                note(TrainingFlagshipText.pulseQuestionTitle, TrainingFlagshipText.pulseQuestionBody,
                     symbol: "waveform.path.ecg", tint: StrandPalette.textSecondary) {
                    HStack(spacing: NoopMetrics.space3) {
                        Button(TrainingFlagshipText.yes) { TrainingSafetyPrefs.change(repo: repo) { $0.pulseMedication = true } }
                        Button(TrainingFlagshipText.no) { TrainingSafetyPrefs.change(repo: repo) { $0.pulseMedication = false } }
                    }
                    .font(StrandFont.subhead.weight(.semibold))
                }
            }
        }
    }

    private func note<Actions: View>(_ title: String, _ body: String?, symbol: String, tint: Color,
                                     @ViewBuilder actions: () -> Actions) -> some View {
        let actionView = actions()
        return NoopCard(tint: tint) {
            HStack(alignment: .top, spacing: NoopMetrics.space3) {
                Image(systemName: symbol).font(StrandFont.headline).foregroundStyle(tint).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                    if let body {
                        Text(body).font(StrandFont.subhead).foregroundStyle(StrandPalette.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    actionView
                }
                Spacer(minLength: 0)
            }
        }
    }
}

/// "Health and safety" (Q67, Q68): pregnancy or the time after a birth, the health check and the pulse question.
/// Every answer stays on the phone and can be changed or taken back.
struct TrainingSafetySettings: View {
    @EnvironmentObject private var repo: Repository
    @State private var settings = TrainingSafetyPrefs.load()

    var body: some View {
        NoopCard {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text(TrainingFlagshipText.healthAndSafety).font(StrandFont.headline).foregroundStyle(StrandPalette.textPrimary)
                Picker(TrainingFlagshipText.pregnancy, selection: Binding(
                    get: { settings.lifeState },
                    set: { state in
                        TrainingSafetyPrefs.change(repo: repo) {
                            $0.lifeState = state
                            $0.lifeStateSince = state == .none ? nil : Repository.localDayKey(Date())
                        }
                        settings = TrainingSafetyPrefs.load()
                    })) {
                    Text(TrainingFlagshipText.notPregnant).tag(TrainingSafety.LifeState.none)
                    Text(TrainingFlagshipText.pregnant).tag(TrainingSafety.LifeState.pregnant)
                    Text(TrainingFlagshipText.afterBirth).tag(TrainingSafety.LifeState.postpartum)
                }
                answer(TrainingFlagshipText.knownCondition, TrainingFlagshipText.knownConditionCaption,
                       value: settings.knownCondition) { v in
                    TrainingSafetyPrefs.change(repo: repo) { $0.knownCondition = v }
                    settings = TrainingSafetyPrefs.load()
                }
                answer(TrainingFlagshipText.pulseQuestionTitle,
                       TrainingFlagshipText.pulseCaption,
                       value: settings.pulseMedication) { v in
                    TrainingSafetyPrefs.change(repo: repo) { $0.pulseMedication = v }
                    settings = TrainingSafetyPrefs.load()
                }
            }
        }
    }

    private func answer(_ title: String, _ caption: String, value: Bool?, set: @escaping (Bool?) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Picker(title, selection: Binding(get: { value.map { $0 ? 1 : 0 } ?? -1 },
                                             set: { set($0 < 0 ? nil : $0 == 1) })) {
                Text(TrainingFlagshipText.notAnswered).tag(-1)
                Text(TrainingFlagshipText.yes).tag(1)
                Text(TrainingFlagshipText.no).tag(0)
            }
            Text(caption).font(StrandFont.caption).foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One walking or running plan as the iPhone reads it: its settings, the step the wearer is on and this week's days.
struct TrainingLadderState: Equatable {
    let plan: LadderPlan
    let step: Int
    let week: [PlannedDay]

    @MainActor
    static func read(repo: Repository, kind: LadderPlan.Kind, hold: Bool) async -> TrainingLadderState? {
        guard let plan = LadderPlan.decode(UserDefaults.standard.string(forKey: kind.settingsKey)),
              let store = await repo.storeHandle() else { return nil }
        let today = Repository.localDayKey(Date())
        let done = (try? await store.plannedDays(from: plan.startedOn, to: today, source: kind.source)) ?? []
        let step = LadderProgress.currentStep(plan: plan, done: done, today: today, holdProgression: hold)
        let week = (try? await store.plannedDays(from: PlannedWeek.addDays(today, -3), to: PlannedWeek.addDays(today, 6),
                                                 source: kind.source)) ?? []
        return TrainingLadderState(plan: plan, step: step, week: week)
    }
}

/// Setting up a walking or running plan (Q37, Q69): which, how, which days and where to start.
struct TrainingLadderSetupSheet: View {
    let kind: LadderPlan.Kind
    var onSaved: () -> Void = {}
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var tier: LadderPlan.Tier = .beginner
    @State private var days: Set<TrainingWeekday> = [.monday, .wednesday, .saturday]
    @State private var startStep = 0

    private var ladder: [LadderStep] { LadderCatalog.ladder(kind: kind, tier: tier) }

    /// The weekday's name in the app's language (Calendar's symbols start on Sunday).
    static func weekdayName(_ day: TrainingWeekday) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = AppLanguage.activeLocale
        return calendar.weekdaySymbols[day.rawValue % 7]
    }

    var body: some View {
        NavigationStack {
            Form {
                if kind == .run {
                    Section {
                        Picker("Plan", selection: $tier) {
                            ForEach(LadderPlan.Tier.allCases, id: \.self) { Text(TrainingFlagshipText.tierName($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section(TrainingFlagshipText.days) {
                    ForEach(TrainingWeekday.allCases, id: \.self) { day in
                        Toggle(Self.weekdayName(day), isOn: Binding(
                            get: { days.contains(day) },
                            set: { on in if on { days.insert(day) } else { days.remove(day) } }))
                    }
                }
                Section {
                    Picker(TrainingFlagshipText.startAt, selection: $startStep) {
                        ForEach(ladder.indices, id: \.self) { i in
                            Text(TrainingFlagshipText.stepOf(i, ladder.count)).tag(i)
                        }
                    }
                    if ladder.indices.contains(startStep) {
                        Text(TrainingFlagshipText.session(ladder[startStep])).font(StrandFont.caption)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                } footer: {
                    Text(TrainingFlagshipText.painNote)
                }
            }
            .navigationTitle(TrainingFlagshipText.planName(kind))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(TrainingFlagshipText.cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(TrainingFlagshipText.startPlan) {
                        let plan = LadderPlan(kind: kind, tier: tier,
                                              weekdays: TrainingWeekday.allCases.filter(days.contains),
                                              startedOn: Repository.localDayKey(Date()), startStep: startStep)
                        UserDefaults.standard.set(plan.encoded(), forKey: kind.settingsKey)
                        Task {
                            await repo.refreshTrainingGuidance()
                            onSaved()
                        }
                        dismiss()
                    }
                    .disabled(days.isEmpty)
                }
            }
            .onChangeCompat(of: tier) { _ in startStep = 0 }
        }
    }
}
