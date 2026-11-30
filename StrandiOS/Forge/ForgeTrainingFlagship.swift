#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The flagship training parts on the Training tab (Training Load plan §9.7): the safety notes, the way back after a
/// break, today's moments and the walking and running plans. Everything they show comes from the guidance read and
/// the one plan; the words are `TrainingFlagshipText`, the same Android shows.
struct ForgeTrainingFlagship: View {
    let guidance: TrainingGuidanceReader.Snapshot?
    @EnvironmentObject private var repo: Repository
    @State private var walk: TrainingLadderState?
    @State private var run: TrainingLadderState?
    @State private var setup: LadderPlan.Kind?
    @State private var unwell = false
    @State private var moments: [TrainingMoments.Moment] = []
    @State private var caring = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let guidance {
                if guidance.offerDetailedMode { TrainingModeOfferCard() }
                TrainingSafetyNotes(constraints: guidance.safety)
                if let line = TrainingFlagshipText.comeback(guidance.comeback) {
                    Label(line, systemImage: guidance.comeback.away ? "pause.circle.fill" : "hand.wave.fill")
                        .font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.text)
                        .forgeCard(radius: ForgeRadius.card, padding: 14)
                }
            }
            if !moments.isEmpty { momentsCard }
            bodyCare
            plans
            Button { unwell = true } label: {
                Label(TrainingFlagshipText.unwellTitle, systemImage: "cross.case")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.secondary)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 4)
        }
        .task(id: "\(repo.refreshSeq)|\(guidance?.today ?? "")|\(guidance?.safety.noProgression ?? false)") { await load() }
        .sheet(isPresented: $unwell) { TrainingUnwellSheet() }
        .sheet(isPresented: $caring) { BodyCareSheet() }
        .sheet(item: $setup) { kind in
            TrainingLadderSetupSheet(kind: kind) { Task { await load() } }
        }
    }

    private func load() async {
        let hold = guidance?.safety.noProgression ?? false
        walk = await TrainingLadderState.read(repo: repo, kind: .walk, hold: hold)
        run = await TrainingLadderState.read(repo: repo, kind: .run, hold: hold)
        moments = TrainingMoments.today(Repository.localDayKey(Date()))
    }

    // MARK: Body care (Q73)

    @ViewBuilder private var bodyCare: some View {
        if let guidance, guidance.suggestPainCheck {
            Label(TrainingFlagshipText.painCheck, systemImage: "stethoscope")
                .font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .forgeCard(radius: ForgeRadius.card, padding: 14)
        }
        ForEach(guidance?.bodyCare ?? [], id: \.part) { mark in
            HStack {
                Label(TrainingFlagshipText.sparing(mark), systemImage: "bandage")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Spacer()
                Button(TrainingFlagshipText.remove) {
                    BodyCarePrefs.change(repo: repo) { $0.filter { $0.part != mark.part } }
                }
                .font(.system(.subheadline, weight: .semibold))
            }
            .forgeCard(radius: ForgeRadius.card, padding: 14)
        }
        ForgeChip(title: TrainingFlagshipText.goEasyOn, systemImage: "bandage") { caring = true }
    }

    // MARK: Moments

    private var momentsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(moments, id: \.key) { m in
                HStack(spacing: 12) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.charge)
                        .frame(width: 28, height: 28)
                        .accessibilityHidden(true)
                    Text(TrainingFlagshipText.moment(m))
                        .font(.system(.body, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16, wash: ForgeColor.charge)
    }

    // MARK: Plans

    @ViewBuilder private var plans: some View {
        if let walk { planCard(walk) }
        if let run { planCard(run) }
        if walk == nil || run == nil {
            HStack(spacing: 8) {
                if walk == nil {
                    ForgeChip(title: TrainingFlagshipText.startWalkPlan, systemImage: "figure.walk") { setup = .walk }
                }
                if run == nil {
                    ForgeChip(title: TrainingFlagshipText.startRunPlan, systemImage: "figure.run") { setup = .run }
                }
            }
        }
    }

    private func planCard(_ state: TrainingLadderState) -> some View {
        let today = Repository.localDayKey(Date())
        let ladder = state.plan.ladder
        let upcoming = state.week.filter { $0.day >= today }.prefix(3)
        let todayEntry = state.week.first { $0.day == today }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(TrainingFlagshipText.planName(state.plan.kind),
                      systemImage: state.plan.kind == .walk ? "figure.walk" : "figure.run")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.trainingAccent)
                Spacer()
                Text(TrainingFlagshipText.stepOf(state.step, ladder.count))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            ProgressView(value: Double(state.step + 1), total: Double(max(1, ladder.count)))
                .tint(ForgeColor.trainingAccent)
            if let entry = todayEntry, let step = LadderProgress.step(of: entry) {
                todayRow(entry, step)
            }
            ForEach(Array(upcoming.filter { $0.day != today }), id: \.id) { entry in
                if let step = LadderProgress.step(of: entry) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.dayName(entry.day)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        Text(TrainingFlagshipText.session(step)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            Menu {
                Button(TrainingFlagshipText.endPlan, role: .destructive) { end(state.plan.kind) }
            } label: {
                Image(systemName: "ellipsis.circle").foregroundStyle(ForgeColor.secondary)
            }
            .accessibilityLabel(Text("More"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func todayRow(_ entry: PlannedDay, _ step: LadderStep) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TrainingFlagshipText.today).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            Text(TrainingFlagshipText.session(step)).font(.system(.body, weight: .semibold))
                .foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            if entry.status == .planned || entry.status == .moved {
                FlowRows(spacing: 8) {
                    ForgeChip(title: TrainingFlagshipText.markDone, systemImage: "checkmark", prominent: true) {
                        answer(entry, .done)
                    }
                    ForgeChip(title: TrainingFlagshipText.markPainful) { answer(entry, .painful) }
                    ForgeChip(title: TrainingFlagshipText.markSkipped) { answer(entry, .skipped) }
                }
            } else {
                HStack {
                    Label(entry.status == .done ? TrainingFlagshipText.markDone : TrainingFlagshipText.markSkipped,
                          systemImage: entry.status == .done ? "checkmark.circle.fill" : "minus.circle")
                        .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    Spacer()
                    Button(TrainingFlagshipText.undo) { answer(entry, .undo) }
                        .font(.system(.subheadline, weight: .semibold))
                }
            }
        }
        .padding(12)
        .background(ForgeCardSurface(radius: ForgeRadius.inner))
    }

    private func answer(_ entry: PlannedDay, _ answer: LadderPlanSync.Answer) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            await LadderPlanSync.answer(store: store, id: entry.id, answer)
            await repo.refreshTrainingGuidance()
            await load()
        }
    }

    private func end(_ kind: LadderPlan.Kind) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            UserDefaults.standard.removeObject(forKey: kind.settingsKey)
            await LadderPlanSync.end(store: store, kind: kind, today: Repository.localDayKey(Date()))
            await load()
        }
    }

    static func dayName(_ day: String) -> String {
        TrainingLadderSetupSheet.weekdayName(PlannedWeek.weekday(of: day))
    }
}

extension LadderPlan.Kind: @retroactive Identifiable {
    public var id: String { rawValue }
}
#endif
