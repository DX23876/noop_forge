#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// One dose: the circle ticks it, the word beside it skips it or takes the answer back. An open one of the past looks open, not
/// wrong: nothing here is red.
///
/// Analysis migration required: no.
struct MedicationDoseRow: View {
    let title: String
    let line: String
    let state: MedicationPlan.DoseState
    let busy: Bool
    let answer: (MedicationPlan.Answer?) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { answer(state == .open ? .taken : nil) } label: {
                HStack(spacing: 12) {
                    MedicationMark(state: state).font(ForgeFont.section)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                        Text(verbatim: line).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                }
                .padding(.vertical, 10).frame(minHeight: 48).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(state == .open ? Text("Marks it as taken") : Text("Takes the answer back"))
            Button { answer(state == .open ? .skipped : nil) } label: {
                Text(state == .open ? "Skip" : "Undo").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
                    .padding(.horizontal, 8).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 16).padding(.trailing, 8)
        .disabled(busy)
        .onChange(of: state) { _, new in if new == .taken { StrandHaptic.success.play() } }
    }
}

/// Under doses of which one is late: who knows what to do then, in the core's words. Nothing while none is.
struct MedicationLateLine: View {
    let doses: [MedicationPlan.Dose]

    var body: some View {
        if let words = MedicationText.late(doses, now: Int(Date().timeIntervalSince1970))?.words {
            Text(verbatim: words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Taken, skipped or open, told apart by its shape as well as its colour.
struct MedicationMark: View {
    let state: MedicationPlan.DoseState

    var body: some View {
        switch state {
        case .taken: Image(systemName: "checkmark.circle.fill").foregroundStyle(ForgeColor.accent)
        case .skipped: Image(systemName: "minus.circle").foregroundStyle(ForgeColor.tertiary)
        case .open: Image(systemName: "circle").foregroundStyle(ForgeColor.tertiary)
        }
    }
}
#endif
