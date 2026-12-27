import SwiftUI
import StrandCore
import StrandDesign

/// The question before the reminder of the fertile days, and the answer taken back. Both places with the switch (the cycle page and
/// Alerts and reminders) hold one of these; whether anything is planned is `FertileReminder.replan`'s to ask the core each time.
///
/// Analysis migration required: no.
@MainActor
final class FertileReminderConsentModel: ObservableObject {
    /// Nil until it was read.
    @Published private(set) var confirmed: Bool?
    @Published var asks = false
    @Published private(set) var failed = false

    /// Whether there is a line to draw under the switch.
    func says(_ enabled: Bool) -> Bool { failed || (enabled && confirmed != nil) }

    func read() async { confirmed = await FertileReminder.confirmed() }

    /// The switch. On, it waits for the answer.
    func turn(_ on: Bool, done: @escaping @MainActor (FertileReminder.Outcome) -> Void) {
        if on, confirmed != true { asks = true } else { FertileReminder.setEnabled(on, completion: done) }
    }

    func answer(_ yes: Bool, done: @escaping @MainActor (FertileReminder.Outcome) -> Void) {
        Task {
            failed = await !FertileReminder.confirm(yes)
            guard !failed else { return }
            confirmed = yes
            // Without the answer there is no reminder, so taking it back turns the switch off with it.
            FertileReminder.setEnabled(yes, completion: done)
        }
    }
}

/// Under the switch: the open question for somebody who had the reminder before it was asked, or what was answered and the way back.
struct FertileReminderConsentRow: View {
    @ObservedObject var model: FertileReminderConsentModel
    let enabled: Bool
    let done: @MainActor (FertileReminder.Outcome) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if enabled, model.confirmed == false {
                Text(verbatim: CycleForecastText.confirmTitle.words).font(StrandFont.subhead).foregroundStyle(StrandPalette.textPrimary)
                Text(verbatim: CycleForecastText.confirmBody.words)
                Text("Until you confirm this, no reminder comes.")
                button(CycleForecastText.confirmButton.words) { model.answer(true, done: done) }
            } else if enabled, model.confirmed == true {
                Text("You confirmed that you do not use this for contraception.")
                button(String(localized: "Take it back")) { model.answer(false, done: done) }
            }
            if model.failed { Text("This could not be saved. Your entry is still here, try again.").foregroundStyle(StrandPalette.textPrimary) }
        }
        .font(StrandFont.footnote).foregroundStyle(StrandPalette.textSecondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func button(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Text(verbatim: title).font(StrandFont.subhead).foregroundStyle(StrandPalette.accent).frame(minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }
}

extension View {
    /// The question itself, on the switch: it reads what was answered and asks as the switch is turned on.
    func fertileReminderQuestion(_ model: FertileReminderConsentModel, done: @escaping @MainActor (FertileReminder.Outcome) -> Void) -> some View {
        modifier(FertileReminderQuestion(model: model, done: done))
    }
}

private struct FertileReminderQuestion: ViewModifier {
    @ObservedObject var model: FertileReminderConsentModel
    let done: @MainActor (FertileReminder.Outcome) -> Void

    func body(content: Content) -> some View {
        content
            .task { await model.read() }
            .alert(Text(verbatim: CycleForecastText.confirmTitle.words), isPresented: $model.asks) {
                Button(CycleForecastText.confirmButton.words) { model.answer(true, done: done) }
                Button("Cancel", role: .cancel) {}
            } message: { Text(verbatim: CycleForecastText.confirmBody.words) }
    }
}
