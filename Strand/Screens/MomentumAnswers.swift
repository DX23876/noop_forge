import SwiftUI
import StrandAnalytics
import StrandDesign

/// The answers under a lively moment (memory coach plan, package 7): the morning talk's "How did you sleep?" and a
/// workout's "How did it feel?". A tap stores the answer at once (`Repository.answerMoment`) and marks it on every
/// surface that reads the feed; tapping another one changes it.
struct MomentumAnswers: View {
    let message: MomentumMessage
    let tint: Color
    @EnvironmentObject private var repo: Repository
    @ObservedObject private var store = MomentumStore.shared

    var body: some View {
        if !message.answers.isEmpty, let key = message.answerKey {
            HStack(spacing: 8) {
                ForEach(message.answers, id: \.value) { answer in
                    let on = message.answered == answer.value
                    Button {
                        store.answer(message, value: answer.value)
                        Task { await repo.answerMoment(kind: message.kind, key: key, value: answer.value) }
                    } label: {
                        Text(answer.title)
                            .font(StrandFont.caption)
                            .foregroundStyle(on ? StrandPalette.surfaceBase : tint)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(on ? tint : tint.opacity(0.12)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}
