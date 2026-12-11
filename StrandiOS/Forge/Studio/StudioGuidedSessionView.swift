#if os(iOS)
import SwiftUI
import StrandDesign
import StrandTraining

// The guided session (ui-brief.md §6): full screen and dark, the current step huge (time left or distance), the target
// band as a gauge with the live strap pulse, the session profile underneath with the current step lit, and the next
// step previewed. The core's `GuidedPlayer` decides every step change and cue; this view only feeds it a one-second
// tick and the strap's heart rate, then shows, buzzes and (into headphones) speaks what it returns.
//
// Analysis migration required: no.

@MainActor
final class StudioGuidedModel: ObservableObject {
    @Published private(set) var player: GuidedPlayer
    @Published private(set) var lastCue: GuidedStep.Cue?
    @Published var speaks = true
    /// Wall-clock moments of the first running second and of the end, so the recorded workout covers the minutes the
    /// session really ran (pauses and the completion screen left out of neither end).
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?
    let session: StudioSession
    let bars: [StudioProfileBar]
    private let speaker = WorkoutSpeaker()
    /// Bar index of each guided step (endurance only; strength steps draw no profile).
    private let barOfStep: [Int: Int]

    init(session: StudioSession, profile: AthleteProfile?) {
        self.session = session
        let steps = GuidedScript.make(session: session, profile: profile)
        self.player = GuidedPlayer(steps: steps)
        if case .endurance(let e) = session.content {
            bars = StudioProfileBar.bars(for: session, profile: profile)
            barOfStep = Dictionary(uniqueKeysWithValues: steps.indices.filter { $0 < e.flattened.count }.map { ($0, $0) })
        } else {
            bars = []
            barOfStep = [:]
        }
        if let first = player.startEvent() { lastCue = first.cue }
    }

    var currentBar: Int? { barOfStep[player.current] }

    func tick(heartRate: Int?) {
        var copy = player
        if startedAt == nil, !copy.paused, !copy.isFinished { startedAt = Date().addingTimeInterval(-1) }
        let events = copy.tick(seconds: 1, heartRate: heartRate)
        player = copy
        noteEnd()
        handle(events)
    }

    func next() {
        var copy = player
        let events = copy.skip()
        player = copy
        noteEnd()
        handle(events)
    }

    private func noteEnd() {
        if player.isFinished, finishedAt == nil { finishedAt = Date() }
    }

    /// How the session ended, for the caller that records it.
    func finish(_ answers: StudioCompletionAnswers = StudioCompletionAnswers()) -> StudioGuidedFinish {
        let end = finishedAt ?? Date()
        return StudioGuidedFinish(seconds: player.totalSeconds,
                                  startTs: Int((startedAt ?? end).timeIntervalSince1970),
                                  endTs: Int(end.timeIntervalSince1970), effort: answers.effort,
                                  feeling: answers.feeling, length: answers.length, sore: answers.sore,
                                  liked: answers.liked)
    }

    func togglePause() {
        var copy = player
        copy.setPaused(!copy.paused)
        player = copy
    }

    private func handle(_ events: [GuidedPlayer.Event]) {
        guard let last = events.last else { return }
        lastCue = last.cue
        if speaks { speaker.speak(StudioGuidedText.spoken(last.cue, step: player.step), locale: .current) }
    }
}

/// How a guided session ended: its active seconds, its wall-clock window and the two optional answers from the screen
/// after it.
struct StudioGuidedFinish: Equatable {
    var seconds: Int
    var startTs: Int
    var endTs: Int
    var effort: Int?
    var feeling: Int?
    /// "Tell me more": −1 too short, +1 too long (round-2 plan B.2.6).
    var length: Int? = nil
    /// "Something hurt?": the parts to spare (B.2.5).
    var sore: Set<BodyCare.Part> = []
    /// "Tell me more" for strength: exercise id → liked or not (B.2.4).
    var liked: [String: Bool] = [:]
}

struct StudioGuidedSessionView: View {
    @StateObject private var model: StudioGuidedModel
    /// The live strap pulse, read by the caller from the one live source.
    let heartRate: () -> Int?
    /// What the screen after the session says, read once the session is over (nil without a plan).
    var recap: (GuidedPlayer) async -> StudioSessionRecap? = { _ in nil }
    var onFinish: (StudioGuidedFinish) -> Void = { _ in }
    var exerciseName: (String) -> String = { $0 }
    @State private var finishedRecap: StudioSessionRecap?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(session: StudioSession, profile: AthleteProfile?, heartRate: @escaping () -> Int?,
         recap: @escaping (GuidedPlayer) async -> StudioSessionRecap? = { _ in nil },
         onFinish: @escaping (StudioGuidedFinish) -> Void = { _ in },
         exerciseName: @escaping (String) -> String = { $0 }) {
        _model = StateObject(wrappedValue: StudioGuidedModel(session: session, profile: profile))
        self.heartRate = heartRate
        self.recap = recap
        self.onFinish = onFinish
        self.exerciseName = exerciseName
    }

    private var tint: Color { StudioKind.tint(model.session.family) }

    var body: some View {
        let player = model.player
        if player.isFinished {
            StudioCompletionView(session: model.session, seconds: player.totalSeconds, recap: finishedRecap, tint: tint,
                                 onSave: { answers in
                                     onFinish(model.finish(answers))
                                     dismiss()
                                 },
                                 onNotNow: {
                                     onFinish(model.finish())
                                     dismiss()
                                 },
                                 exerciseName: exerciseName)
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
        VStack(spacing: 0) {
            // The session's photo melts into the dark stage (design round 2026-12-11, "big photos, bold").
            StudioPhotoHeader(photo: StudioKind.photo(model.session.family),
                              eyebrow: String(localized: "Step \(min(player.current + 1, player.stepCount)) of \(player.stepCount)"),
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
        .background(ForgeColor.guidedStage.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .sensoryFeedback(trigger: model.player.current) { _, _ in
            switch model.player.step?.haptic {
            case .long: return .impact(weight: .heavy)
            case .double: return .impact(weight: .medium)
            case .triple: return .success
            case .tap: return .impact(weight: .light)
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

    private var header: some View {
        HStack {
            Button { dismiss() } label: {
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
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(StudioTileBackground(tint: tint, radius: 18))
                Text(StudioGuidedText.big(player))
                    .font(.system(size: 88, weight: .bold, design: .rounded))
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
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                }
                pulse(step)
                if let next = player.next, next.startCue != .done {
                    Text(String(localized: "Next: \(StudioGuidedText.title(next))"))
                        .font(.system(.footnote))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 6)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }

    private let ringSize: CGFloat = 248

    /// The share of a timed step that has run; nil for a step that ends by distance or by hand.
    private func progress(_ player: GuidedPlayer) -> Double? {
        switch player.step?.length {
        case .seconds(let n) where n > 0: return min(1, Double(player.stepSeconds) / Double(n))
        case .untilHeartRateBelow(_, let cap) where cap > 0: return min(1, Double(player.stepSeconds) / Double(cap))
        default: return nil
        }
    }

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

    /// The live pulse against the step's band (or the recovery's target), as a short gauge.
    @ViewBuilder private func pulse(_ step: GuidedStep) -> some View {
        let bpm = heartRate()
        let band: ClosedRange<Int>? = {
            if case .untilHeartRateBelow(let target, _) = step.length { return 60...target }
            return step.heartRateBand
        }()
        HStack(spacing: 10) {
            Image(systemName: "heart.fill").foregroundStyle(ForgeColor.food)
            Text(bpm.map { "\($0)" } ?? "–")
                .font(.system(.title2, design: .rounded, weight: .semibold))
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
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .tint(ForgeColor.trainingAccent)
            .foregroundStyle(ForgeColor.onTrainingAccent)
            Button { model.next() } label: {
                Label(String(localized: "Skip"), systemImage: "forward.end.fill")
                    .frame(maxWidth: .infinity, minHeight: 56)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(.white)
        }
        .font(.system(.headline, design: .rounded, weight: .bold))
        .disabled(player.isFinished)
        .opacity(player.isFinished ? 0 : 1)
    }
}

/// Words of the guided session: what the step is, the big figure, the aim and the spoken cue.
enum StudioGuidedText {
    static func title(_ step: GuidedStep) -> String {
        if step.role == .drill, let name = StudioStepText.swimDrill(step.cueKey) { return name }
        if let role = step.role, step.exerciseId == nil { return StudioStepText.role(role) }
        if step.role == .recover { return String(localized: "Recover") }
        if let set = step.setIndex { return String(localized: "Set \(set + 1)") }
        return String(localized: "Next")
    }

    static func big(_ player: GuidedPlayer) -> String {
        if let left = player.secondsLeft { return Duration.seconds(left).formatted(.time(pattern: .minuteSecond)) }
        if let meters = player.metersLeft {
            return Measurement(value: meters, unit: UnitLength.meters)
                .formatted(.measurement(width: .abbreviated, usage: .road))
        }
        if let reps = player.step?.reps {
            return reps.lowerBound == reps.upperBound ? "\(reps.lowerBound)" : "\(reps.lowerBound)–\(reps.upperBound)"
        }
        return Duration.seconds(player.stepSeconds).formatted(.time(pattern: .minuteSecond))
    }

    static func aim(_ step: GuidedStep) -> String? {
        if let band = step.paceBand, step.swim == true {
            return String(localized: "Pace \(StudioStepText.swimPace(band.lowerBound))–\(StudioStepText.swimPace(band.upperBound)) /100 m")
        }
        if let band = step.paceBand {
            return String(localized: "Pace \(StudioStepText.pace(band.lowerBound))–\(StudioStepText.pace(band.upperBound)) /km")
        }
        if let band = step.powerBand {
            return String(localized: "Hold \(band.lowerBound) to \(band.upperBound) watts")
        }
        if let band = step.heartRateBand { return String(localized: "Pulse \(band.lowerBound)–\(band.upperBound)") }
        if let kg = step.suggestedKg {
            return Measurement(value: kg, unit: UnitMass.kilograms).formatted(.measurement(width: .abbreviated, usage: .asProvided))
        }
        return step.effort.map(StudioKind.effortWord)
    }

    static func spoken(_ cue: GuidedStep.Cue, step: GuidedStep?) -> String {
        switch cue {
        case .start, .next, .nextExercise, .setReady, .restOver:
            guard let step else { return "" }
            return [title(step), aim(step)].compactMap { $0 }.joined(separator: ". ")
        case .halfway: return String(localized: "Halfway")
        case .tenSecondsLeft: return String(localized: "Ten seconds")
        case .lastOne: return String(localized: "Last one")
        case .slowDown: return String(localized: "Ease off a little")
        case .speedUp: return String(localized: "A little faster")
        case .holdIt: return String(localized: "Good, hold this")
        case .recoverUntilHeartRate: return String(localized: "Recover until your pulse comes down")
        case .done: return String(localized: "Done. Well trained.")
        }
    }
}
#endif
