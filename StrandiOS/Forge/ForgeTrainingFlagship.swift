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
                        Image(systemName: icon(FitnessProfileText.headlineDirection(profile)))
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(tint(FitnessProfileText.headlineDirection(profile))).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(FitnessProfileText.headline(profile)).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(FitnessProfileText.comparedWith).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        }
                    }
                    VStack(spacing: 0) {
                        ForEach(Array(profile.changes.enumerated()), id: \.element.dimension) { index, c in
                            if index > 0 { Divider().overlay(ForgeColor.separator).padding(.leading, 44) }
                            dimensionRow(c).padding(.vertical, 8)
                        }
                    }
                    // The self tests belong to the profile they feed (critique 2026-12-01), not to a card of their own.
                    Divider().overlay(ForgeColor.separator)
                    ForgeSelfTestsSection()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    /// The dimension's symbol and the colour of its measure.
    static func look(_ d: FitnessProfile.Dimension) -> (symbol: String, tint: Color) {
        switch d {
        case .endurance: return ("heart.fill", ForgeColor.effort)
        case .strength: return ("dumbbell.fill", ForgeColor.trainingAccent)
        case .movement: return ("figure.walk", ForgeColor.trainingData)
        case .body: return ("ruler", ForgeColor.secondary)
        }
    }

    private func dimensionRow(_ c: FitnessProfile.Change) -> some View {
        let look = Self.look(c.dimension)
        return HStack(spacing: 12) {
            ForgeSymbolTile(symbol: look.symbol, tint: look.tint, size: 32)
            Text(FitnessProfileText.name(c.dimension)).font(.system(.subheadline, weight: .semibold))
                .foregroundStyle(ForgeColor.text).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Image(systemName: chipSymbol(c.direction)).font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                Text(FitnessProfileText.shortDirection(c.direction)).lineLimit(1)
            }
            .font(.system(.caption, design: .rounded, weight: .semibold))
            .foregroundStyle(c.direction == .better ? ForgeColor.trainingAccent
                             : (c.direction == .worse ? ForgeColor.effort : ForgeColor.secondary))
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(ForgeColor.fill))
            .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }

    private func chipSymbol(_ d: FitnessProfile.Direction) -> String {
        switch d {
        case .better: return "arrow.up.right"
        case .worse: return "arrow.down.right"
        case .same: return "equal"
        case .unknown: return "hourglass"
        }
    }

    private func icon(_ d: FitnessProfile.Direction?) -> String {
        switch d {
        case .better?: return "arrow.up.right.circle.fill"
        case .worse?: return "arrow.down.right.circle.fill"
        case .unknown?: return "hourglass.circle.fill"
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

/// "What works for you" (Paket 5, Q50 to Q52): one row per pair with its symbol, where it stands as a capsule and,
/// once there is a finding, a scale from worse to better with the difference and its range; before that a line
/// counting towards the first impression. The findings come from `WhatWorksFeed`, the words from `WhatWorksText`,
/// both shared with Android.
struct ForgeWhatWorksCard: View {
    let history: ResolvedStrengthHistory
    @EnvironmentObject private var repo: Repository
    @State private var findings: [WhatWorks.Finding] = []
    @State private var explaining = false
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !findings.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(WhatWorksText.title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).legibleOnPhoto()
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { explaining.toggle() } label: {
                        Image(systemName: "info.circle").font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(ForgeColor.secondary).frame(width: 44, height: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("About this"))
                    .popover(isPresented: $explaining) {
                        Text(WhatWorksText.intro).font(ForgeFont.body).padding(16).frame(maxWidth: 320)
                            .fixedSize(horizontal: false, vertical: true).presentationCompactAdaptation(.popover)
                    }
                }
                .padding(.leading, 4).padding(.top, 4)
                VStack(alignment: .leading, spacing: 0) {
                    // Compact until opened (critique 2026-12-01): the first ones, which `displayOrder` puts as the
                    // comparisons with an answer, then the rest on request.
                    let shown = expanded ? findings : Array(findings.prefix(WhatWorksText.compactCount))
                    ForEach(Array(shown.enumerated()), id: \.element.id) { index, f in
                        if let id = WhatWorksFeed.PairId(rawValue: f.id) {
                            if index > 0 { Divider().overlay(ForgeColor.separator).padding(.leading, 48) }
                            row(id, f).padding(.vertical, 12)
                        }
                    }
                    if findings.count > WhatWorksText.compactCount {
                        Button {
                            withAnimation(.snappy) { expanded.toggle() }
                        } label: {
                            Label(expanded ? WhatWorksText.showFewer : WhatWorksText.showAll(findings.count),
                                  systemImage: expanded ? "chevron.up" : "chevron.down")
                                .font(.system(.subheadline, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain).foregroundStyle(ForgeColor.trainingAccent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.refreshSeq)|\(history.workouts.count)") { await load() }
    }

    /// The pair's symbol and the colour of the measure it is about (Charge, training, sleep).
    static func look(_ id: WhatWorksFeed.PairId) -> (symbol: String, tint: Color) {
        switch id {
        case .alcoholRecovery: return ("wineglass.fill", ForgeColor.charge)
        case .sleepDebtStrength: return ("bed.double.fill", ForgeColor.trainingAccent)
        case .sleepEffort: return ("moon.zzz.fill", ForgeColor.trainingAccent)
        case .caffeineStrength: return ("cup.and.saucer.fill", ForgeColor.trainingAccent)
        case .lateTrainingSleep: return ("moon.stars.fill", ForgeColor.rest)
        case .sleepHeartCost: return ("heart.fill", ForgeColor.effort)
        case .carbsLongSession: return ("fork.knife", ForgeColor.carbs)
        }
    }

    private func row(_ id: WhatWorksFeed.PairId, _ f: WhatWorks.Finding) -> some View {
        let look = Self.look(id)
        return HStack(alignment: .top, spacing: 12) {
            ForgeSymbolTile(symbol: look.symbol, tint: look.tint, size: 36)
            VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(WhatWorksText.factor(id)).font(.system(.subheadline, weight: .semibold))
                        .foregroundStyle(ForgeColor.text)
                    Label(WhatWorksText.outcome(id), systemImage: "arrow.turn.down.right")
                        .labelStyle(OutcomeLabel())
                }
                stageCapsule(f.stage, tint: look.tint)
                if f.stage == .notEnough {
                    CountLine(done: min(f.sessionsWith, f.sessionsWithout), of: WhatWorks.minimumPerSide, tint: look.tint)
                } else if let d = f.difference, let lo = f.low, let hi = f.high {
                    EffectScale(difference: d, low: lo, high: hi, tint: f.stage == .clear ? look.tint : ForgeColor.secondary)
                }
                Text(WhatWorksText.detail(f)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stageCapsule(_ stage: WhatWorks.Stage, tint: Color) -> some View {
        let clear = stage == .clear
        let symbol: String = {
            switch stage {
            case .notEnough: return "hourglass"
            case .firstImpression: return "eye"
            case .unclear: return "equal"
            case .clear: return "checkmark.seal.fill"
            }
        }()
        return Label(WhatWorksText.stage(stage), systemImage: symbol)
            .font(.system(.caption, design: .rounded, weight: .semibold))
            .labelStyle(.titleAndIcon)
            .lineLimit(1)
            .foregroundStyle(clear ? ForgeSymbolTile.glyph(on: tint, dark: true) : ForgeColor.text.opacity(0.75))
            .padding(.horizontal, 8).frame(minHeight: 24)
            .background(Capsule().fill(clear ? AnyShapeStyle(tint) : AnyShapeStyle(ForgeColor.fill)))
    }

    private struct OutcomeLabel: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: 4) {
                configuration.icon.font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                configuration.title.font(ForgeFont.caption)
            }
            .foregroundStyle(ForgeColor.secondary)
        }
    }

    /// Counting towards the first impression: the smaller side against the eight each side needs.
    private struct CountLine: View {
        let done: Int, of: Int, tint: Color
        var body: some View {
            HStack(spacing: 4) {
                ForEach(0..<of, id: \.self) { i in
                    Capsule().fill(i < done ? AnyShapeStyle(tint) : AnyShapeStyle(ForgeColor.fill)).frame(height: 6)
                }
            }
            .accessibilityHidden(true)
        }
    }

    /// A scale from worse to better: the zero line in the middle, the range as a band, the difference as a dot.
    private struct EffectScale: View {
        let difference: Double, low: Double, high: Double, tint: Color
        var body: some View {
            VStack(spacing: 4) {
                GeometryReader { geo in
                    let span = max(abs(low), abs(high), abs(difference), 0.5) * 1.15
                    let w = geo.size.width
                    let x: (Double) -> CGFloat = { CGFloat(($0 / span + 1) / 2) * w }
                    ZStack(alignment: .leading) {
                        Capsule().fill(ForgeColor.fill).frame(height: 6)
                        Capsule().fill(tint.opacity(0.35))
                            .frame(width: max(x(high) - x(low), 6), height: 6).offset(x: x(low))
                        Rectangle().fill(ForgeColor.secondary).frame(width: 2, height: 14).offset(x: w / 2 - 1)
                        Circle().fill(tint).overlay(Circle().stroke(ForgeColor.card, lineWidth: 2))
                            .frame(width: 14, height: 14).offset(x: x(difference) - 7)
                    }
                    .frame(height: 14)
                }
                .frame(height: 14)
                HStack {
                    Text(WhatWorksText.worseEnd)
                    Spacer()
                    Text(WhatWorksText.betterEnd)
                }
                .font(.system(.caption2, weight: .medium)).foregroundStyle(ForgeColor.tertiary)
            }
            .accessibilityHidden(true)
        }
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
        let cardio = CardioSession.sessions(await repo.workoutRows(days: 365), tzOffsetSeconds: offset)
        var carbs: [WhatWorksFeed.CarbIntake] = []
        if let store = await repo.storeHandle() {
            let from = WeeklyDigestEngine.addDays(today, -365)
            carbs = FoodCarbIntake.intakes((try? await store.foodLogEntries(from: from, to: today)) ?? [])
        }
        findings = WhatWorksFeed.displayOrder(WhatWorksFeed.findings(days: days, journal: journal, lifts: lifts,
                                                                      cardio: cardio, carbs: carbs,
                                                                      tzOffsetSeconds: offset, today: today))
    }
}

/// "Enough this week" in the Forge look (Q6, Q20, Q33): the week's active minutes as a bar towards the target and
/// its strength days as one dot per day, each with its symbol; the counting rule sits behind the info button.
/// The macOS screen keeps `TrainingEnoughCard`; both read the same `EnoughWeek` and the same words.
struct ForgeEnoughWeekCard: View {
    let guidance: TrainingGuidanceReader.Snapshot
    @State private var showsRule = false

    var body: some View {
        if let week = guidance.thisWeek {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .firstTextBaseline) {
                    Text(TrainingGuidanceText.enoughTitle).font(.system(.headline)).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    Button { withAnimation(.snappy) { showsRule.toggle() } } label: {
                        Image(systemName: showsRule ? "info.circle.fill" : "info.circle")
                            .font(.body).foregroundStyle(ForgeColor.secondary)
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).padding(.vertical, -12)
                    .accessibilityLabel(Text("What this means"))
                }
                HStack(alignment: .top, spacing: 16) {
                    measure(symbol: "figure.run", tint: ForgeColor.trainingAccent,
                            value: week.equivalentMinutes, target: week.target.minutesLow, unit: String(localized: "min"),
                            label: TrainingGuidanceText.activeMinutesLabel,
                            spoken: TrainingGuidanceText.minutesLine(week)) {
                        bar(Double(week.equivalentMinutes) / Double(max(1, week.target.minutesLow)), tint: ForgeColor.trainingAccent)
                    }
                    measure(symbol: "dumbbell.fill", tint: ForgeColor.effort,
                            value: week.strengthDays, target: week.target.strengthDaysLow, unit: nil,
                            label: TrainingGuidanceText.strengthDaysLabel,
                            spoken: TrainingGuidanceText.strengthLine(week)) {
                        dots(week.strengthDays, of: max(1, week.target.strengthDaysLow), tint: ForgeColor.effort)
                    }
                }
                let notes = [TrainingGuidanceText.everydayLine(week), TrainingGuidanceText.ratedLine(week),
                             week.target.balanceHint ? TrainingGuidanceText.balanceHint : nil].compactMap { $0 }
                if !notes.isEmpty || guidance.carried {
                    VStack(alignment: .leading, spacing: 4) {
                        if guidance.carried {
                            Label(TrainingGuidanceText.carried, systemImage: "checkmark.circle.fill")
                                .font(ForgeFont.caption).foregroundStyle(ForgeColor.trainingAccent)
                        }
                        ForEach(notes, id: \.self) { Text($0).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                    }
                }
                if showsRule {
                    Text(TrainingGuidanceText.enoughCaption).font(ForgeFont.caption).foregroundStyle(ForgeColor.tertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    private func measure<Meter: View>(symbol: String, tint: Color, value: Int, target: Int, unit: String?,
                                      label: String, spoken: String, @ViewBuilder meter: () -> Meter) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForgeSymbolTile(symbol: symbol, tint: tint, size: 28)
                Text(label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(verbatim: "\(value)").font(.system(.title2, design: .rounded, weight: .semibold))
                    .foregroundStyle(ForgeColor.text).contentTransition(.numericText())
                Text(verbatim: "/ \(target)" + (unit.map { " " + $0 } ?? ""))
                    .font(.system(.subheadline, design: .rounded)).foregroundStyle(ForgeColor.secondary)
            }
            meter()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(spoken))
    }

    private func bar(_ fraction: Double, tint: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(ForgeColor.fill)
                Capsule().fill(tint).frame(width: max(fraction > 0 ? 6 : 0, geo.size.width * min(1, fraction)))
            }
        }
        .frame(height: 6)
    }

    private func dots(_ done: Int, of target: Int, tint: Color) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<target, id: \.self) { i in
                Capsule().fill(i < done ? AnyShapeStyle(tint) : AnyShapeStyle(ForgeColor.fill)).frame(height: 6)
            }
        }
    }
}

/// The self tests of "Your fitness" (Q30, Q74): a six-minute walk run in the logger, a chair stand and push-ups
/// counted by the wearer with a stepper, each compared only with the wearer's own last time (`SelfTests`,
/// `SelfTestText`, the same rows the Android core sends).
struct ForgeSelfTestsSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var results = SelfTests.stored()
    @State private var counting: SelfTests.Kind?
    @State private var count = 10

    private var age: Int? { let a = Int(ProfileStore.persistedAnalyticsProfile.age); return a > 0 ? a : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(SelfTestText.title).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
                .accessibilityAddTraits(.isHeader).padding(.bottom, 4)
            ForEach(Array(SelfTests.Kind.allCases.enumerated()), id: \.element) { index, kind in
                if index > 0 { Divider().overlay(ForgeColor.separator).padding(.leading, 44) }
                row(kind).padding(.vertical, 8)
            }
            if model.activeWorkout != nil {
                Text(SelfTestText.finishWorkoutFirst).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(SelfTestText.note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 4)
        }
        .onAppear { results = SelfTests.stored() }
        .sheet(item: $counting) { kind in countSheet(kind) }
    }

    private func symbol(_ k: SelfTests.Kind) -> String {
        switch k { case .sixMinuteWalk: return "figure.walk"; case .chairStand: return "chair.fill"; case .pushUps: return "figure.strengthtraining.functional" }
    }

    private func row(_ kind: SelfTests.Kind) -> some View {
        let last = SelfTests.latest(kind, in: results)
        return HStack(spacing: 12) {
            ForgeSymbolTile(symbol: symbol(kind), tint: ForgeColor.trainingAccent, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(SelfTestText.name(kind, age: age)).font(.system(.subheadline, weight: .semibold)).foregroundStyle(ForgeColor.text)
                Text([last.map { SelfTestText.value(kind, $0.result.value) }, last.map { SelfTestText.direction($0.direction) }
                      ?? SelfTestText.notYet].compactMap { $0 }.joined(separator: " · "))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            Spacer(minLength: 8)
            Button(kind == .sixMinuteWalk ? SelfTestText.start : SelfTestText.enter) {
                if kind == .sixMinuteWalk { model.startFitnessTest(.sixMinuteWalk) } else { count = Int(last?.result.value ?? 10); counting = kind }
            }
            .buttonStyle(.bordered).controlSize(.small).lineLimit(1).fixedSize()
            .disabled(kind == .sixMinuteWalk && model.activeWorkout != nil)
        }
        .accessibilityElement(children: .combine)
    }

    private func countSheet(_ kind: SelfTests.Kind) -> some View {
        NavigationStack {
            Form {
                Section { Text(SelfTestText.how(kind, age: age)) }
                Section { Stepper(value: $count, in: 0...200) { Text(verbatim: "\(count)").font(.title2.monospacedDigit()) } }
                Section { Text(SelfTestText.warning).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .navigationTitle(SelfTestText.name(kind, age: age))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { counting = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(SelfTestText.save) {
                        SelfTests.record(.init(kind: kind, day: Repository.localDayKey(Date()), value: Double(count)))
                        results = SelfTests.stored(); counting = nil
                    }.disabled(count <= 0)
                }
            }
        }
    }
}

extension SelfTests.Kind: Identifiable { public var id: String { rawValue } }
