#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

// One drill of a guided programme: the turnable figure large, its name and side, the seconds left in a ring and what comes
// next. The player decides everything; this only draws the running step.
//
// Analysis migration required: no.

struct StudioDrillStage<Controls: View>: View {
    let player: GuidedPlayer
    let step: GuidedStep
    let exerciseId: String
    let title: String
    let tint: Color
    let speaks: Bool
    let onClose: () -> Void
    let onToggleSpeaks: () -> Void
    @ViewBuilder let controls: () -> Controls
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed
    @State private var showsSteps = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared

    var body: some View {
        VStack(spacing: 16) {
            header
            picture
            words
            clock
            if let next = player.nextDrill {
                Text(String(localized: "Next: \(StudioGuidedText.title(next))"))
                    .font(ForgeFont.caption)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }
            controls()
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .onChange(of: exerciseId) { showsSteps = false }
    }

    private var header: some View {
        HStack(spacing: 12) {
            round("xmark", String(localized: "End"), onClose)
            VStack(spacing: 4) {
                Text(title).font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(.white).lineLimit(1)
                if let drill = player.drill {
                    Text(MovementText.number(drill.number, of: drill.count).words)
                        .font(ForgeFont.caption).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            round(speaks ? "speaker.wave.2.fill" : "speaker.slash.fill",
                  speaks ? String(localized: "Mute cues") : String(localized: "Speak cues"), onToggleSpeaks)
        }
        .padding(.top, 8)
    }

    private func round(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(.body, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44)
        }
        .background(.white.opacity(0.12), in: Circle())
        .accessibilityLabel(label)
    }

    /// The figure takes the room the rest leaves. The steps lie over it on request, so nothing moves.
    private var picture: some View {
        let name = StudioGuidedText.title(step)
        let steps = MovementShown.steps(exerciseId)
        let animation = MovementShown.exercise(exerciseId).flatMap { Exercise3DCatalog.animation(for: $0) }
        return ZStack {
            if let animation, !showsSteps {
                Exercise3DFigure(animation: animation, isFree: false, isPlaying: !player.paused && !motion.poseStill(reduceMotion))
                    .accessibilityElement()
                    .accessibilityLabel(String(localized: "Exercise demonstration for \(name)"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(steps.enumerated()), id: \.offset) { _, line in
                            Text(line).font(ForgeFont.body).foregroundStyle(.white).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(16)
                }
                .background(.white.opacity(0.08))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 140, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .overlay(alignment: .bottomTrailing) {
            if animation != nil, !steps.isEmpty {
                Button { showsSteps.toggle() } label: {
                    Image(systemName: showsSteps ? "figure.flexibility" : "info")
                        .font(.system(.body, weight: .semibold)).foregroundStyle(.white).frame(width: 44, height: 44)
                }
                .background(ForgeColor.guidedStage.opacity(0.7), in: Circle())
                .padding(12)
                .accessibilityLabel(showsSteps ? String(localized: "Exercise demonstration for \(name)") : String(localized: "How to do it"))
            }
        }
    }

    private var words: some View {
        VStack(spacing: 4) {
            Text(StudioGuidedText.title(step))
                .font(ForgeFont.roundedText(.title2, .bold)).foregroundStyle(.white)
                .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
            // A blank keeps the line's height, so the figure does not jump between two sides.
            Text(StudioGuidedText.drillNote(step) ?? " ")
                .font(ForgeFont.roundedText(.title3, .semibold)).foregroundStyle(step.isReady ? tint : .white.opacity(0.8))
        }
        .accessibilityElement(children: .combine)
    }

    private var clock: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.12), lineWidth: 8)
            Circle().trim(from: 0, to: StudioGuidedRun.progress(player) ?? 0)
                .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 1), value: player.stepSeconds)
                .id(player.current)
            Text(StudioGuidedText.big(player))
                .font(ForgeFont.fixed(36, .bold, design: .rounded)).monospacedDigit().foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5).padding(16)
        }
        .frame(width: 124, height: 124)
        .accessibilityElement(children: .combine)
    }
}
#endif
