#if os(iOS)
import SwiftUI
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining

/// Starts a session of the day from wherever it is offered: the logger for a routine, the guided player for everything else.
///
/// Analysis migration required: no.
@MainActor
final class DaySessionStarter: ObservableObject {
    @Published var guided: StudioSession?
    @Published private(set) var starting = false
    @Published private(set) var notStarted = false

    /// Strength becomes a routine the logger starts; everything else is played step by step.
    func start(_ c: StudioDaySession.Choice, today: String, repo: Repository, active: ActiveSessionController) {
        guard c.family.isStrength else { play(c.session, active: active); return }
        starting = true
        notStarted = false
        Task {
            defer { starting = false }
            guard let store = await repo.storeHandle(),
                  let id = try? await StudioPlanSync.keepDaySession(store: store, c.session, today: today),
                  let routine = try? await store.trainingRoutines().first(where: { $0.id == id }) else { notStarted = true; return }
            active.requestStrength(routines: [routine])
        }
    }

    func start(_ item: PlannedDaySession.Item, active: ActiveSessionController) {
        switch item.start {
        case .guided(let session): play(session, active: active)
        case .routine(let routine): active.requestStrength(routines: [routine])
        case .none: break
        }
    }

    /// A workout that is already running comes back instead of a second one over it.
    private func play(_ session: StudioSession, active: ActiveSessionController) {
        if active.hasLiveSession { active.isPresented = true } else { guided = session }
    }
}

/// The guided player over the page a session was started from, and its record afterwards.
struct DaySessionPlayer: ViewModifier {
    @ObservedObject var starter: DaySessionStarter
    let studio: StudioController
    let repo: Repository
    let onSaved: () async -> Void
    @UnobservedAppModel private var appModel: AppModel

    func body(content: Content) -> some View {
        content.fullScreenCover(item: $starter.guided) { session in
            // Without a plan the session is saved as an ordinary workout; the followed plan's own session counts in it.
            StudioGuidedSessionView(session: session, profile: studio.active?.setup.effectiveProfile(studio.profile) ?? studio.profile,
                                    heartRate: { appModel.bpm },
                                    onFinish: { finish in
                                        Task {
                                            await studio.recordGuided(session, plan: studio.active, finish: finish, repo: repo)
                                            await onSaved()
                                        }
                                    },
                                    exerciseName: studio.exerciseName, planId: studio.active?.id)
        }
    }
}

/// The head of the Training tab: today's session on a photo with the button that starts it, and under it what else would do
/// today with the way to every other workout, so the wearer always chooses.
struct ForgeTrainingHero: View {
    @ObservedObject var model: DaySessionModel
    @ObservedObject var starter: DaySessionStarter
    let repo: Repository
    /// Opens the start sheet with every activity and routine.
    let onChoose: () -> Void
    @EnvironmentObject private var active: ActiveSessionController
    @State private var chosen: String?
    private var loading: Bool { model.day == nil && !model.failed }

    var body: some View {
        let hero = TrainingHero.read(model.day, planned: model.planned)
        let shown = hero.options.first { $0.id == chosen } ?? hero.options.first
        VStack(alignment: .leading, spacing: 12) {
            card(hero, shown)
            if hero.options.count > 1 { choices(hero.options, shown: shown) }
            ways
        }
    }

    private func card(_ hero: TrainingHero, _ shown: TrainingHero.Option?) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 56)
            if let shown {
                NavigationLink(value: ForgeRoute.daySession) { title(shown, source: hero.source) }.buttonStyle(.plain)
                startButton(shown)
            } else if loading {
                // The day is still read: no button that would mean something else a moment later.
                Capsule().fill(ForgeColor.onDarkPhoto.opacity(0.16)).frame(height: 50)
                    .accessibilityElement().accessibilityLabel(Text("loading"))
            } else {
                if let words = hero.words {
                    NavigationLink(value: ForgeRoute.daySession) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: words).font(ForgeFont.roundedText(.title2, .bold)).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Image(systemName: "chevron.right").font(ForgeFont.rowLabel).accessibilityHidden(true)
                        }
                        .foregroundStyle(ForgeColor.onDarkPhoto)
                        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                // A day that says rest has no start of its own; the two ways under the card stay open.
                if hero.words == nil { Button(action: onChoose) { startLabel(TrainingFlagshipText.startTraining) }.buttonStyle(LiquidPressStyle()) }
            }
            if starter.notStarted {
                Text("This could not be started. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhoto)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 250, alignment: .bottomLeading)
        .background { picture(shown?.photo ?? hero.photo) }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.feature, style: .continuous))
    }

    /// Where it comes from, its name and length; a tap opens the session's page with why this one.
    private func title(_ option: TrainingHero.Option, source: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let source { Text(verbatim: source).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhotoSecondary) }
            Text(verbatim: option.title).font(ForgeFont.roundedText(.title, .bold)).foregroundStyle(ForgeColor.onDarkPhoto)
                .contentTransition(.opacity)
            if let line = option.line { Text(verbatim: line).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.onDarkPhotoSecondary) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func startButton(_ option: TrainingHero.Option) -> some View {
        if option.needsChoice {
            Button(action: onChoose) { startLabel(TrainingFlagshipText.startTraining) }.buttonStyle(LiquidPressStyle())
        } else {
            Button {
                switch option.start {
                case .planned(let item): starter.start(item, active: active)
                case .suggested(let choice): starter.start(choice, today: model.studio.today, repo: repo, active: active)
                }
            } label: { startLabel(DaySessionText.start.words) }
            .buttonStyle(LiquidPressStyle())
            .disabled(starter.starting)
        }
    }

    private func startLabel(_ title: String) -> some View {
        HStack(spacing: 8) {
            if starter.starting { ProgressView().tint(ForgeColor.onTrainingAccent) } else { Image(systemName: "play.fill").accessibilityHidden(true) }
            Text(verbatim: title)
        }
        .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
        .frame(maxWidth: .infinity, minHeight: 50)
        .background { Capsule().fill(ForgeColor.trainingFill) }
        .contentShape(Capsule())
    }

    /// Whatever the day says: a free workout with one tap, and every activity and routine to choose from (owner 2026-12-31).
    private var ways: some View {
        HStack(spacing: 8) {
            way(String(localized: "Freestyle workout"), symbol: "dumbbell.fill") { active.requestStrength(routines: []) }
            way(String(localized: "Choose a workout"), symbol: "list.bullet", action: onChoose)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func way(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(ForgeColor.trainingAccent).accessibilityHidden(true)
                Text(verbatim: title).foregroundStyle(ForgeColor.text).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(ForgeFont.rowLabel)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52, maxHeight: .infinity)
            .background { ForgeCardSurface(radius: ForgeRadius.card) }
            .contentShape(Rectangle())
        }
        .buttonStyle(LiquidPressStyle())
    }

    /// Today's sessions as chips.
    private func choices(_ options: [TrainingHero.Option], shown: TrainingHero.Option?) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(options) { option in
                    let on = option.id == shown?.id
                    Button { withAnimation(.snappy) { chosen = option.id } } label: {
                        chip(option.title, ink: on ? ForgeColor.onTrainingAccent : ForgeColor.text) {
                            if on { Capsule().fill(ForgeColor.trainingFill) } else { ForgeCardSurface(radius: 22) }
                        }
                    }
                    .buttonStyle(LiquidPressStyle())
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
        .forgeKeepsSideSwipe()
    }

    private func chip(_ title: String, ink: Color, @ViewBuilder surface: () -> some View) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: title).lineLimit(1)
        }
        .font(ForgeFont.rowLabel).foregroundStyle(ink)
        .padding(.horizontal, 16).frame(minHeight: 44)
        .background(surface())
        .contentShape(Capsule())
    }

    private func picture(_ name: String) -> some View {
        GoalHeroImage(name: name)
            .overlay {
                LinearGradient(stops: [.init(color: .black.opacity(0.1), location: 0), .init(color: .black.opacity(0.35), location: 0.45),  // theme-ok: on a photo
                                       .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)  // theme-ok: on a photo
            }
            .accessibilityHidden(true)
    }
}

/// The three ways into training that are no session: programmes, exercises and routes, each on its own photo.
struct ForgeTrainingDiscover: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Discover").themedSectionLabel(otherwise: ForgeFont.section, color: ForgeColor.text).legibleOnPhoto()
                .accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    if PageReady.programmes { tile(.programmes, to: .programmes, photo: "studioPhoto_mobility") }
                    tile(.exercises, to: .exercises, photo: "studioPhoto_hybrid")
                    tile(.ways, to: .ways, photo: "routePhoto_running")
                }
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .forgeKeepsSideSwipe()
        }
        .padding(.top, 8)
    }

    private func tile(_ page: AppPages.ID, to route: ForgeRoute, photo: String) -> some View {
        NavigationLink(value: route) {
            Text(verbatim: AppPages.title(page)).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto)
                .multilineTextAlignment(.leading).lineLimit(2)
                .padding(14)
                .frame(width: 156, height: 128, alignment: .bottomLeading)
                .background {
                    GoalHeroImage(name: WearerPicture.name(photo))
                        .overlay {
                            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.3), .init(color: .black.opacity(0.72), location: 1)],  // theme-ok: on a photo
                                           startPoint: .top, endPoint: .bottom)
                        }
                }
                .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(LiquidPressStyle())
    }
}
#endif
