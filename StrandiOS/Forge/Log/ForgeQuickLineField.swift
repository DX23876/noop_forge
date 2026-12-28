#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign

/// "Type anything" on top of the plus (round B): one line, one card for each thing read from it, each with its own yes. Nothing
/// is stored by typing. What was not understood is said in the wearer's own words, and goes to the coach only on a tap.
///
/// Analysis migration required: no. Presentation only.
struct ForgeQuickLineField: View {
    /// The coach is on, so it can be asked about what was not understood.
    let coachOn: Bool
    let onPick: (ForgeLogChoice) -> Void
    /// The moment for what says no time itself; nil is now.
    var at: Date?
    /// One tap for the most common things, logged at `at`.
    var shortcuts: [Shortcut] = []
    @EnvironmentObject private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @EnvironmentObject private var coach: AICoachEngine
    @StateObject private var model = ForgeQuickLineModel()
    @ObservedObject private var lock = PrivateLock.shared
    @State private var text = ""
    @State private var medicines = false
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            field
            if !shortcuts.isEmpty { FlowRows(spacing: 8) { ForEach(shortcuts) { shortcut in
                ForgeChip(title: shortcut.title, systemImage: shortcut.symbol) { log(shortcut) }
            } } }
            if model.reading { ForgeStateLine(.loading(lines: 2)) }
            ForEach(model.entries) { entry in
                if case .stored(let undo) = entry.phase { stored(entry, undo) } else { card(entry) }
            }
            if !model.leftover.isEmpty { notUnderstood }
            if model.nothing { Text(verbatim: model.words.nothing).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
        }
        .sheet(isPresented: $medicines) {
            NavigationStack { ForgeSwitchedPage(area: .medication) { ForgeMedicationPage() } }
        }
        #if DEBUG
        .task { await demo() }
        #endif
    }

    private var field: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.and.pencil").foregroundStyle(ForgeColor.secondary).accessibilityHidden(true)
            TextField("", text: $text, prompt: Text(verbatim: model.words.ask).foregroundColor(ForgeColor.secondary))
                .accessibilityLabel(Text(verbatim: model.words.ask))
                .foregroundStyle(ForgeColor.text)
                .focused($focused)
                .submitLabel(.done)
                .onSubmit(read)
            if !text.isEmpty {
                Button { text = ""; model.clear() } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(ForgeColor.secondary).tapArea(12) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: model.words.clear))
                Button(action: read) {
                    Text(verbatim: model.words.read).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
            }
        }
        .font(ForgeFont.text(.body))
        .padding(.horizontal, 12)
        .frame(minHeight: 48)
        .background(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous).fill(ForgeColor.card))
    }

    private func read() {
        focused = false
        Task { await model.read(text, repo: repo, at: at) }
    }

    /// What a tap logs at once, written the way the reader understands it in English.
    struct Shortcut: Identifiable {
        let title: String, symbol: String, line: String
        var id: String { line }
    }

    /// Reads the shortcut's words like typed ones and says yes for the wearer; its undo stands under it.
    private func log(_ shortcut: Shortcut) {
        focused = false
        guard !model.reading else { return }
        Task {
            await model.read(shortcut.line, repo: repo, at: at, language: "en")
            for entry in model.entries where entry.card.ready {
                if case .open = entry.phase { await model.save(entry.id, repo: repo, profile: profile) }
            }
        }
    }

    @ViewBuilder private func card(_ entry: ForgeQuickLineModel.Entry) -> some View {
        let words = model.words
        if let area = entry.card.area.flatMap(PrivateArea.init(rawValue:)), !lock.isOpen(area) {
            ForgeReadCard(title: words.privateEntry, value: "•••", yes: words.openPrivate, no: words.leaveOut,
                          onYes: { Task { if await lock.open(area) == .noCode { lock.openUnchecked(area) } } }, onNo: { model.leaveOut(entry.id) })
        } else if let refusal = entry.card.refusal {
            let page = entry.card.opens.flatMap { words.pages[$0] }
            ForgeReadCard(title: entry.card.title, value: entry.card.value, from: entry.card.from, refusal: refusal, yes: page ?? words.leaveOut,
                          no: page == nil ? nil : words.leaveOut,
                          onYes: { if page == nil { model.leaveOut(entry.id) } else { open(entry.card.opens) } }, onNo: { model.leaveOut(entry.id) })
        } else {
            ForgeQuickLineCard(entry: entry, words: words, fill: { model.fill(entry.id, field: $0, value: $1) },
                               log: { Task { await model.save(entry.id, repo: repo, profile: profile) } }, leaveOut: { model.leaveOut(entry.id) },
                               open: { open(entry.card.opens) })
        }
    }

    private func open(_ page: String?) {
        switch page {
        case "medication": medicines = true
        case "sleep": onPick(.entry(.sleep))
        case "food": onPick(.entry(.food))
        default: break
        }
    }

    private func stored(_ entry: ForgeQuickLineModel.Entry, _ undo: ForgeQuickLineModel.Undo?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive).accessibilityHidden(true)
                Text(verbatim: undo == nil ? model.words.already : [model.words.logged, entry.card.title, entry.card.value].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                if undo != nil {
                    Button { Task { await model.undo(entry.id, repo: repo, profile: profile) } } label: {
                        Text(verbatim: model.words.undo).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if let refusal = entry.refusal { Text(verbatim: refusal).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
        }
        .accessibilityElement(children: .contain)
    }

    private var notUnderstood: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: model.words.notUnderstood).font(ForgeFont.overDate).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: model.leftover.joined(separator: ", ")).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            if coachOn {
                Button {
                    // Only these words, and only on this tap.
                    coach.pendingPrompt = model.leftover.joined(separator: ", ")
                    onPick(.coachWrite)
                } label: {
                    Text(verbatim: model.words.askCoach).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    #if DEBUG
    /// `--demo-line "two beers and headache"` types the line for the photo tools, which have no keyboard.
    private func demo() async {
        let args = CommandLine.arguments
        guard text.isEmpty, let index = args.firstIndex(of: "--demo-line"), args.indices.contains(index + 1) else { return }
        text = args[index + 1]
        await model.read(text, repo: repo)
    }
    #endif
}

/// One card that can be logged: what it is, what is still asked, and when it was.
private struct ForgeQuickLineCard: View {
    let entry: ForgeQuickLineModel.Entry
    let words: QuickLineSheet.Words
    let fill: (String, String) -> Bool
    let log: () -> Void
    let leaveOut: () -> Void
    let open: () -> Void
    @State private var typed = ""

    private var busy: Bool { if case .busy = entry.phase { true } else { false } }
    private var failed: Bool { if case .failed = entry.phase { true } else { false } }

    var body: some View {
        let card = entry.card
        ForgeReadCard(title: card.title, value: card.value, from: card.from.isEmpty ? nil : card.from, doubt: card.doubt,
                      refusal: failed ? words.failed : entry.refusal, yes: words.log, no: words.leaveOut,
                      enabled: !busy && (card.question?.number ?? true), onYes: yes, onNo: leaveOut) {
            VStack(alignment: .leading, spacing: 10) {
                if let question = card.question { ask(question) }
                if !card.others.isEmpty { others(card.others) }
                if card.at != nil { when } else if card.day != LogicalDay.key(Date()) { dayLine(card.day) }
            }
        }
    }

    /// With an open question the yes takes what was typed first, so it stays one tap.
    private func yes() {
        guard let question = entry.card.question else { return log() }
        if fill(question.field, typed) { typed = ""; log() }
    }

    private func ask(_ question: QuickLineSheet.Question) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: question.text).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            if !question.options.isEmpty {
                ForgeFlowLayout(spacing: 8) {
                    ForEach(question.options) { option in ForgeChoiceChip(title: option.title, isOn: false) { _ = fill(question.field, option.id) } }
                }
            }
            if question.number {
                HStack(spacing: 6) {
                    TextField("0", text: $typed).keyboardType(.decimalPad).monospacedDigit().foregroundStyle(ForgeColor.text)
                        .accessibilityLabel(Text(verbatim: question.text))
                    if let unit = question.unit { Text(verbatim: unit).foregroundStyle(ForgeColor.secondary) }
                }
                .font(ForgeFont.text(.body))
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
            }
            if let page = entry.card.opens.flatMap({ words.pages[$0] }) {
                Button(action: open) { Text(verbatim: page).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minHeight: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func others(_ options: [QuickLineSheet.Option]) -> some View {
        Menu {
            ForEach(options) { option in Button(option.title) { _ = fill("other", option.id) } }
        } label: {
            HStack(spacing: 4) {
                Text(verbatim: words.other).font(ForgeFont.rowLabel)
                Image(systemName: "chevron.up.chevron.down").font(ForgeFont.caption).accessibilityHidden(true)
            }
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .tint(ForgeColor.accent)
    }

    private var when: some View {
        DatePicker(selection: Binding(get: { Date(timeIntervalSince1970: TimeInterval(entry.card.at ?? 0)) },
                                      set: { _ = fill(QuickLineSheet.timeField, String(Int($0.timeIntervalSince1970))) }), in: ...Date()) {
            Text(verbatim: words.when).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
        }
        .tint(ForgeColor.accent)
    }

    private func dayLine(_ key: String) -> some View {
        HStack {
            Text(verbatim: words.when).foregroundStyle(ForgeColor.secondary)
            Spacer(minLength: 8)
            Text(verbatim: StoreReader.localDay(fromKey: key)?.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(AppLanguage.activeLocale)) ?? key)
                .foregroundStyle(ForgeColor.text)
        }
        .font(ForgeFont.rowLabel)
        .accessibilityElement(children: .combine)
    }
}
#endif
