#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// Today's session as one line under "Start training", on a day without a plan (`studio.day.*`). A plan, a finished workout
/// and a warning sign speak for themselves: then there is no line.
///
/// Analysis migration required: no.
@MainActor
final class DaySessionModel: ObservableObject {
    let studio = StudioController()
    @Published private(set) var day: StudioDaySession.Day?
    /// What the followed plan has for today, for the page; nil without a plan and while it is read.
    @Published private(set) var planned: PlannedDaySession.Answer?
    @Published private(set) var failed = false

    /// `whole` reads the day even while a plan is followed, for the page, which says so.
    func load(repo: Repository, hrMax: Int, whole: Bool = false) async {
        #if DEBUG
        if let demo = PlanDemoStates.day(PlanDemoStates.argument("--demo-daysession")) {
            if whole, demo == .planned { await studio.load(repo: repo); planned = await studio.plannedDay(repo: repo) }
            day = demo
            return
        }
        #endif
        guard let store = await repo.storeHandle() else { failed = day == nil; return }
        failed = false
        // The plans are looked up first: most days of most people have one, and nothing else needs to be read then.
        if !whole, await StudioPlanSync.followed(store: store, today: studio.today) { day = .planned; return }
        await studio.load(repo: repo)
        let defaults = UserDefaults.standard, guidance = repo.trainingGuidance
        let read = await studio.daySession(guidance: guidance, minutes: nil, place: nil, maxHeartRate: Double(hrMax),
                                           limits: PlanSafety.limits(guidance?.safety ?? TrainingSafety.Constraints()),
                                           equipmentProfiles: defaults.string(forKey: EquipmentProfiles.settingsKey),
                                           painReports: defaults.string(forKey: ExerciseSwap.settingsKey), repo: repo)
        let plan = whole && read == .planned ? await studio.plannedDay(repo: repo) : nil
        guard !Task.isCancelled else { return }
        planned = plan
        day = read
    }

    var line: String? { day.flatMap(StudioController.dayLine) }
}

struct ForgeDaySessionLine: View {
    @ObservedObject var model: DaySessionModel

    var body: some View {
        if let line = model.line {
            NavigationLink(value: ForgeRoute.daySession) {
                HStack(spacing: 12) {
                    Image(systemName: symbol).font(ForgeFont.text(.body, .semibold)).foregroundStyle(ForgeColor.trainingAccent)
                        .frame(width: 28).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: DaySessionText.title.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                        Text(verbatim: line).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                    }
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(ForgeFont.text(.footnote, .semibold)).foregroundStyle(ForgeColor.secondary)
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .transition(.opacity)
        }
    }

    private var symbol: String {
        switch model.day {
        case .session(let c, _): return StudioKind.symbol(c.family)
        case .paused: return "pause.circle"
        default: return "moon.zzz"
        }
    }
}

/// The session itself: what, how long, how hard, why this one, one button to start, and what would do as well.
struct ForgeDaySessionPage: View {
    @WatchedRepository(.refresh, .data(.strength), .data(.workouts), .guidance) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var active: ActiveSessionController
    @EnvironmentObject private var coach: AICoachEngine
    @EnvironmentObject private var router: NavRouter
    @UnobservedAppModel private var appModel: AppModel
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachOn = false
    @StateObject private var model = DaySessionModel()
    /// The one taken from "Or this instead".
    @State private var chosen: StudioDaySession.Choice?
    @State private var guided: StudioSession?
    @State private var starting = false
    @State private var notStarted = false
    @State private var saved = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.daySession), tab: .training, refresh: { await load() }) {
            if model.failed {
                ForgeStateLine(.failed(retry: { Task { await load() } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else if let day = model.day {
                content(day)
            } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.reloadKeyWithCaches(.strength, .workouts))|\(repo.trainingGuidance?.today ?? "")") { await load() }
        .fullScreenCover(item: $guided) { session in
            // Without a plan the session is saved as an ordinary workout; the followed plan's own session counts in it.
            StudioGuidedSessionView(session: session, profile: model.studio.active?.setup.effectiveProfile(model.studio.profile) ?? model.studio.profile, heartRate: { appModel.bpm },
                                    onFinish: { finish in
                                        Task {
                                            await model.studio.recordGuided(session, plan: model.studio.active, finish: finish, repo: repo)
                                            withAnimation(.easeOut(duration: 0.2)) { saved = true }
                                            await load()
                                        }
                                    },
                                    exerciseName: model.studio.exerciseName, planId: model.studio.active?.id)
        }
    }

    private func load() async { await model.load(repo: repo, hrMax: profile.hrMax, whole: true) }

    @ViewBuilder private func content(_ day: StudioDaySession.Day) -> some View {
        if saved {
            Label("Saved with your workouts.", systemImage: "checkmark.circle").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        switch day {
        case .session(let first, let others):
            let shown = chosen ?? first
            session(shown)
            instead(([first] + others).filter { $0 != shown }, rest: DaySessionText.restToo.words)
        case .rest(let gentle):
            if let chosen {
                session(chosen)
                instead(gentle.filter { $0 != chosen }, rest: DaySessionText.day(day)?.words)
            } else {
                ForgePagePhoto(name: Self.restPhoto)
                sentence(day, symbol: "moon.zzz")
                instead(gentle, rest: nil)
            }
        case .planned:
            let way = (label: String(localized: "This week's plan"), route: ForgeRoute.weekPlan)
            switch model.planned {
            case .sessions(let items):
                ForEach(items) { plannedSession($0) }
                link(way)
            case .done: sentence(DaySessionText.day(.done)?.words, symbol: "checkmark.circle", way: way)
            case .rest(let words):
                ForgePagePhoto(name: Self.restPhoto)
                sentence(words, symbol: "moon.zzz", way: way)
            case nil: sentence(day, symbol: "calendar", way: way)
            }
        case .paused(let kind):
            sentence(day, symbol: kind == .doctor ? "stethoscope" : "pause.circle", way: PageReady.planPause ? (AppPages.title(.planPause), .planPause) : nil)
        case .stop: sentence(day, symbol: "stethoscope")
        case .waiting: sentence(day, symbol: "bed.double")
        case .done: sentence(day, symbol: "checkmark.circle")
        }
        if coachOn, asksCoach(day) {
            Button {
                coach.pendingPrompt = String(localized: "Look at my Charge, this week's training and my routines, and suggest what I should train today.")
                router.openCoach()
            } label: {
                Text("Ask the coach instead").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                    .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func asksCoach(_ day: StudioDaySession.Day) -> Bool {
        switch day {
        case .session, .rest: return true
        default: return false
        }
    }

    /// The photo of its kind with what and how long, then how hard and why, then the one button.
    private func session(_ c: StudioDaySession.Choice) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: StudioKind.photo(c.family), eyebrow: DaySessionText.howLong(c).words, title: DaySessionText.what(c).words, height: 220)
            VStack(alignment: .leading, spacing: 14) {
                fact(symbol: "gauge.with.dots.needle.33percent", DaySessionText.howHard(c).words)
                fact(symbol: "lightbulb", DaySessionText.why(c.why).words)
                startButton { start(c) }.padding(.top, 4)
                if notStarted {
                    Text("This could not be started. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 0)
    }

    /// A session of the followed plan: its photo with name and length, and its start where it has one.
    private func plannedSession(_ item: PlannedDaySession.Item) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: StudioKind.photo(item.family), eyebrow: item.howLong, title: item.title, height: 220)
            switch item.start {
            case .guided(let session): startButton { guided = session }.padding(16)
            case .routine(let routine): startButton { active.requestStrength(routines: [routine]) }.padding(16)
            case .none: EmptyView()
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 0)
    }

    private func startButton(_ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack(spacing: 8) {
                if starting { ProgressView().tint(ForgeColor.onTrainingAccent) } else { Image(systemName: "play.fill").accessibilityHidden(true) }
                Text(verbatim: DaySessionText.start.words)
            }
            .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
        }
        .buttonStyle(StudioPressStyle())
        .disabled(starting)
    }

    private func fact(symbol: String, _ text: String) -> some View {
        Label {
            Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).foregroundStyle(ForgeColor.secondary)
        }
    }

    @ViewBuilder private func instead(_ others: [StudioDaySession.Choice], rest: String?) -> some View {
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: DaySessionText.instead.words).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                ForgeGroup {
                    ForEach(Array(others.enumerated()), id: \.offset) { index, c in
                        if index > 0 { ForgeRowDivider(inset: 56) }
                        Button { withAnimation(.snappy) { chosen = c } } label: {
                            ForgeRow(systemImage: StudioKind.symbol(c.family), tint: StudioKind.tint(c.family).color, title: DaySessionText.what(c).words,
                                     subtitle: DaySessionText.howLong(c).words, plainMark: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        if let rest {
            Text(verbatim: rest).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private static let restPhoto = "msg_rest_shoes"

    private func sentence(_ day: StudioDaySession.Day, symbol: String, way: (label: String, route: ForgeRoute)? = nil) -> some View {
        sentence(DaySessionText.day(day)?.words, symbol: symbol, way: way)
    }

    private func sentence(_ words: String?, symbol: String, way: (label: String, route: ForgeRoute)? = nil) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol).font(ForgeFont.text(.title, .medium)).foregroundStyle(ForgeColor.trainingAccent).accessibilityHidden(true)
            Text(verbatim: words ?? "").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
            if let way { link(way) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func link(_ way: (label: String, route: ForgeRoute)) -> some View {
        NavigationLink(value: way.route) {
            Text(verbatim: way.label).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// Strength becomes a routine the logger starts; everything else is played step by step.
    private func start(_ c: StudioDaySession.Choice) {
        guard c.family.isStrength else { guided = c.session; return }
        starting = true
        notStarted = false
        Task {
            defer { starting = false }
            guard let store = await repo.storeHandle(),
                  let id = try? await StudioPlanSync.keepDaySession(store: store, c.session, today: model.studio.today),
                  let routine = try? await store.trainingRoutines().first(where: { $0.id == id }) else { notStarted = true; return }
            active.requestStrength(routines: [routine])
        }
    }
}

#endif
