#if os(iOS)
import SwiftUI
import StrandDesign

/// "What follows from this": what a change would do, before it is done. Lines with what is there now and what would be,
/// warnings that are told and never forbid, the button that does it, and the way back once it is done.
///
/// Analysis migration required: no.
struct ForgeFollows: View {
    struct Line: Identifiable {
        let label: String
        let before: String?
        let after: String
        var id: String { label + after }
    }

    var title = String(localized: "What follows from this")
    let lines: [Line]
    /// Said when there are no lines at all ("Nothing else changes."), so that silence is not read as "unknown".
    let nothing: String
    var warnings: [String] = []
    let act: String
    /// Set once it is done: the way back stands in place of the button.
    var undo: (() -> Void)?
    var refusal: String?
    var busy = false
    var tint: Color = ForgeColor.accent
    var onAct: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: title).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if lines.isEmpty { quiet(nothing) }
            ForEach(lines) { line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: line.label).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    if let before = line.before {
                        // Under each other at large text; the arrow is for the eye, the voice hears "from" and "to".
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) { change(before, line.after) }
                            VStack(alignment: .leading, spacing: 2) { change(before, line.after) }
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("From \(before) to \(line.after)"))
                    } else {
                        Text(verbatim: line.after).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            ForEach(warnings, id: \.self) { warning in
                Label { Text(verbatim: warning) } icon: { Image(systemName: "exclamationmark.triangle") }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let refusal { quiet(refusal) }
            if let undo {
                HStack(spacing: 12) {
                    Label("Done", systemImage: "checkmark").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    Button("Undo", action: undo).font(ForgeFont.rowLabel).foregroundStyle(tint.legibleText)
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
                }
            } else {
                ForgeCardButtons(first: act, tint: tint, busy: busy, onFirst: onAct)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    @ViewBuilder private func change(_ before: String, _ after: String) -> some View {
        Text(verbatim: before).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
        Image(systemName: "arrow.right").font(ForgeFont.micro).foregroundStyle(ForgeColor.tertiary)
        Text(verbatim: after).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
    }

    private func quiet(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }
}
#endif
