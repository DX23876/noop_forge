#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

// The guided session (ui-brief.md §6): full screen and dark, the current step huge (time left or distance), the target
// band as a gauge with the live strap pulse, the session profile underneath with the current step lit, and the next
// step previewed. The core's `GuidedPlayer` decides every step change and cue; this view only feeds it a one-second
// tick and the strap's heart rate, then shows, buzzes and (into headphones) speaks what it returns.
//
// Analysis migration required: no.

/// The running session on the iPhone: the shared `StudioGuidedRun` (StudioSessionLogic.swift, which Android's core runs
/// too) published for the view, plus the iPhone's own voice.
@MainActor
final class StudioGuidedModel: ObservableObject {
    @Published private(set) var run: StudioGuidedRun
    @Published var speaks = true
    private let speaker = WorkoutSpeaker()

    /// The plan and week it counts in, and whether it is recorded at all: a demo page leaves nothing behind.
    private let id: UUID
    private let planId: String?
    private let week: Int?
    private let records: Bool

    init(session: StudioSession, profile: AthleteProfile?, planId: String?, week: Int?, records: Bool) {
        run = StudioGuidedRun(session: session, profile: profile)
        id = UUID()
        self.planId = planId
        self.week = week
        self.records = records
    }

    /// The session the app was closed on, paused at its step.
    init(_ waiting: StudioGuidedWaiting) {
        run = waiting.restored
        id = waiting.id
        planId = waiting.planId
        week = waiting.week
        records = true
    }

    private func keep() {
        if records { StudioGuidedKeep.note(id, run, planId: planId, week: week) }
    }

    var player: GuidedPlayer { run.player }
    var lastCue: GuidedStep.Cue? { run.lastCue }
    var session: StudioSession { run.session }
    var bars: [StudioProfileBar] { run.bars }
    var currentBar: Int? { run.currentBar }

    /// The whole seconds already given to the session, on a clock that runs on while the phone is locked.
    private var counted = ContinuousClock.now

    /// Gives the session the time that really passed: a late timer or a locked phone does not stretch it.
    func tick(heartRate: Int?) {
        // A timer a moment early still counts as its second.
        let passed: Duration = ContinuousClock.now - counted + .milliseconds(300)
        let seconds = Int(passed.components.seconds)
        guard seconds > 0 else { return }
        counted = counted.advanced(by: .seconds(seconds))
        var copy = run
        let events = copy.tick(heartRate: heartRate, sensors: SensorRecording.shared.live(at: Date().timeIntervalSince1970),
                               seconds: seconds)
        run = copy
        keep()
        say(events)
    }

    func next() {
        var copy = run
        let events = copy.next()
        run = copy
        keep()
        say(events)
    }

    /// How the session ended, for the caller that records it.
    func finish(_ answers: StudioCompletionAnswers = StudioCompletionAnswers()) -> StudioGuidedFinish {
        handedOver = true
        var finish = run.finish(answers)
        if records { finish.keptId = id }
        return finish
    }

    /// The caller saves the session, so its sensor values are no longer this model's to drop.
    private var handedOver = false

    /// Ends it where it stands; the screen after a session follows.
    func endHere() {
        var copy = run
        copy.endHere()
        run = copy
        keep()
    }

    /// Left without saving.
    func discard() {
        if records { StudioGuidedKeep.clear() }
    }

    /// The session that still waited for its answer when this one began; the view saves it.
    private var leftBehind: StudioGuidedWaiting?

    func takeLeftBehind() -> StudioGuidedWaiting? {
        defer { leftBehind = nil }
        return leftBehind
    }

    func begin() {
        if records, leftBehind == nil { leftBehind = StudioGuidedKeep.leftBehind(by: id) }
        StudioGuidedKeep.onScreen += 1
        TrainingSensorHub.shared.need(.guided)
        counted = ContinuousClock.now
        guard !handedOver else { return }
        var copy = run
        copy.recordSensors()
        run = copy
    }

    func leave() {
        StudioGuidedKeep.onScreen = max(0, StudioGuidedKeep.onScreen - 1)
        TrainingSensorHub.shared.done(.guided)
        if !handedOver { run.dropSensors() }
    }

    func togglePause() {
        var copy = run
        copy.togglePause()
        run = copy
        keep()
    }

    private func say(_ events: [GuidedPlayer.Event]) {
        if speaks, let text = run.spoken(events) { speaker.speak(text, locale: .current) }
    }
}

struct StudioGuidedSessionView: View {
    @FollowsSettings private var followed
    @StateObject private var model: StudioGuidedModel
    /// The live strap pulse, read by the caller from the one live source.
    let heartRate: () -> Int?
    /// What the screen after the session says, read once the session is over (nil without a plan).
    var recap: (GuidedPlayer) async -> StudioSessionRecap? = { _ in nil }
    var onFinish: (StudioGuidedFinish) -> Void = { _ in }
    var exerciseName: (String) -> String = { $0 }
    @State private var finishedRecap: StudioSessionRecap?
    /// The question at the X, and whether the session ran before it was asked.
    @State private var asksToEnd = false
    @State private var ranBefore = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @WatchedRepository() private var repo: Repository

    init(session: StudioSession, profile: AthleteProfile?, heartRate: @escaping () -> Int?,
         recap: @escaping (GuidedPlayer) async -> StudioSessionRecap? = { _ in nil },
         onFinish: @escaping (StudioGuidedFinish) -> Void = { _ in },
         exerciseName: @escaping (String) -> String = { $0 },
         planId: String? = nil, week: Int? = nil, records: Bool = true) {
        _model = StateObject(wrappedValue: StudioGuidedModel(session: session, profile: profile, planId: planId, week: week,
                                                            records: records))
        self.heartRate = heartRate
        self.recap = recap
        self.onFinish = onFinish
        self.exerciseName = exerciseName
    }

    /// The session the app was closed on.
    init(resuming waiting: StudioGuidedWaiting, heartRate: @escaping () -> Int?,
         recap: @escaping (GuidedPlayer) async -> StudioSessionRecap?,
         onFinish: @escaping (StudioGuidedFinish) -> Void, exerciseName: @escaping (String) -> String) {
        _model = StateObject(wrappedValue: StudioGuidedModel(waiting))
        self.heartRate = heartRate
        self.recap = recap
        self.onFinish = onFinish
        self.exerciseName = exerciseName
    }

    private var tint: Color { StudioKind.tint(model.session.family).color }

    var body: some View {
        content.onAppear { model.begin(); saveLeftBehind() }.onDisappear { model.leave() }
            .alert(StudioGuidedKeepText.endTitle, isPresented: $asksToEnd) {
                Button(StudioGuidedKeepText.goOn, role: .cancel) { if ranBefore, model.player.paused { model.togglePause() } }
                Button(StudioGuidedKeepText.save) { model.endHere() }
                Button(StudioGuidedKeepText.discard, role: .destructive) { model.discard(); dismiss() }
            } message: { Text(StudioGuidedKeepText.endBody) }
    }

    /// One session is written down at a time, so one that was never answered for is saved before this one takes its place.
    private func saveLeftBehind() {
        guard let left = model.takeLeftBehind() else { return }
        let repo = repo
        Task {
            let studio = StudioController()
            await studio.load(repo: repo)
            await studio.saveWaiting(left, repo: repo)
        }
    }

    /// The X: under a minute it just leaves, after that it pauses and asks what becomes of the session.
    private func close() {
        guard model.run.worthSaving else {
            model.discard()
            dismiss()
            return
        }
        ranBefore = !model.player.paused
        if ranBefore { model.togglePause() }
        asksToEnd = true
    }

    @ViewBuilder private var content: some View {
        let player = model.player
        if player.isFinished, !model.run.worthSaving {
            // Skipped through in under a minute: there is nothing to save, so it goes as the X would let it go.
            ForgeColor.guidedStage.ignoresSafeArea().onAppear { model.discard(); dismiss() }
        } else if player.isFinished {
            StudioCompletionView(session: model.session, seconds: player.totalSeconds, recap: finishedRecap, tint: tint,
                                 onSave: { answers in
                                     onFinish(model.finish(answers))
                                     dismiss()
                                 },
                                 onNotNow: {
                                     onFinish(model.finish())
                                     dismiss()
                                 },
                                 exerciseName: exerciseName, asksEffort: model.run.asksEffort)
                .padding(24)
                .background(ForgeColor.guidedStage.ignoresSafeArea())
                .environment(\.colorScheme, .dark)
                .task { finishedRecap = await recap(player) }
                .onAppear { UIApplication.shared.isIdleTimerDisabled = false }
        } else {
            running(player)
        }
    }

    private func running(_ player: GuidedPlayer) -> some View {
        stage(player)
        .background(ForgeColor.guidedStage.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .strandCue(trigger: model.player.current) {
            switch model.player.step?.haptic {
            case .long: return .commit
            case .double: return .engage
            case .triple: return .success
            case .tap: return .light
            default: return nil
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in
            model.tick(heartRate: heartRate())
        }
        .persistentSystemOverlays(.hidden)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }

    @ViewBuilder private func stage(_ player: GuidedPlayer) -> some View {
        if let step = player.step, step.isDrill, let id = step.exerciseId, MovementShown.exercise(id) != nil {
            StudioDrillStage(player: player, step: step, exerciseId: id, title: StudioSessionText.title(model.session), tint: tint,
                             speaks: model.speaks, onClose: { close() }, onToggleSpeaks: { model.speaks.toggle() }) { controls(player) }
        } else {
            photoStage(player)
        }
    }

    private func photoStage(_ player: GuidedPlayer) -> some View {
        VStack(spacing: 0) {
            // The session's photo melts into the dark stage (design round 2026-12-11, "big photos, bold").
            StudioPhotoHeader(photo: StudioKind.photo(model.session),
                              eyebrow: String(localized: "Step \(min(player.position, player.stepCount)) of \(player.stepCount)"),
                              title: StudioSessionText.title(model.session),
                              height: 190, fadesInto: ForgeColor.guidedStage)
                .overlay(alignment: .top) { header.padding(.horizontal, 12) }
            VStack(spacing: 20) {
                Spacer(minLength: 0)
                current(player)
                Spacer(minLength: 0)
                if !model.bars.isEmpty {
                    StudioStepProfile(bars: model.bars, tint: tint, highlight: model.currentBar)
                        .frame(height: 56)
                }
                controls(player)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .ignoresSafeArea(edges: .top)
    }

    private var header: some View {
        HStack {
            Button { close() } label: {
                Image(systemName: "xmark").font(.system(.body, weight: .semibold))
                    .frame(width: 44, height: 44)
            }
            .background(.black.opacity(0.35), in: Circle())
            .accessibilityLabel(String(localized: "End"))
            Spacer()
            Button { model.speaks.toggle() } label: {
                Image(systemName: model.speaks ? "speaker.wave.2.fill" : "speaker.slash.fill")
                    .frame(width: 44, height: 44)
            }
            .background(.black.opacity(0.35), in: Circle())
            .accessibilityLabel(model.speaks ? String(localized: "Mute cues") : String(localized: "Speak cues"))
        }
        .foregroundStyle(.white)
        .padding(.top, 54)
    }

    @ViewBuilder private func current(_ player: GuidedPlayer) -> some View {
        if let step = player.step {
            VStack(spacing: 10) {
                Text(StudioGuidedText.title(step))
                    .font(ForgeFont.roundedText(.title2, .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(StudioTileBackground(tint: tint, radius: ForgeRadius.tile))
                Text(StudioGuidedText.big(player))
                    .font(ForgeFont.fixed(88, .bold, design: .rounded))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                    .foregroundStyle(.white)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .snappy, value: player.stepSeconds)
                    .padding(.horizontal, 24)
                    .frame(width: ringSize, height: ringSize)
                    // A timed step fills its ring as it runs (round-2 plan B.4.8), so the time left reads at a glance.
                    .background { ring(progress(player)).id(player.current) }
                if let line = StudioGuidedText.aim(step) {
                    Text(line)
                        .font(ForgeFont.roundedText(.title3, .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                if let tip = StudioStepText.tip(step.cueKey) {
                    Text(tip)
                        .font(ForgeFont.body)
                        .foregroundStyle(.white.opacity(0.8))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let pacing = StudioPacingLine.make(model.run.pacing) { paceNow(pacing) }
                pulse(step)
                if let next = player.next, next.startCue != .done {
                    Text(String(localized: "Next: \(StudioGuidedText.title(next))"))
                        .font(ForgeFont.caption)
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 6)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private let ringSize: CGFloat = 248

    /// The share of a timed step that has run; nil for a step that ends by distance or by hand.
    private func progress(_ player: GuidedPlayer) -> Double? { StudioGuidedRun.progress(player) }

    @ViewBuilder private func ring(_ share: Double?) -> some View {
        if let share {
            ZStack {
                Circle().stroke(.white.opacity(0.12), lineWidth: 8)
                Circle().trim(from: 0, to: share)
                    .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(reduceMotion ? nil : .linear(duration: 1), value: share)
            }
            .padding(4)
            .accessibilityHidden(true)
        }
    }

    /// What the power meter or foot pod says against the step's range.
    private func paceNow(_ line: StudioPacingLine) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(line.value) · \(line.advice)")
                .font(ForgeFont.headerTitle).monospacedDigit()
                .foregroundStyle(.white)
            if let standing = line.standing {
                Text(verbatim: standing).font(ForgeFont.caption).foregroundStyle(.white.opacity(0.7))
            }
        }
        .multilineTextAlignment(.center)
    }

    /// The live pulse against the step's band (or the recovery's target), as a short gauge.
    @ViewBuilder private func pulse(_ step: GuidedStep) -> some View {
        let bpm = heartRate()
        let band = StudioGuidedRun.band(step)
        HStack(spacing: 10) {
            Image(systemName: "heart.fill").foregroundStyle(ForgeColor.food)
            Text(bpm.map { "\($0)" } ?? "–")
                .font(ForgeFont.roundedText(.title2, .semibold))
                .monospacedDigit()
                .foregroundStyle(.white)
            if let band {
                Gauge(value: Double(min(max(bpm ?? band.lowerBound, band.lowerBound - 20), band.upperBound + 20)),
                      in: Double(band.lowerBound - 20)...Double(band.upperBound + 20)) { EmptyView() }
                    .gaugeStyle(.accessoryLinear)
                    .tint(Gradient(colors: [.white.opacity(0.4), tint, .white.opacity(0.4)]))
                    .frame(maxWidth: 160)
            }
        }
        .padding(.top, 8)
    }

    private func controls(_ player: GuidedPlayer) -> some View {
        HStack(spacing: 16) {
            Button { model.togglePause() } label: {
                Label(player.paused ? String(localized: "Resume") : String(localized: "Pause"),
                      systemImage: player.paused ? "play.fill" : "pause.fill")
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            // Pause and resume are the session's own action, so they take Training's orange; skipping a step is
            // the exception and stays a quiet white outline on the dark stage.
            .buttonStyle(.noopProminent)
            .noopTint(ForgeColor.trainingAccent)
            Button { model.next() } label: {
                Label(String(localized: "Skip"), systemImage: "forward.end.fill")
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.bordered) // theme-ok: on the dark stage
            .buttonBorderShape(.capsule)
            .tint(.white)
        }
        .font(ForgeFont.roundedText(.headline, .bold))
        .disabled(player.isFinished)
        .opacity(player.isFinished ? 0 : 1)
    }
}

#endif
