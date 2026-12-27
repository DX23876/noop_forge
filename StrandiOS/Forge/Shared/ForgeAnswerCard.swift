#if os(iOS)
import SwiftUI

/// One sentence as the answer to one question, its figure where it has one, what limits it, and folded away how it is
/// worked out. Never a verdict in red or green.
///
/// Analysis migration required: no.
struct ForgeAnswerCard: View {
    /// The question it answers ("Are you getting fitter?").
    let question: String
    let answer: String
    /// "62 of 100", "4 minutes": the figure the sentence rests on.
    var figure: String?
    var caveat: String?
    /// How this is worked out, in plain words.
    var made: String?
    @State private var open = false

    init(question: String, answer: String, figure: String? = nil, caveat: String? = nil, made: String? = nil) {
        self.question = question
        self.answer = answer
        self.figure = figure
        self.caveat = caveat
        self.made = made
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: question).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
                if let figure { Text.forgeFigure(figure, 28).foregroundStyle(ForgeColor.text) }
                Text(verbatim: answer).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                if let caveat { Text(verbatim: caveat).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
            if let made {
                DisclosureGroup(isExpanded: $open) {
                    Text(verbatim: made).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text("How this is worked out").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).frame(minHeight: 44)
                }
                .tint(ForgeColor.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}
#endif
