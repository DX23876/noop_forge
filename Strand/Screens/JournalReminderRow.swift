import SwiftUI
import StrandDesign

/// The journal reminder's switch and time, the same on the journal page and under Settings › Alerts and reminders.
struct JournalReminderRow: View {
    /// On a Settings card: rows of the shared shape instead of one block.
    var asRows = false
    @State private var isOn = JournalReminder.isEnabled
    @State private var denied = false
    @State private var time = Self.date(minutes: JournalReminder.minutes)
    @AppStorage(JournalMorning.enabledKey) private var morning = false

    var body: some View {
        if asRows {
            rows
        } else {
            block
        }
    }

    @ViewBuilder
    private var rows: some View {
        #if os(iOS)
        SettingsToggleRow(icon: SettingsIcon("sunrise", hue: .orange), title: "Ask about yesterday in the morning",
                          caption: Text("Opens yesterday's journal the first time you look at Forge in the morning."), isOn: $morning)
        #endif
        SettingsToggleRow(icon: SettingsIcon("book.closed.fill"), title: "Journal reminder",
                          caption: denied ? nil : Text("Only on days without a journal entry."), isOn: reminder)
            .onAppear(perform: read)
        if isOn { timePicker }
        if denied { deniedNote }
        NoticeWaitingLine(.journal)
    }

    private var reminder: Binding<Bool> {
        Binding(get: { isOn }, set: { on in
            isOn = on
            Task {
                let outcome = await JournalReminder.setEnabled(on)
                isOn = outcome == .scheduled
                denied = outcome == .denied
            }
        })
    }

    private var timePicker: some View {
        DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
            .font(StrandFont.body)
            .foregroundStyle(StrandPalette.textPrimary)
            .onChangeCompat(of: time) { new in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: new)
                JournalReminder.minutes = (parts.hour ?? 21) * 60 + (parts.minute ?? 0)
                JournalReminder.refresh()
            }
    }

    private var deniedNote: some View {
        Text("Notifications are turned off for NOOP Forge in system settings, so a reminder would never arrive. Nothing was scheduled.")
            .font(StrandFont.caption)
            .foregroundStyle(StrandPalette.statusWarningForeground)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Settings and the journal page both show this switch; whichever opens later reads the stored state.
    private func read() {
        isOn = JournalReminder.isEnabled
        time = Self.date(minutes: JournalReminder.minutes)
    }

    private var block: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            #if os(iOS)
            Toggle(isOn: $morning) {
                Text("Ask about yesterday in the morning")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .toggleStyle(.switch)
            .appleInspiredTint("settings.controls")
            #endif
            Toggle(isOn: reminder) {
                Text("Daily reminder")
                    .font(StrandFont.body)
                    .foregroundStyle(StrandPalette.textPrimary)
            }
            .toggleStyle(.switch)
            .appleInspiredTint("settings.controls")
            if isOn { timePicker }
            if denied {
                deniedNote
            } else {
                Text("Only on days without a journal entry.")
                    .font(StrandFont.caption)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            NoticeWaitingLine(.journal)
        }
        .onAppear(perform: read)
    }

    private static func date(minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: Date()) ?? Date()
    }
}
