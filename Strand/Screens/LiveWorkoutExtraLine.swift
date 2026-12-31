import SwiftUI
import StrandDesign

/// The one line under the clock for whatever matters most right now: off the route, a turn close ahead, the last lap, what is left for hard
/// riding, the beat. Which of them it is, the core decides.
///
/// Analysis migration required: no.
struct LiveWorkoutExtraLine: View {
    @ObservedObject private var extras = LiveWorkoutExtras.shared

    var body: some View {
        if let line = extras.line {
            HStack(spacing: NoopMetrics.space3) {
                mark(line)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: line.text).font(StrandFont.headline).monospacedDigit().foregroundStyle(StrandPalette.textPrimary)
                    if let detail = line.detail {
                        Text(verbatim: detail).font(StrandFont.subhead).monospacedDigit().foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder private func mark(_ line: LiveWorkoutExtras.Line) -> some View {
        let tint = line.kind == .offRoute && line.isNews ? StrandPalette.statusWarningForeground : StrandPalette.trainingTint
        Group {
            if let turn = line.turn {
                Image(systemName: "arrow.up").rotationEffect(.degrees(turn))
            } else {
                Image(systemName: symbol(line))
            }
        }
        .font(StrandFont.headline).foregroundStyle(tint).frame(width: 28).accessibilityHidden(true)
    }

    private func symbol(_ line: LiveWorkoutExtras.Line) -> String {
        switch line.kind {
        case .offRoute: return "arrow.triangle.turn.up.right.diamond"
        case .turn: return line.ahead.map(LiveFollowText.symbol) ?? "arrow.turn.up.right"
        case .cue: return "figure.walk"
        case .lap: return "flag.fill"
        case .reserve: return "bolt.fill"
        case .beat: return "metronome"
        }
    }
}
