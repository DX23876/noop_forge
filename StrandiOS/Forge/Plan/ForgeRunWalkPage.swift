#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// Running with walking breaks: one question and the days, then the plan's stages up to five kilometres in one go. Nobody
/// skips a stage; the plan moves on from how the runs went and the wearer can always slow it down.
///
/// Analysis migration required: no.
struct ForgeRunWalkPage: View {
    private enum Stage { case loading, failed, stopped, offer, standing(StudioController.RunWalkState) }

    @WatchedRepository(.refresh, .data(.strength), .data(.workouts), .guidance) private var repo: Repository
    @UnobservedAppModel private var appModel: AppModel
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @AppStorage(LadderPlan.Kind.run.settingsKey) private var olderRaw = ""
    @StateObject private var studio = StudioController()
    @State private var stage: Stage = .loading
    @State private var answer: StudioRunWalk.Now?
    @State private var days: Set<TrainingWeekday> = []
    /// The older running plan and the step it stands on, which this one goes on from.
    @State private var olderStep: Int?
    @State private var busy = false
    @State private var problem: String?
    @State private var askFailed = false
    @State private var guided: StudioSession?

    private var limits: PlanLimits { PlanSafety.limits(repo.trainingGuidance?.safety ?? TrainingSafety.Constraints()) }
    private var older: LadderPlan? { StudioController.olderRunPlan(olderRaw.isEmpty ? nil : olderRaw) }

    var body: some View {
        ForgePlainPage(title: AppPages.title(.runWalk), tab: .training, refresh: { await load() }) {
            switch stage {
            case .loading: ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .failed: ForgeStateLine(.failed(retry: { Task { await load() } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .stopped: stopped
            case .offer: offer
            case .standing(let s): standing(s)
            }
        }
        .task(id: repo.reloadKeyWithCaches(.strength, .workouts)) { await load() }
        .fullScreenCover(item: $guided) { session in
            if case .standing(let s) = stage {
                StudioGuidedSessionView(session: session, profile: s.plan.setup.effectiveProfile(studio.profile), heartRate: { appModel.bpm },
                                        onFinish: { finish in
                                            Task {
                                                await studio.recordGuided(session, plan: s.plan, week: s.week, finish: finish, repo: repo)
                                                await load()
                                            }
                                        },
                                        exerciseName: studio.exerciseName, planId: s.plan.id, week: s.week)
            }
        }
    }

    private func load() async {
        guard await repo.storeHandle() != nil else { stage = .failed; return }
        await studio.load(repo: repo)
        if let state = await studio.runWalkState(repo: repo) { stage = .standing(state); return }
        guard !limits.stop else { stage = .stopped; return }
        do { olderStep = try await studio.olderRunStep(older, repo: repo) } catch { stage = .failed; return }
        if days.isEmpty { days = Set(StudioFirstSteps.suggestedDays(today: studio.today, count: 3)) }
        stage = .offer
    }

    // MARK: Taking it up

    private var stopped: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "stethoscope").font(ForgeFont.text(.title, .medium)).foregroundStyle(ForgeColor.trainingAccent).accessibilityHidden(true)
            Text(verbatim: RunWalkText.safety.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            Text("The app starts no running plan while a warning sign is open.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private var ready: Bool { (answer != nil || olderStep != nil) && StudioRunWalk.dayRange.contains(days.count) }

    @ViewBuilder private var offer: some View {
        StudioPhotoHeader(photo: StudioKind.photo(.running), title: RunWalkText.goal.words, height: 200)
            .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        Text(verbatim: RunWalkText.pitch.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        if let olderStep {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: RunWalkText.olderPlan.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Text(verbatim: RunWalkText.step(StudioRunWalk.ladder[olderStep]).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        } else {
            question
        }
        whichDays
        Text(verbatim: RunWalkText.safety.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        if let problem { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
        StudioFirstButton(title: olderStep == nil ? String(localized: "Start this plan") : String(localized: "Yes, go on with this one"), symbol: "figure.run", busy: busy) {
            Task { await start() }
        }
        .disabled(!ready || busy).opacity(ready ? 1 : 0.5)
        if !ready {
            Text(answer == nil && olderStep == nil ? "Answer the question first." : "Choose two to four days.")
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(RunWalkText.question.words)
            ForgeGroup {
                ForEach(Array(StudioRunWalk.Now.allCases.enumerated()), id: \.element) { index, choice in
                    if index > 0 { ForgeRowDivider(inset: 16) }
                    Button { answer = choice } label: {
                        HStack(spacing: 12) {
                            Text(verbatim: RunWalkText.now(choice).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                            Image(systemName: answer == choice ? "checkmark.circle.fill" : "circle").font(ForgeFont.text(.title3))
                                .foregroundStyle(answer == choice ? ForgeColor.trainingAccent : ForgeColor.tertiary).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(answer == choice ? .isSelected : [])
                }
            }
            .strandHaptic(.selection, trigger: answer)
        }
    }

    private var whichDays: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(String(localized: "On which days?"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                ForEach(ordered, id: \.self) { day in
                    let on = days.contains(day)
                    Button {
                        if on { days.remove(day) } else if days.count < StudioRunWalk.dayRange.upperBound { days.insert(day) }
                    } label: {
                        Text(verbatim: StudioWeekdayText.short(day)).font(ForgeFont.text(.callout, on ? .semibold : .regular))
                            .foregroundStyle(on ? ForgeColor.onTrainingAccent : ForgeColor.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Capsule().fill(on ? ForgeColor.trainingFill : ForgeColor.card)).contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: StudioWeekdayText.name(day))).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("Two to four days, best with a day off between them.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ordered: [TrainingWeekday] {
        let all = TrainingWeekday.allCases.sorted { $0.rawValue < $1.rawValue }
        guard TrainingWeekStart(rawValue: weekStartRaw) == .sunday, let sunday = all.firstIndex(of: .sunday) else { return all }
        return Array(all[sunday...]) + Array(all[..<sunday])
    }

    private func start() async {
        busy = true
        problem = nil
        defer { busy = false }
        do {
            try await studio.startRunWalk(answer: answer, days: days, older: older, weekStart: TrainingWeekStart(rawValue: weekStartRaw) ?? .monday,
                                          limits: limits, repo: repo)
            if older != nil { olderRaw = "" }
            await load()
        } catch { problem = PlanPauseModel.notSaved }
    }

    // MARK: Where it stands

    @ViewBuilder private func standing(_ s: StudioController.RunWalkState) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: StudioKind.photo(.running), eyebrow: RunWalkText.stage(s.at).words, title: RunWalkText.step(StudioRunWalk.ladder[s.shown]).words, height: 220)
            VStack(alignment: .leading, spacing: 14) {
                ladder(s.at)
                Text(verbatim: RunWalkText.next(s.at).words).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                if s.at.reachedOn == nil { Text(verbatim: RunWalkText.easy.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
                when(s)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 0)
        if let latest = s.latest {
            RunWalkAskCard(ask: latest, busy: busy, failed: askFailed) { answer in Task { await give(answer, to: latest) } }
        }
        if s.at.reachedOn == nil { pace }
        if let problem { Text(verbatim: problem).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
    }

    /// Today's run with its start, or when the next one is.
    @ViewBuilder private func when(_ s: StudioController.RunWalkState) -> some View {
        if let pause = s.pause {
            Text(verbatim: PlanPauseWords.head(PlanPauseBook.state(pause, plan: s.plan, today: studio.today))).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            if PageReady.planPause { NavigationLink { ForgePlanPausePage() } label: { link(PlanPauseText.imBack.words) }.buttonStyle(.plain) }
        } else if let today = s.today, !s.todayDone {
            StudioFirstButton(title: DaySessionText.start.words, symbol: "play.fill") { guided = today }
        } else if let next = s.plan.nextSession(after: studio.today) {
            Text("Next run: \(PlanPauseWords.day(next.day))").font(ForgeFont.body).foregroundStyle(ForgeColor.text)
        }
    }

    private func link(_ title: String) -> some View {
        Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText).frame(minHeight: 44).contentShape(Rectangle())
    }

    /// The stages as one row of short bars: done, now, still ahead.
    private func ladder(_ at: StudioRunWalk.Standing) -> some View {
        HStack(spacing: 4) {
            ForEach(StudioRunWalk.ladder.indices, id: \.self) { i in
                Capsule().fill(i < at.step || at.reachedOn != nil ? ForgeColor.trainingAccent : i == at.step ? ForgeColor.trainingAccent.opacity(0.45) : ForgeColor.fill)
                    .frame(height: 8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: RunWalkText.stage(at).words))
    }

    private var pace: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(String(localized: "You set the pace"))
            ForgeGroup {
                ForEach(Array(StudioRunWalk.Change.allCases.enumerated()), id: \.element) { index, change in
                    if index > 0 { ForgeRowDivider(inset: 16) }
                    Button { Task { await set(change) } } label: {
                        Text(verbatim: RunWalkText.change(change).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 52, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).disabled(busy)
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
    }

    private func set(_ change: StudioRunWalk.Change) async {
        busy = true
        problem = nil
        defer { busy = false }
        do { try await studio.changeRunWalk(change, repo: repo); await load() } catch { problem = PlanPauseModel.notSaved }
    }

    private func give(_ answer: LadderProgress.Outcome, to ask: StudioController.RunWalkAsk) async {
        busy = true
        defer { busy = false }
        do {
            try await studio.answerRunWalk(week: ask.week, sessionId: ask.session.id, seconds: nil, distanceM: nil, answer: answer, repo: repo)
            askFailed = false
            await load()
        } catch { askFailed = true }
    }
}
#endif
