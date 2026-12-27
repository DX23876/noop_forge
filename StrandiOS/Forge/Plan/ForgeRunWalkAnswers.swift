#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// "How was it?" after a run with walking breaks, with its three answers. The next runs are written from the answer, so
/// nobody has to choose a level. The same three stand after a guided run, on a recorded workout and in the plan.
///
/// Analysis migration required: no.
struct RunWalkAnswers: View {
    let chosen: LadderProgress.Outcome?
    var tint: Color = ForgeColor.trainingAccent
    var onTint: Color = ForgeColor.onTrainingAccent
    var busy = false
    let onAnswer: (LadderProgress.Outcome) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: RunWalkText.askHow.words).font(ForgeFont.roundedText(.headline)).foregroundStyle(ForgeColor.text)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { chips }
                VStack(spacing: 8) { chips }
            }
            .strandHaptic(.selection, trigger: chosen)
            .disabled(busy)
        }
    }

    private var chips: some View {
        ForEach(LadderProgress.Outcome.allCases, id: \.self) { answer in
            let selected = chosen == answer
            Button { onAnswer(answer) } label: {
                Text(verbatim: RunWalkText.answer(answer).words)
                    .font(ForgeFont.text(.callout, selected ? .semibold : .regular))
                    .foregroundStyle(selected ? onTint : ForgeColor.text)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(Capsule().fill(selected ? tint : ForgeColor.raised))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
        }
    }
}

/// A run of the programme that is done: what it was, the three answers and what the one given means for the plan.
struct RunWalkAskCard: View {
    let ask: StudioController.RunWalkAsk
    var busy = false
    var failed = false
    let onAnswer: (LadderProgress.Outcome) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let step = StudioRunWalk.step(of: ask.session) {
                Text(verbatim: "\(StudioDateText.weekday(ask.day)): \(RunWalkText.step(StudioRunWalk.ladder[step]).words)")
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            RunWalkAnswers(chosen: ask.chosen, busy: busy, onAnswer: onAnswer)
            if let chosen = ask.chosen {
                Text(verbatim: RunWalkText.outcome(chosen).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if failed {
                Text("This could not be saved. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}
#endif
