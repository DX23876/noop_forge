#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The skill ladders: the one worked on stands open with its photo and its steps, the others below as rows. What moves a
/// step on are the logged sets; the page only says where they stand.
@MainActor
final class SkillLaddersModel: ObservableObject {
    @Published private(set) var cards: [SkillLadderCard] = []
    @Published private(set) var loaded = false
    @Published private(set) var starting = false
    @Published var notDone = false
    private var progress: [SkillLadders.Progress] = []
    private var today: String { StoreReader.localDayKey(Date()) }

    func load(repo: Repository) async {
        guard let store = await repo.storeHandle() else { return }
        // On a new install nobody has opened Training yet: without the library a step has no name.
        await repo.prepareNativeTraining()
        let exercises = (try? await store.trainingExercises()) ?? []
        var read: [SkillLadders.Progress]?
        #if DEBUG
        read = RecordDemoStates.skills(PlanDemoStates.argument("--demo-skills"), today: today)
        #endif
        if read == nil { read = await SkillLadderBook.progress(store, now: Int(Date().timeIntervalSince1970), timeZone: .current) }
        guard !Task.isCancelled, let read else { return }
        progress = SkillLadderCard.sorted(read)
        cards = progress.map { SkillLadderCard.make($0, person: RecordPerson.now, exercises: exercises) }
        loaded = true
    }

    func workouts(_ id: String, repo: Repository) async -> [SkillLadderActions.Workout] {
        guard let p = progress.first(where: { $0.ladder.rawValue == id }), let store = await repo.storeHandle() else { return [] }
        return await SkillLadderActions.workouts(p, store: store)
    }

    func add(_ id: String, to workout: String, repo: Repository) async -> Bool {
        guard let p = progress.first(where: { $0.ladder.rawValue == id }), let store = await repo.storeHandle() else { return false }
        return await SkillLadderActions.add(p, to: workout, store: store, now: Int(Date().timeIntervalSince1970))
    }

    func start(_ id: String, repo: Repository, active: ActiveSessionController) {
        guard !starting, let p = progress.first(where: { $0.ladder.rawValue == id }) else { return }
        starting = true
        notDone = false
        Task {
            defer { starting = false }
            guard let store = await repo.storeHandle(),
                  let routineId = await SkillLadderActions.start(p, today: today, store: store, now: Int(Date().timeIntervalSince1970)),
                  let routine = try? await store.trainingRoutines().first(where: { $0.id == routineId }) else { notDone = true; return }
            active.requestStrength(routines: [routine])
        }
    }
}

struct ForgeSkillLaddersPage: View {
    @StateObject private var model = SkillLaddersModel()
    @WatchedRepository(.data(.strength)) private var repo: Repository
    @EnvironmentObject private var active: ActiveSessionController
    @State private var chosen: String?
    @State private var placing: SkillLadderCard?

    private var open: SkillLadderCard? { model.cards.first { $0.id == chosen } ?? model.cards.first }

    var body: some View {
        ForgePlainPage(title: AppPages.title(.skillLadders), tab: .training, refresh: { await model.load(repo: repo) }) {
            if let open {
                ForEach(SkillLaddersPageBlock.allCases, id: \.self) { block($0, open) }
            } else {
                intro
                if !model.loaded {
                    ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16)
                }
            }
        }
        .task(id: "\(repo.reloadKey(.strength))") { await model.load(repo: repo) }
        .sheet(item: $placing) { card in SkillPlaceSheet(card: card, model: model) }
    }

    private var intro: some View {
        Text(verbatim: SkillLadderText.intro.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    /// The page's blocks stand in the core for both phones (`SkillLaddersPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: SkillLaddersPageBlock, _ open: SkillLadderCard) -> some View {
        switch block {
        case .intro:
            intro
        case .current:
            ladder(open)
        case .others:
            VStack(alignment: .leading, spacing: 12) {
                ForEach(model.cards.filter { $0.id != open.id }) { other in
                    Button { withAnimation(.snappy) { chosen = other.id } } label: { SkillLadderRow(card: other) }.buttonStyle(StudioPressStyle())
                }
            }
        case .pace:
            Text(verbatim: SkillLadderText.pace.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ladder(_ c: SkillLadderCard) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            head(c)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(c.steps.enumerated()), id: \.element.id) { n, step in
                    SkillStepRow(step: step, last: n == c.steps.count - 1)
                }
                if !c.reached { actions(c).padding(.top, 4) }
            }
            .padding(16)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 0)
        .id(c.id)
    }

    @ViewBuilder private func head(_ c: SkillLadderCard) -> some View {
        let line = [c.line, c.since].compactMap { $0 }.joined(separator: " · ")
        if let photo = SkillPhoto.name(c) {
            StudioPhotoHeader(photo: photo, eyebrow: line, title: c.name, height: 240)
        } else {
            // Without its photo the card stays a plain raised card.
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: c.name).font(ForgeFont.roundedText(.title, .bold)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                Text(verbatim: line).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
            }
            .padding(.horizontal, 16).padding(.top, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
        }
    }

    private func actions(_ c: SkillLadderCard) -> some View {
        VStack(spacing: 4) {
            Button { model.start(c.id, repo: repo, active: active) } label: {
                HStack(spacing: 8) {
                    if model.starting { ProgressView().tint(ForgeColor.onTrainingAccent) } else { Image(systemName: "play.fill").accessibilityHidden(true) }
                    Text(verbatim: SkillLadderText.train.words)
                }
                .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
            }
            .buttonStyle(StudioPressStyle()).disabled(model.starting)
            if model.notDone {
                Text("This could not be started. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
            }
            Button { placing = c } label: {
                Text(verbatim: SkillLadderText.add.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// One step on the rail: done, now or later. The step of now says how it is passed.
private struct SkillStepRow: View {
    let step: SkillLadderCard.Step
    let last: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 4) {
                mark.frame(width: 28, height: 28)
                if !last { Rectangle().fill(step.stands == "done" ? ForgeColor.trainingAccent : ForgeColor.separator).frame(width: 2).frame(maxHeight: .infinity) }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: step.name).font(step.stands == "now" ? ForgeFont.cardTitle : ForgeFont.rowLabel)
                    .foregroundStyle(step.stands == "later" ? ForgeColor.secondary : ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 28, alignment: .leading)
                if step.stands == "now" {
                    Text(verbatim: step.mark).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    if let state = step.state {
                        HStack(spacing: 8) {
                            if step.needed > 1 {
                                HStack(spacing: 4) {
                                    ForEach(0..<step.needed, id: \.self) { n in
                                        Circle().fill(n < step.days ? ForgeColor.trainingAccent : ForgeColor.fill).frame(width: 8, height: 8)
                                    }
                                }
                                .accessibilityHidden(true)
                            }
                            Text(verbatim: state).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(.bottom, last ? 8 : 16)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityValue(step.stands == "done" ? Text("Done") : (step.stands == "now" ? Text(verbatim: SkillLadderText.now.words) : Text(verbatim: "")))
    }

    @ViewBuilder private var mark: some View {
        switch step.stands {
        case "done":
            Image(systemName: "checkmark").font(ForgeFont.text(.footnote, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
                .frame(width: 28, height: 28).background(Circle().fill(ForgeColor.trainingFill))
        case "now":
            Text(verbatim: "\(step.number)").font(ForgeFont.fixed(15, .bold)).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                .frame(width: 28, height: 28).overlay(Circle().strokeBorder(ForgeColor.trainingAccent, lineWidth: 2))
        default:
            Text(verbatim: "\(step.number)").font(ForgeFont.fixed(15, .semibold)).foregroundStyle(ForgeColor.secondary)
                .frame(width: 28, height: 28).overlay(Circle().strokeBorder(ForgeColor.separator, lineWidth: 2))
        }
    }
}

private enum SkillPhoto {
    /// The ladder's picture; nil when the app does not hold it.
    static func name(_ card: SkillLadderCard) -> String? {
        let name = "skillPhoto_" + card.photo
        return UIImage(named: name) == nil ? nil : name
    }
}

private struct SkillLadderRow: View {
    let card: SkillLadderCard

    var body: some View {
        HStack(spacing: 12) {
            if let photo = SkillPhoto.name(card) {
                GoalHeroImage(name: photo).frame(width: 96, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: card.name).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Text(verbatim: card.reached ? card.line : [card.line, card.nowName].joined(separator: " · ")).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .lineLimit(2)
                if card.started, !card.reached { StudioMeterBar(value: card.share, tint: ForgeColor.trainingAccent, height: 6).padding(.top, 2) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if card.reached { Image(systemName: "checkmark.circle.fill").foregroundStyle(ForgeColor.goodInk).accessibilityHidden(true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Which of the wearer's own workouts takes the step.
private struct SkillPlaceSheet: View {
    let card: SkillLadderCard
    @ObservedObject var model: SkillLaddersModel
    @WatchedRepository() private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var workouts: [SkillLadderActions.Workout]?
    @State private var failed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: SkillLadderText.pickWorkout.words).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                    Text(verbatim: card.nowName).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                }
                if let workouts, !workouts.isEmpty {
                    ForgeGroup {
                        ForEach(Array(workouts.enumerated()), id: \.element.id) { n, w in
                            if n > 0 { ForgeRowDivider(inset: 16) }
                            Button { place(w) } label: { row(w) }.buttonStyle(.plain).disabled(w.has)
                        }
                    }
                } else if workouts != nil {
                    Text(verbatim: SkillLadderText.noWorkout.words).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                }
                if failed { Text("Not saved. Try again.").font(ForgeFont.caption).foregroundStyle(StrandPalette.statusWarningForeground) }
            }
            .padding(ForgeSpacing.gutter).padding(.top, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .task { workouts = await model.workouts(card.id, repo: repo) }
    }

    private func row(_ w: SkillLadderActions.Workout) -> some View {
        HStack(spacing: 12) {
            Text(verbatim: w.title).font(ForgeFont.rowLabel).foregroundStyle(w.has ? ForgeColor.secondary : ForgeColor.text)
            Spacer(minLength: 8)
            Image(systemName: w.has ? "checkmark" : "plus").font(ForgeFont.text(.footnote, .semibold)).foregroundStyle(w.has ? ForgeColor.goodInk : ForgeColor.trainingAccent)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 48).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(w.has ? .isSelected : [])
    }

    private func place(_ w: SkillLadderActions.Workout) {
        Task {
            if await model.add(card.id, to: w.id, repo: repo) {
                workouts = await model.workouts(card.id, repo: repo)
                failed = false
                try? await Task.sleep(for: .milliseconds(600))
                dismiss()
            } else { failed = true }
        }
    }
}
#endif
