#if os(iOS)
import SwiftUI
import StrandCore

/// The doses due now, to tick right in the plus. Draws nothing while the medication plan is off (`ExtraSwitches`), while its page is
/// locked and not opened, or while nothing is due. With the names hidden (the switch on the medication page) every time of day is one
/// row that says how many.
///
/// Analysis migration required: no.
struct DueDoses: View {
    @ObservedObject private var lock = PrivateLock.shared
    private let switches = ExtraSwitches()

    var body: some View {
        // Shown to nobody who could not open the page.
        if PageReady.medication, switches.medication, lock.isOpen(.medication) {
            if lock.locked.contains(.medication) {
                // Counts as a private page while it is on screen: the app switcher shows the cover.
                DueDoseRows().onAppear { PrivateLock.shared.showed() }.onDisappear { PrivateLock.shared.hid() }
            } else {
                DueDoseRows()
            }
        }
    }
}

private struct DueDoseRows: View {
    @EnvironmentObject private var repo: Repository
    @AppStorage(MedicationFormat.hideNamesKey) private var hidesNames = false
    @StateObject private var model = MedicationPageModel()
    /// What was due as the plus opened stays with its tick until it closes, so a wrong tap can be taken back.
    @State private var asked: Set<String> = []
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        let doses = (model.today?.doses ?? []).filter { $0.isDue || asked.contains($0.id) }
        VStack(alignment: .leading, spacing: 6) {
            if !doses.isEmpty {
                Text("To take now").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                ForgeGroup {
                    if hidesNames {
                        let minutes = Set(doses.map(\.minute)).sorted()
                        ForEach(minutes, id: \.self) { minute in
                            together(doses.filter { $0.minute == minute }, minute)
                            if minute != minutes.last { ForgeRowDivider(inset: 54) }
                        }
                    } else {
                        ForEach(doses) { dose in
                            row([dose], title: dose.name, line: MedicationFormat.line(dose), state: dose.state)
                            if dose.id != doses.last?.id { ForgeRowDivider(inset: 54) }
                        }
                    }
                }
                MedicationLateLine(doses: doses)
                if let problem { Text(verbatim: problem).font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
            }
        }
        .task {
            await model.read(repo)
            asked = Set((model.today?.doses ?? []).filter(\.isDue).map(\.id))
        }
    }

    private func together(_ doses: [MedicationPlan.Dose], _ minute: Int) -> some View {
        let open = doses.filter { $0.state == .open }
        return row(open.isEmpty ? doses : open, title: String(localized: "\(doses.count) to take"), line: MedicationFormat.time(minute),
                   state: open.isEmpty ? doses[0].state : .open)
    }

    private func row(_ doses: [MedicationPlan.Dose], title: String, line: String, state: MedicationPlan.DoseState) -> some View {
        MedicationDoseRow(title: title, line: line, state: state, busy: busy) { word in
            busy = true
            Task {
                problem = await model.answer(word, doses, repo).text
                busy = false
            }
        }
    }
}
#endif
