#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// The record day, read once for Today, the Training tab and its page. The reading waits for the night and the morning's
/// advice, and is only made again when a workout, a set or the advice changed.
///
/// Analysis migration required: no.
@MainActor
final class RecordDayModel: ObservableObject {
    static let shared = RecordDayModel()
    let studio = StudioController()
    @Published private(set) var page: RecordDayPage?
    @Published private(set) var starting = false
    @Published private(set) var notStarted = false
    private var calls: [RecordCall] = []
    private var readFor: String?
    private var reading: Task<Void, Never>?

    func load(repo: Repository, hrMax: Int, force: Bool = false) async {
        let g = repo.trainingGuidance
        let key = "\(repo.reloadKeyWithCaches(.strength, .workouts))|\(g?.today ?? "")|\(g?.advice.stance.rawValue ?? "")|\(TrainingPreferences.weightUnit.rawValue)"
        guard force || key != readFor else { await reading?.value; return }
        readFor = key
        reading?.cancel()
        // Its own task: the tab that asked may be left while it reads, and the other one shows the same card.
        let task = Task { await self.read(repo: repo, hrMax: hrMax) }
        reading = task
        await task.value
    }

    private func read(repo: Repository, hrMax: Int) async {
        #if DEBUG
        if let demo = RecordDemoStates.record(PlanDemoStates.argument("--demo-recordday"), today: studio.today) { show(demo); return }
        #endif
        await studio.load(repo: repo)
        var answer = await ask(repo: repo, hrMax: hrMax, final: false)
        if answer.wantsWeather, !Task.isCancelled {
            await RaceWeatherClient.refresh(studio, repo: repo)
            answer = await ask(repo: repo, hrMax: hrMax, final: true)
        }
        guard !Task.isCancelled else { return }
        show(answer)
    }

    private func ask(repo: Repository, hrMax: Int, final: Bool) async -> RecordDayAnswer {
        await studio.recordDay(guidance: repo.trainingGuidance, maxHeartRate: Double(hrMax),
                               painReports: UserDefaults.standard.string(forKey: ExerciseSwap.settingsKey), final: final, repo: repo)
    }

    private func show(_ answer: RecordDayAnswer) {
        calls = answer.calls
        // What was tried is said by the card now; the guide beside the workout is over.
        if let a = RecordAttemptStore.shared.attempt, a.day != studio.today || calls.contains(where: { $0.day == a.day && $0.outcome != nil }) {
            RecordAttemptStore.shared.set(nil)
        }
        let next = RecordDayPage.make(answer, today: studio.today, person: RecordPerson.now, exerciseName: studio.exerciseName)
        if next != page { withAnimation(.smooth) { page = next } }
    }

    /// The run with its distance and time ready, or the lift as a routine for the logger.
    func start(day: String, repo: Repository, active: ActiveSessionController) {
        guard !starting, let call = calls.first(where: { $0.day == day }) else { return }
        notStarted = false
        if let attempt = RecordAttempt(call) {
            RecordAttemptStore.shared.set(attempt)
            active.requestCardio(sport: "Running", targetZone: nil, gpsEnabled: true)
            return
        }
        starting = true
        Task {
            defer { starting = false }
            guard let store = await repo.storeHandle(),
                  let id = try? await StudioPlanSync.keepDaySession(store: store, studio.recordSession(call, title: RecordDayText.title.words), today: studio.today),
                  let routine = try? await store.trainingRoutines().first(where: { $0.id == id }) else { notStarted = true; return }
            active.requestStrength(routines: [routine])
        }
    }

    func decline(day: String, repo: Repository) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            try? await RecordDayBook.decline(day: day, store: store, now: Int(Date().timeIntervalSince1970))
            withAnimation(.smooth) { page?.card = nil }
        }
    }
}

enum RecordPerson {
    /// Whom the pictures show; nil while the profile does not say.
    static var now: MedalSeries.Person? {
        let d = UserDefaults.standard
        return MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }
}

/// Reads the record day for a tab; the tab shows the card where it stands.
struct RecordDayLoader: ViewModifier {
    @WatchedRepository(.refresh, .data(.strength), .data(.workouts), .guidance) private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore

    func body(content: Content) -> some View {
        content.task(id: "\(repo.reloadKeyWithCaches(.strength, .workouts))|\(repo.trainingGuidance?.today ?? "")") {
            if PageReady.recordDay { await RecordDayModel.shared.load(repo: repo, hrMax: profile.hrMax) }
        }
    }
}

/// The one card of the day a record is in reach, on Today and on the Training tab. Nothing at all on every other day.
struct ForgeRecordDaySlot: View {
    @ObservedObject private var model = RecordDayModel.shared
    @WatchedRepository() private var repo: Repository
    @EnvironmentObject private var active: ActiveSessionController

    var body: some View {
        if PageReady.recordDay, let card = model.page?.card, let page = model.page {
            ForgeRecordDayCard(card: card, page: page, starting: model.starting, notStarted: model.notStarted,
                               start: { model.start(day: card.day, repo: repo, active: active) },
                               decline: { model.decline(day: card.day, repo: repo) })
                .transition(.opacity)
        }
    }
}

/// A photo as large as the card with the goal set big on it. It opens on the best so far and rolls to what is possible
/// today, once; then why today, and one button.
struct ForgeRecordDayCard: View {
    let card: RecordDayPage.Card
    let page: RecordDayPage
    var starting = false
    var notStarted = false
    /// The page itself has no way to itself.
    var opens = true
    let start: () -> Void
    let decline: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shownFigure: String?
    @FollowsSettings(RecordDayRolled.key) private var followed

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
            if card.outcome == nil { call } else { outcome }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 440, alignment: .leading)
        .background {
            GoalHeroImage(name: "recordPhoto_" + card.photo)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0), .init(color: .black.opacity(0), location: 0.2),
                                           .init(color: .black.opacity(0.1), location: 0.34), .init(color: .black.opacity(0.72), location: 0.6),
                                           .init(color: .black.opacity(0.94), location: 1)], startPoint: .top, endPoint: .bottom)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .task(id: card.figure) { await roll() }
    }

    private var rolls: Bool { !reduceMotion && card.outcome == nil && !RecordDayRolled.done(card.day) }
    private var opening: String { rolls ? card.figureFrom : card.figure }

    private func roll() async {
        guard rolls else { shownFigure = card.figure; return }
        shownFigure = card.figureFrom
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        RecordDayRolled.keep(card.day)
        withAnimation(.smooth(duration: 1.1)) { shownFigure = card.figure }
    }

    @ViewBuilder private var head: some View {
        let title = HStack(spacing: 8) {
            Image(systemName: "flag.checkered").accessibilityHidden(true)
            Text(verbatim: page.title)
            Spacer(minLength: 8)
            if opens { Image(systemName: "chevron.right").font(ForgeFont.footnoteStrong).accessibilityHidden(true) }
        }
        .font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto)
        .frame(minHeight: 28)
        if opens {
            // The free part of the photo opens the page as well, not only the line on it.
            NavigationLink(value: ForgeRoute.recordDay) {
                VStack(spacing: 0) { title; Spacer(minLength: 148) }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            title.accessibilityAddTraits(.isHeader)
            Spacer(minLength: 148)
        }
    }

    private var call: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                if let exercise = card.exercise {
                    Text(verbatim: exercise).font(ForgeFont.section).foregroundStyle(ForgeColor.onDarkPhoto).fixedSize(horizontal: false, vertical: true)
                }
                Text(verbatim: card.figureLead).font(card.exercise == nil ? ForgeFont.section : ForgeFont.rowLabel)
                    .foregroundStyle(card.exercise == nil ? ForgeColor.onDarkPhoto : ForgeColor.onDarkPhotoSecondary)
                Text(verbatim: shownFigure ?? opening).font(ForgeFont.figure(card.figure.count > 7 ? 46 : 76))
                    .foregroundStyle(ForgeColor.onDarkPhoto).contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.5)
                    .accessibilityLabel(Text(verbatim: card.figure))
                Text(verbatim: card.best).font(ForgeFont.body).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 8) {
                chance
                ForEach(card.reasons) { reason in
                    line(symbol: RecordReasonMark.symbol(reason.id), reason.text)
                }
            }
            VStack(spacing: 4) {
                Button(action: start) {
                    HStack(spacing: 8) {
                        if starting { ProgressView().tint(ForgeColor.onTrainingAccent) } else { Image(systemName: "play.fill").accessibilityHidden(true) }
                        Text(verbatim: page.startText)
                    }
                    .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle()).disabled(starting)
                if notStarted {
                    Text("This could not be started. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhoto)
                }
                if let decline {
                    Button(action: decline) {
                        Text(verbatim: page.notTodayText).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhoto)
                            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    /// Three marks and the words that say the same.
    private var chance: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { n in
                    Capsule().fill(n < card.chanceLevel ? ForgeColor.onDarkPhoto : ForgeColor.onDarkPhoto.opacity(0.3)).frame(width: 5, height: 14)
                }
            }
            .frame(width: 24)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
            .accessibilityHidden(true)
            Text(verbatim: card.chanceText).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhoto).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func line(symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).font(ForgeFont.text(.footnote, .semibold)).foregroundStyle(ForgeColor.onDarkPhotoSecondary).frame(width: 24)
                .accessibilityHidden(true)
            Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.onDarkPhoto).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var outcome: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: card.exercise ?? card.goal).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
            Text(verbatim: card.outcomeHead ?? "").font(ForgeFont.roundedText(.largeTitle, .bold)).foregroundStyle(ForgeColor.onDarkPhoto)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: card.outcomeLine ?? "").font(ForgeFont.body).foregroundStyle(ForgeColor.onDarkPhoto).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The figure rolls once a day, not every time the tab comes back.
private enum RecordDayRolled {
    static let key = "records.rolled"
    static func done(_ day: String) -> Bool { UserDefaults.standard.string(forKey: key) == day }
    static func keep(_ day: String) { UserDefaults.standard.set(day, forKey: key) }
}

enum RecordReasonMark {
    static func symbol(_ why: String) -> String {
        switch why {
        case "recentRun": return "figure.run"
        case "recentSet": return "dumbbell.fill"
        case "coolAir": return "thermometer.low"
        case "rested": return "bed.double.fill"
        default: return "battery.100percent"
        }
    }
}
#endif
