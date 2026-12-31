#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore

/// The medication plan: what is to be taken today, the week behind it, and the list itself. A reminder and a tick list, no advice: what
/// it is and is not stands on the page in the core's words. Opens behind the lock (`ForgeSwitchedPage`); the coach never gets any of it
/// and the reminder never says a name.
///
/// Analysis migration required: no.
struct ForgeMedicationPage: View {
    @EnvironmentObject private var repo: Repository
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = MedicationPageModel()
    @AppStorage(MedicationFormat.hideNamesKey) private var hidesNames = false
    @State private var day: String?
    @State private var sheet: MedicationSheet?
    @State private var problem: String?
    @State private var busy = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.medication), tab: .health, refresh: { await read() }) {
            switch model.state {
            case .loading: ForgeStateLine(.loading(lines: 3)).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .failed: ForgeStateLine(.failed { Task { await read() } }).forgeCard(radius: ForgeRadius.card, padding: 16)
            case .ready: if model.medications.isEmpty { empty } else { filled }
            }
        }
        .readsOffers(.medicationJournal)
        // Back from the phone's settings, or on a new day: read again.
        .task(id: scenePhase) { if scenePhase == .active { await read() } }
        .sheet(item: $sheet) { sheet in MedicationSheetView(sheet: sheet, model: model).environmentObject(repo) }
    }

    private func read() async {
        await model.read(repo)
        await model.readJournal(repo)
    }

    @ViewBuilder private var empty: some View {
        ForgePagePhoto(name: "msg_medication_glass")
        Text("Your medicines with their times. Forge reminds you and you tick what you took.")
            .font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        ForgeCardButtons(first: String(localized: "Add a medicine"), onFirst: { sheet = .new })
        journalOffer
        journalLine
        scope
    }

    @ViewBuilder private var filled: some View {
        if model.silent { silentCard }
        NoticeWaitingLine(.medication)
        journalOffer
        week
        doses
        if let problem { Text(verbatim: problem).font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
        ForgeSectionTitle(title: "Your list", action: (label: "Add", run: { sheet = .new }))
        ForgeGroup {
            ForEach(model.medications) { m in
                Button { sheet = .edit(m) } label: { row(m) }.buttonStyle(.plain)
                if m.id != model.medications.last?.id { ForgeRowDivider(inset: 16) }
            }
        }
        journalLine
        ForgeGroup {
            Toggle(isOn: $hidesNames) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Hide names in the plus").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text("What is due stands there without its name. While this page is locked it does not stand there at all.")
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .tint(ForgeColor.accent)
            .padding(.horizontal, 16).padding(.vertical, 10)
        }
        scope
    }

    private var silentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Forge cannot remind you while notifications are off. Ticking works all the same.")
                .font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            ForgeCardButtons(first: String(localized: "Open settings"), onFirst: {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
            })
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// The last seven days, each with its doses as marks. A tap opens the day, so a tick can be made up for.
    private var week: some View {
        HStack(alignment: .top, spacing: 4) { ForEach(model.days) { d in column(d) } }
            .forgeCard(radius: ForgeRadius.card, padding: 8)
    }

    private func column(_ d: MedicationPageModel.Day) -> some View {
        let isShown = d.day == shown?.day
        return Button { withAnimation(.snappy) { day = d.day } } label: {
            VStack(spacing: 6) {
                Text(verbatim: WallClock.weekday(d.day).map(MedicationFormat.short) ?? "").font(ForgeFont.caption)
                    .foregroundStyle(isShown ? ForgeColor.text : ForgeColor.secondary).lineLimit(1).minimumScaleFactor(0.6)
                ForEach(d.doses.prefix(4)) { MedicationMark(state: $0.state).font(ForgeFont.caption) }
                if d.doses.count > 4 { Text(verbatim: ["+", String(d.doses.count - 4)].joined()).font(ForgeFont.axis).foregroundStyle(ForgeColor.secondary) }
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .top)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: ForgeRadius.control, style: .continuous).fill(isShown ? ForgeColor.fill : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: MedicationFormat.dayTitle(d.day, today: model.today?.day)))
        .accessibilityValue(d.doses.isEmpty ? Text("Nothing planned") : Text("\(d.doses.filter { $0.state == .taken }.count) of \(d.doses.count) taken"))
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    private var shown: MedicationPageModel.Day? { model.days.first { $0.day == day } ?? model.today }

    @ViewBuilder private var doses: some View {
        if let shown {
            Text(verbatim: MedicationFormat.dayTitle(shown.day, today: model.today?.day))
                .font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            if shown.doses.isEmpty {
                Text(verbatim: nothing(shown)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            } else {
                ForgeGroup {
                    ForEach(shown.doses) { dose in
                        MedicationDoseRow(title: dose.name, line: MedicationFormat.line(dose), state: dose.state, busy: busy) { answer($0, dose) }
                        if dose.id != shown.doses.last?.id { ForgeRowDivider(inset: 54) }
                    }
                }
                MedicationLateLine(doses: shown.doses)
            }
        }
    }

    /// Nothing on this day; for today also when the next one is, if one is planned in the next two weeks.
    private func nothing(_ day: MedicationPageModel.Day) -> String {
        guard day.day == model.today?.day, let next = model.next, let weekday = WallClock.weekday(next.day) else { return String(localized: "Nothing planned") }
        return String(localized: "Nothing planned today. Next on \(MedicationFormat.long(weekday)), \(MedicationFormat.time(next.minute)).")
    }

    private func row(_ m: Medication) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: m.name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: MedicationFormat.plan(m)).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                if let note = m.note { Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if !m.remind { Image(systemName: "bell.slash").foregroundStyle(ForgeColor.tertiary).accessibilityLabel(Text("No reminder")) }
            Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(minHeight: 48).contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The journal's medicines, offered by itself once; after that the line keeps the way open.
    @ViewBuilder private var journalOffer: some View {
        if !model.found.isEmpty {
            ForgeOfferCard(offer: .medicationJournal, title: MedicationJournalText.title.words,
                           text: model.found.map(\.name).joined(separator: ", ") + "\n" + MedicationJournalText.text.words,
                           yes: MedicationJournalText.take.words, no: MedicationJournalText.no.words, onYes: { sheet = .takeOver })
        }
    }

    @ViewBuilder private var journalLine: some View {
        if !model.found.isEmpty {
            Button { sheet = .takeOver } label: {
                ForgeRow(systemImage: "book.closed", tint: ForgeColor.secondary, title: String(localized: "Medicines from your journal"),
                         subtitle: model.found.map(\.name).joined(separator: ", "), compact: true, plainMark: true)
            }
            .buttonStyle(.plain)
            .forgeCard(radius: ForgeRadius.card, padding: 0)
        }
    }

    private var scope: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(verbatim: MedicationText.scope.words)
            Text("Your coach never sees this page. A backup holds it, an export only if you say so.")
        }
        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
    }

    private func answer(_ word: MedicationPlan.Answer?, _ dose: MedicationPlan.Dose) {
        busy = true
        Task {
            problem = await model.answer(word, [dose], repo).text
            busy = false
        }
    }
}
#endif
