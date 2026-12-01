#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics
import StrandCore
import StrandTraining
import WhoopStore

/// The flagship training parts on the Training tab (Training Load plan §9.7), as two calm sections instead of loose
/// pieces (design critique 2026-11-30):
///   - "Your plan": the safety notes, then the way back after a break, today's moments and a pain check as one line
///     each, then today's session of each walking or running plan as one card with its picture and the one answer a
///     wearer gives most (done). The rest of a plan is a tap away on its own page; a plan not started is a quiet row.
///   - "Your body": the spared body parts, "Go easy on a body part" and "Not feeling well?" as rows of one group.
/// The one offer of Detailed sits at the end as a quiet line. Everything comes from the guidance read and the one
/// plan; the words are `TrainingFlagshipText`, as on Android.
struct ForgeTrainingFlagship: View {
    let guidance: TrainingGuidanceReader.Snapshot?
    @EnvironmentObject private var repo: Repository
    @State private var walk: TrainingLadderState?
    @State private var run: TrainingLadderState?
    @State private var setup: LadderPlan.Kind?
    @State private var unwell = false
    @State private var caring = false
    @State private var moments: [TrainingMoments.Moment] = []

    private var stopped: Bool { guidance?.safety.stop ?? false }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let guidance { TrainingSafetyNotes(constraints: guidance.safety) }
            if walk != nil || run != nil || !stopped || !lines.isEmpty {
                sectionTitle(TrainingFlagshipText.yourPlan)
                notes
                if let walk { ForgePlanTodayCard(state: walk) { reload() } }
                if let run { ForgePlanTodayCard(state: run) { reload() } }
                if (walk == nil || run == nil) && !stopped { startRows }
            }
            sectionTitle(TrainingFlagshipText.yourBody)
            bodyGroup
            if guidance?.offerDetailedMode == true { ForgeModeOfferLine() }
        }
        .task(id: "\(repo.refreshSeq)|\(guidance?.today ?? "")|\(guidance?.safety.noProgression ?? false)") { await load() }
        .sheet(isPresented: $unwell) { TrainingUnwellSheet() }
        .sheet(isPresented: $caring) { BodyCareSheet() }
        .sheet(item: $setup) { kind in
            TrainingLadderSetupSheet(kind: kind) { reload() }
        }
    }

    private func reload() { Task { await load() } }

    private func load() async {
        let hold = guidance?.safety.noProgression ?? false
        walk = await TrainingLadderState.read(repo: repo, kind: .walk, hold: hold)
        run = await TrainingLadderState.read(repo: repo, kind: .run, hold: hold)
        moments = TrainingMoments.today(Repository.localDayKey(Date()))
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 4).padding(.top, 12)
    }

    // MARK: Lines above the plan

    private struct NoteLine: Identifiable {
        let symbol: String
        let text: String
        let tint: Color
        var id: String { text }
    }

    /// The moments, the way back after a break and the pain check: one line each, never a card of their own.
    private var lines: [NoteLine] {
        var all = moments.map { NoteLine(symbol: "sparkles", text: TrainingFlagshipText.moment($0), tint: ForgeColor.charge) }
        if let guidance, let line = TrainingFlagshipText.comeback(guidance.comeback) {
            all.append(NoteLine(symbol: guidance.comeback.away ? "pause.circle.fill" : "hand.wave.fill", text: line,
                                tint: ForgeColor.trainingAccent))
        }
        if guidance?.suggestPainCheck == true {
            all.append(NoteLine(symbol: "stethoscope", text: TrainingFlagshipText.painCheck, tint: ForgeColor.effort))
        }
        return all
    }

    @ViewBuilder private var notes: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Image(systemName: line.symbol).foregroundStyle(line.tint).accessibilityHidden(true)
                        Text(line.text).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    // MARK: Starting a plan

    private var startRows: some View {
        ForgeGroup {
            if walk == nil {
                startRow(.walk, symbol: "figure.walk", title: TrainingFlagshipText.startWalkPlan,
                         subtitle: TrainingFlagshipText.walkPlanPitch)
            }
            if walk == nil && run == nil { ForgeRowDivider(inset: 88) }
            if run == nil {
                startRow(.run, symbol: "figure.run", title: TrainingFlagshipText.startRunPlan,
                         subtitle: TrainingFlagshipText.runPlanPitch)
            }
        }
        .buttonStyle(.plain)
    }

    /// A plan not started yet: its photo small beside what it is for, the symbol while the photo is missing.
    private func startRow(_ kind: LadderPlan.Kind, symbol: String, title: String, subtitle: String) -> some View {
        Button { setup = kind } label: {
            HStack(spacing: 12) {
                if let photo = UIImage(named: ForgePlanPhoto.name(kind)) {
                    Color.clear.frame(width: 60, height: 60)
                        .overlay(alignment: .top) { Image(uiImage: photo).resizable().scaledToFill() }
                        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: symbol).font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.trainingAccent).frame(width: 60, height: 60)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(.callout, weight: .semibold)).foregroundStyle(ForgeColor.text)
                    Text(subtitle).font(.system(.footnote)).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                    .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: Your body

    private var bodyGroup: some View {
        ForgeGroup {
            ForEach(guidance?.bodyCare ?? [], id: \.part) { mark in
                HStack(spacing: 12) {
                    Image(systemName: "bandage.fill").font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(ForgeColor.effort).frame(width: 28).accessibilityHidden(true)
                    Text(TrainingFlagshipText.sparing(mark)).font(.system(.callout, weight: .semibold))
                        .foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button(TrainingFlagshipText.remove) {
                        BodyCarePrefs.change(repo: repo) { $0.filter { $0.part != mark.part } }
                    }
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(ForgeColor.trainingAccent)
                    .frame(minHeight: 44)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                ForgeRowDivider(inset: 56)
            }
            Button { caring = true } label: {
                ForgeRow(systemImage: "bandage", tint: ForgeColor.effort, title: TrainingFlagshipText.goEasyOn,
                         subtitle: TrainingFlagshipText.goEasyRowCaption, plainMark: true)
            }
            ForgeRowDivider(inset: 56)
            Button { unwell = true } label: {
                ForgeRow(systemImage: "cross.case.fill", tint: ForgeColor.cyclePeriod,
                         title: TrainingFlagshipText.unwellTitle, subtitle: TrainingFlagshipText.unwellRowCaption,
                         plainMark: true)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Today's session of one walking or running plan (design critique 2026-11-30): its picture, the session in words,
/// the plan and stage under it, and "Done" as the card's one strong button. "It hurt" and "skipped" wait in a quieter
/// menu beside it; the whole plan is a tap away on its own page.
struct ForgePlanTodayCard: View {
    let state: TrainingLadderState
    var onChanged: () -> Void
    @EnvironmentObject private var repo: Repository

    private var today: String { Repository.localDayKey(Date()) }
    private var entry: PlannedDay? { state.week.first { $0.day == today } }
    private var next: PlannedDay? { state.week.first { $0.day > today && ($0.status == .planned || $0.status == .moved) } }
    private var symbol: String { state.plan.kind == .walk ? "figure.walk" : "figure.run" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            NavigationLink { ForgeLadderPlanPage(kind: state.plan.kind) } label: {
                VStack(alignment: .leading, spacing: 12) {
                    ForgePlanPhoto(kind: state.plan.kind, height: 168)
                    HStack(alignment: .center, spacing: 14) {
                        if !ForgePlanPhoto.available(state.plan.kind) {
                            CoachPicture(main: symbol, accentA: "star", accentB: "sparkle", tint: ForgeColor.trainingAccent)
                                .frame(width: 64, height: 64)
                                .accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(overline).font(ForgeFont.overDate).foregroundStyle(ForgeColor.trainingAccent)
                            Text(headline).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(TrainingFlagshipText.planLine(state.plan, step: state.step, today: today))
                                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold))
                            .foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            answers
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    @ViewBuilder private var answers: some View {
        if let entry, entry.status == .planned || entry.status == .moved {
            HStack(spacing: 16) {
                Button { answer(entry, .done) } label: {
                    Label(TrainingFlagshipText.markDone, systemImage: "checkmark")
                        .font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.onTrainingAccent)
                        .padding(.horizontal, 20).frame(minHeight: 44)
                        .background(Capsule().fill(ForgeColor.trainingAccent))
                }
                .buttonStyle(.plain)
                Menu {
                    Button(TrainingFlagshipText.markPainful) { answer(entry, .painful) }
                    Button(TrainingFlagshipText.markSkipped) { answer(entry, .skipped) }
                } label: {
                    Text(TrainingFlagshipText.otherAnswer).font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.trainingAccent).frame(minHeight: 44)
                }
            }
        } else if let entry, entry.status == .done || entry.status == .skipped {
            HStack {
                Label(entry.status == .done ? TrainingFlagshipText.doneToday : TrainingFlagshipText.skippedToday,
                      systemImage: entry.status == .done ? "checkmark.circle.fill" : "minus.circle")
                    .font(.system(.subheadline, weight: .semibold))
                    .foregroundStyle(entry.status == .done ? ForgeColor.trainingAccent : ForgeColor.secondary)
                Spacer()
                Button(TrainingFlagshipText.undo) { answer(entry, .undo) }
                    .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.trainingAccent)
                    .frame(minHeight: 44)
            }
        }
    }

    /// "Today" over a session due today, else the day of the next one.
    private var overline: String {
        if let entry, LadderProgress.step(of: entry) != nil { return TrainingFlagshipText.today }
        if let next { return ForgeLadderPlanPage.dayName(next.day) }
        return TrainingFlagshipText.planName(state.plan.kind)
    }

    private var headline: String {
        if let entry, let step = LadderProgress.step(of: entry) { return TrainingFlagshipText.session(step) }
        if let next, let step = LadderProgress.step(of: next) { return TrainingFlagshipText.session(step) }
        return TrainingFlagshipText.noSessionThisWeek
    }

    private func answer(_ entry: PlannedDay, _ answer: LadderPlanSync.Answer) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            await LadderPlanSync.answer(store: store, id: entry.id, answer)
            await repo.refreshTrainingGuidance()
            onChanged()
        }
    }
}

/// A walking or running plan on its own page: the stage reached as a ring, the coming days, how the plan grows, and
/// ending it at the bottom behind a confirmation.
struct ForgeLadderPlanPage: View {
    let kind: LadderPlan.Kind
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var state: TrainingLadderState?
    @State private var confirmEnd = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForgePlanPhoto(kind: kind, height: 200)
                if let state {
                    header(state)
                    days(state)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(TrainingFlagshipText.howItGrowsTitle).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                        Text(state.plan.tier == .ambitious ? TrainingFlagshipText.howItGrowsRace
                                                           : TrainingFlagshipText.howItGrows).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                    Button(TrainingFlagshipText.endPlan, role: .destructive) { confirmEnd = true }
                        .font(.system(.body, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.top, 8)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(16)
        }
        .background(ForgeBackground(tab: .training))
        .navigationTitle(TrainingFlagshipText.planName(kind))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: repo.refreshSeq) { await load() }
        .confirmationDialog(TrainingFlagshipText.endPlanQuestion, isPresented: $confirmEnd, titleVisibility: .visible) {
            Button(TrainingFlagshipText.endPlan, role: .destructive) { end() }
        } message: {
            Text(TrainingFlagshipText.endPlanDetail)
        }
    }

    private func load() async {
        let hold = repo.trainingGuidance?.safety.noProgression ?? false
        state = await TrainingLadderState.read(repo: repo, kind: kind, hold: hold)
    }

    private func header(_ s: TrainingLadderState) -> some View {
        let count = max(1, s.plan.ladder.count)
        let today = Repository.localDayKey(Date())
        let race = s.plan.tier == .ambitious
        // The race plan fills its ring with the weeks gone; a ladder with its stages.
        let share: Double = {
            guard race else { return Double(s.step + 1) / Double(count) }
            let total = s.plan.weeksToRace(from: s.plan.startedOn) ?? 1
            let left = s.plan.weeksToRace(from: today) ?? 0
            return total > 0 ? Double(total - left) / Double(total) : 1
        }()
        return HStack(spacing: 16) {
            ZStack {
                Circle().stroke(ForgeColor.fill, lineWidth: 8)
                Circle().trim(from: 0, to: max(0.03, share))
                    .stroke(ForgeColor.trainingAccent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: kind == .walk ? "figure.walk" : "figure.run")
                    .font(.system(size: 26, weight: .semibold)).foregroundStyle(ForgeColor.trainingAccent)
            }
            .frame(width: 84, height: 84)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(TrainingFlagshipText.planProgress(s.plan, step: s.step, today: today))
                    .font(.system(.title3, weight: .bold)).foregroundStyle(ForgeColor.text)
                if race, let raw = s.plan.raceDistance, let d = RunAnchor.RaceDistance(rawValue: raw),
                   let day = s.plan.raceDay {
                    Text("\(RunTimesText.distance(d)) · \(TrainingFlagshipText.shortDate(day))").font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary)
                }
                if s.plan.ladder.indices.contains(s.step) {
                    Text(TrainingFlagshipText.session(s.plan.ladder[s.step])).font(ForgeFont.body)
                        .foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func days(_ s: TrainingLadderState) -> some View {
        let today = Repository.localDayKey(Date())
        let shown = s.week.filter { $0.day >= today && LadderProgress.step(of: $0) != nil }
        return VStack(alignment: .leading, spacing: 8) {
            Text(TrainingFlagshipText.comingDays).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                .padding(.horizontal, 4)
            ForgeGroup {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, entry in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(entry.day == today ? TrainingFlagshipText.today : Self.dayName(entry.day))
                            .font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                            .frame(width: 92, alignment: .leading)
                        Text(LadderProgress.step(of: entry).map(TrainingFlagshipText.session) ?? "")
                            .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if entry.status == .done {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(ForgeColor.trainingAccent)
                                .accessibilityLabel(Text(TrainingFlagshipText.markDone))
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .accessibilityElement(children: .combine)
                    if index < shown.count - 1 { ForgeRowDivider(inset: 16) }
                }
                if shown.isEmpty {
                    Text(TrainingFlagshipText.noSessionThisWeek).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func end() {
        Task {
            guard let store = await repo.storeHandle() else { return }
            UserDefaults.standard.removeObject(forKey: kind.settingsKey)
            await LadderPlanSync.end(store: store, kind: kind, today: Repository.localDayKey(Date()))
            await repo.refreshTrainingGuidance()
            dismiss()
        }
    }

    static func dayName(_ day: String) -> String {
        TrainingLadderSetupSheet.weekdayName(PlannedWeek.weekday(of: day))
    }
}

/// The one offer of Detailed (§9.3) as a quiet line at the end, never a card that pushes in front of the plan.
struct ForgeModeOfferLine: View {
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TrainingFlagshipText.offerDetailed).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 20) {
                Button(TrainingFlagshipText.showDetailed) { TrainingModeOffer.answer(repo: repo, .detailed) }
                    .foregroundStyle(ForgeColor.trainingAccent)
                Button(TrainingFlagshipText.keepSimple) { TrainingModeOffer.answer(repo: repo, .simple) }
                    .foregroundStyle(ForgeColor.secondary)
            }
            .font(.system(.subheadline, weight: .semibold))
            .frame(minHeight: 44)
        }
        .padding(.horizontal, 4).padding(.top, 8)
    }
}

/// The plan's photo (owner 2026-11-30: photorealistic pictures made by the owner, no drawn scenes): a walk at
/// sunrise for the walking plan, an easy forest run for the running plan, from the asset catalogue, with a woman for
/// a profile set to female. Nothing while the
/// photo is not in the catalogue yet, so the card keeps its picture until then.
struct ForgePlanPhoto: View {
    let kind: LadderPlan.Kind
    let height: CGFloat

    /// The photo's name: a woman's for a profile set to female (owner 2026-11-30) once that photo is in the
    /// catalogue, otherwise the default.
    static func name(_ kind: LadderPlan.Kind) -> String {
        let base = kind == .walk ? "trainingPlanWalk" : "trainingPlanRun"
        let female = UserDefaults.standard.string(forKey: "profile.sex")?.lowercased() == "female"
        if female, UIImage(named: base + "Female") != nil { return base + "Female" }
        return base
    }
    static func available(_ kind: LadderPlan.Kind) -> Bool { UIImage(named: name(kind)) != nil }

    var body: some View {
        if let photo = UIImage(named: Self.name(kind)) {
            // Filled into a fixed frame through an overlay, so a wide photo never widens the card.
            Color.clear.frame(maxWidth: .infinity).frame(height: height)
                .overlay(alignment: .top) { Image(uiImage: photo).resizable().scaledToFill() }
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

/// "Your fitness" (Training Load plan Q74): each dimension against the wearer's own value of about eight weeks
/// ago (`FitnessProfile`), the biggest real change as the headline, no total and no comparison with others.
struct ForgeFitnessProfileCard: View {
    let history: ResolvedStrengthHistory
    @EnvironmentObject private var repo: Repository
    @State private var profile: FitnessProfile.Profile?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(FitnessProfileText.title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 4).padding(.top, 12)
            if let profile {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Image(systemName: icon(profile.headline?.direction))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(tint(profile.headline?.direction)).accessibilityHidden(true)
                        Text(FitnessProfileText.headline(profile)).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ForEach(profile.changes, id: \.dimension) { c in
                        HStack(alignment: .firstTextBaseline) {
                            Text(FitnessProfileText.name(c.dimension)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                            Spacer(minLength: 8)
                            Text(FitnessProfileText.direction(c.direction)).font(ForgeFont.caption)
                                .foregroundStyle(c.direction == .better ? ForgeColor.trainingAccent : ForgeColor.secondary)
                                .multilineTextAlignment(.trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    private func icon(_ d: FitnessProfile.Direction?) -> String {
        switch d {
        case .better?: return "arrow.up.right.circle.fill"
        case .worse?: return "arrow.down.right.circle.fill"
        default: return "equal.circle.fill"
        }
    }

    private func tint(_ d: FitnessProfile.Direction?) -> Color {
        d == .better ? ForgeColor.trainingAccent : (d == .worse ? ForgeColor.effort : ForgeColor.secondary)
    }

    private func load() async {
        let today = Repository.localDayKey(Date())
        let vo2 = await repo.measuredVO2Series(days: 120)
        let steps = repo.days.compactMap { d in d.steps.map { (day: d.day, value: Double($0)) } }
        let ids = Set(history.workouts.flatMap { $0.exercises.compactMap(\.templateId) })
        let offset = TimeZone.current.secondsFromGMT()
        let lifts = ids.map { StrengthSession.exerciseHistory(templateId: $0, workouts: history.workouts,
                                                              templates: history.templates, tzOffsetSeconds: offset) }
        profile = FitnessProfile.profile([FitnessProfile.endurance(vo2, today: today),
                                          FitnessProfile.strength(lifts, today: today),
                                          FitnessProfile.movement(steps, today: today)])
    }
}

extension LadderPlan.Kind: @retroactive Identifiable {
    public var id: String { rawValue }
}
#endif

/// "What works for you" (Paket 5, Q50 to Q52): one row per pair, its factor and outcome, where it stands and what
/// was seen. The findings come from `WhatWorksFeed`, the words from `WhatWorksText`, both shared with Android.
struct ForgeWhatWorksCard: View {
    let history: ResolvedStrengthHistory
    @EnvironmentObject private var repo: Repository
    @State private var findings: [WhatWorks.Finding] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !findings.isEmpty {
                Text(WhatWorksText.title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, 4).padding(.top, 12)
                VStack(alignment: .leading, spacing: 16) {
                    ForEach(findings, id: \.id) { f in
                        if let id = WhatWorksFeed.PairId(rawValue: f.id) { row(id, f) }
                    }
                    Text(WhatWorksText.intro).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    private func row(_ id: WhatWorksFeed.PairId, _ f: WhatWorks.Finding) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(WhatWorksText.factor(id)).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text(WhatWorksText.stage(f.stage)).font(ForgeFont.caption)
                    .foregroundStyle(f.stage == .clear ? ForgeColor.trainingAccent : ForgeColor.secondary)
                    .multilineTextAlignment(.trailing)
            }
            Text(WhatWorksText.outcome(id)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            Text(WhatWorksText.detail(f)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func load() async {
        let today = Repository.localDayKey(Date())
        let days = repo.days.map { WhatWorksFeed.Day(day: $0.day, recovery: $0.recovery, sleepMinutes: $0.totalSleepMin) }
        let journal = await repo.journalEntries(days: 365).filter(\.answeredYes)
            .map { (day: $0.day, question: $0.question, notes: $0.notes) }
        let ids = Set(history.workouts.flatMap { $0.exercises.compactMap(\.templateId) })
        let offset = TimeZone.current.secondsFromGMT()
        let lifts = ids.map { StrengthSession.exerciseHistory(templateId: $0, workouts: history.workouts,
                                                              templates: history.templates, tzOffsetSeconds: offset) }
        findings = WhatWorksFeed.findings(days: days, journal: journal, lifts: lifts, tzOffsetSeconds: offset,
                                          today: today)
    }
}
