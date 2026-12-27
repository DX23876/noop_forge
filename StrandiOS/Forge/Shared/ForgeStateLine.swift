#if os(iOS)
import SwiftUI
import StrandDesign

/// What a card or a page says while it has nothing to show. Reading, not readable and nothing yet are three different
/// things, and none of them may look like one of the others.
///
/// Analysis migration required: no.
struct ForgeStateLine: View {
    enum Shown {
        /// Still being read: grey lines, no sentence.
        case loading(lines: Int = 2)
        /// It could not be read. What was read before stays where it is; this stands under it.
        case failed(retry: () -> Void)
        /// Nothing there yet: one sentence that names the next step, from the core, and the step itself where there is one.
        case empty(String, step: (label: String, run: () -> Void)? = nil)
        /// Something is there, but too little: "3 of 5" with the sentence that says what is missing.
        case tooLittle(String, have: Int, need: Int)
    }

    let shown: Shown

    init(_ shown: Shown) { self.shown = shown }

    var body: some View {
        switch shown {
        case .loading(let lines):
            ForgeLinesLoading(lines: lines)
        case .failed(let retry):
            VStack(alignment: .leading, spacing: 4) {
                sentence(String(localized: "This could not be read. Pull down to try again."))
                step(String(localized: "Try again"), retry)
            }
        case .empty(let text, let next):
            VStack(alignment: .leading, spacing: 4) {
                sentence(text)
                if let next { step(next.label, next.run) }
            }
        case .tooLittle(let text, let have, let need):
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: String(localized: "\(have) of \(need)")).font(ForgeFont.rowLabel).monospacedDigit()
                        .foregroundStyle(ForgeColor.text)
                    ProgressView(value: Double(min(max(have, 0), need)), total: Double(max(need, 1)))
                        .tint(ForgeColor.accent)
                        .accessibilityHidden(true)
                }
                sentence(text)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func sentence(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ label: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Text(verbatim: label).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
#endif
