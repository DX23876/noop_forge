#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// The quick counter as the app shows it: its page, the card in the plus sheet and the widget read the same board.
@MainActor
final class RepCounterModel: ObservableObject {
    static let shared = RepCounterModel()
    @Published private(set) var page: RepCounterPage?
    @Published private(set) var failed = false
    private var now: Int { Int(Date().timeIntervalSince1970) }

    func load(repo: Repository) async {
        #if DEBUG
        let today = Repository.logicalDayKey(Date())
        if let demo = RecordDemoStates.counter(PlanDemoStates.argument("--demo-counter"), today: today, now: now) { page = RepCounterPage.make(demo); return }
        #endif
        guard let store = await repo.storeHandle() else { return }
        let next = RepCounterPage.make(await RepCounterBook.board(store, now: now, timeZone: .current))
        if next != page { withAnimation(.snappy) { page = next } }
    }

    /// The board as it was just read for the widget: a page left open over midnight starts the new day with it.
    func take(_ next: RepCounterPage) {
        guard page != nil, next != page, PlanDemoStates.argument("--demo-counter") == nil else { return }
        page = next
    }

    func tap(_ row: RepCounterPage.Row, repo: Repository) {
        guard let move = RepMove(rawValue: row.id) else { return }
        change(repo) { _ = try await RepCounterBook.log(move, reps: row.amount, token: UUID().uuidString, store: $0, now: self.now, timeZone: .current) }
    }

    func undo(_ id: String, repo: Repository) { change(repo) { _ = try await $0.deleteQuickSet(id: id) } }

    func set(_ row: RepCounterPage.Row, amount: Int? = nil, target: Int? = nil, first: Bool = false, repo: Repository) {
        guard let move = RepMove(rawValue: row.id) else { return }
        change(repo) { try await RepCounterBook.change(move: move, amount: amount, target: target, first: first, store: $0, now: self.now) }
    }

    private func change(_ repo: Repository, _ write: @escaping (WhoopStore) async throws -> Void) {
        Task {
            guard let store = await repo.storeHandle() else { failed = true; return }
            do { try await write(store); failed = false } catch { failed = true }
            await load(repo: repo)
            await RepCounterWidgetBridge.refresh(repo: repo)
        }
    }
}

struct ForgeRepCounterPage: View {
    @ObservedObject private var model = RepCounterModel.shared
    @WatchedRepository(.data(.strength)) private var repo: Repository
    @State private var editing: String?

    var body: some View {
        ForgePlainPage(title: AppPages.title(.repCounter), tab: .training, refresh: { await model.load(repo: repo) }) {
            if let page = model.page, let first = page.rows.first {
                ForEach(RepCounterPageBlock.allCases, id: \.self) { block($0, page, first) }
            } else {
                ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: "\(repo.reloadKey(.strength))") { await model.load(repo: repo) }
    }

    /// The page's blocks stand in the core for both phones (`RepCounterPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: RepCounterPageBlock, _ page: RepCounterPage, _ first: RepCounterPage.Row) -> some View {
        switch block {
        case .first:
            RepCounterHero(row: first, editing: editing == first.id, model: model) { toggle(first.id) }
        case .undo:
            // Its place stays when there is nothing to undo, so the rows below never move between two taps.
            RepCounterUndo(page: page, model: model).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        case .others:
            ForgeGroup {
                ForEach(Array(page.rows.dropFirst().enumerated()), id: \.element.id) { n, row in
                    if n > 0 { ForgeRowDivider(inset: 16) }
                    RepCounterRow(row: row, editing: editing == row.id, model: model) { toggle(row.id) }
                }
            }
        case .note:
            Text(verbatim: RepCounterText.note.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func toggle(_ id: String) { withAnimation(.snappy) { editing = editing == id ? nil : id } }
}

/// The movement that stands first: the day's count large, the last seven days, and one large button.
private struct RepCounterHero: View {
    let row: RepCounterPage.Row
    let editing: Bool
    @ObservedObject var model: RepCounterModel
    let onEdit: () -> Void
    @WatchedRepository() private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: row.name).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(verbatim: "\(row.total)").font(ForgeFont.figure(64)).foregroundStyle(ForgeColor.text).contentTransition(.numericText(value: Double(row.total)))
                            .lineLimit(1).minimumScaleFactor(0.5)
                        if let target = row.target { Text(verbatim: "/ \(target)").font(ForgeFont.roundedText(.title3, .medium)).foregroundStyle(ForgeColor.secondary) }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: row.line))
                }
                Spacer(minLength: 0)
                RepCounterEditButton(row: row, open: editing, action: onEdit)
            }
            if let share = row.share { StudioMeterBar(value: share, tint: row.met ? ForgeColor.good : ForgeColor.trainingAccent, height: 10) }
            if !row.notes.isEmpty {
                Text(verbatim: row.notes.joined(separator: " · ")).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            }
            // Always there: when it appeared with the first tap, the button moved away from under the thumb.
            RepCounterWeek(week: row.week, target: row.target)
            Button { StrandHaptic.commit.play(); model.tap(row, repo: repo) } label: {
                Text(verbatim: "+" + String(row.amount)).font(ForgeFont.roundedText(.title2, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
                    .frame(maxWidth: .infinity, minHeight: 60).background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
            }
            .buttonStyle(StudioPressStyle()).accessibilityLabel(Text(verbatim: row.spoken))
            if editing { RepCounterSettingsRows(row: row, first: true, model: model) }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}

/// Seven bars, today last; a line where the target is.
private struct RepCounterWeek: View {
    let week: [Int]
    let target: Int?

    var body: some View {
        let top = Double(max(week.max() ?? 1, target ?? 1, 1))
        ZStack(alignment: .bottom) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(week.enumerated()), id: \.offset) { n, reps in
                    RoundedRectangle(cornerRadius: ForgeRadius.xs, style: .continuous)
                        .fill(n == week.count - 1 ? ForgeColor.trainingAccent : ForgeColor.trainingAccent.opacity(0.45))
                        .frame(height: max(3, 56 * Double(reps) / top)).frame(maxWidth: .infinity)
                }
            }
            if let target {
                Rectangle().fill(ForgeColor.secondary.opacity(0.6)).frame(height: 1).padding(.bottom, 56 * Double(target) / top)
            }
        }
        .frame(height: 57, alignment: .bottom)
        .accessibilityHidden(true)
    }
}

private struct RepCounterRow: View {
    let row: RepCounterPage.Row
    let editing: Bool
    @ObservedObject var model: RepCounterModel
    let onEdit: () -> Void
    @WatchedRepository() private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: row.name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Text(verbatim: ([row.line] + row.notes).joined(separator: " · ")).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                RepCounterEditButton(row: row, open: editing, action: onEdit)
                RepCounterTap(row: row) { model.tap(row, repo: repo) }
            }
            if editing { RepCounterSettingsRows(row: row, first: false, model: model) }
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 8)
    }
}

private struct RepCounterTap: View {
    let row: RepCounterPage.Row
    let action: () -> Void

    var body: some View {
        Button { StrandHaptic.light.play(); action() } label: {
            Text(verbatim: "+" + String(row.amount)).font(ForgeFont.roundedText(.body, .bold)).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                .padding(.horizontal, 12).frame(minWidth: 60, minHeight: 44).background(Capsule().fill(ForgeColor.fill)).contentShape(Capsule())
        }
        .buttonStyle(StudioPressStyle()).accessibilityLabel(Text(verbatim: row.spoken))
    }
}

private struct RepCounterEditButton: View {
    let row: RepCounterPage.Row
    let open: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "slider.horizontal.3").font(ForgeFont.text(.body, .medium)).foregroundStyle(open ? ForgeColor.trainingAccent : ForgeColor.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [row.name, RepCounterText.target.words].joined(separator: ": ")))
        .accessibilityValue(open ? Text("Expanded") : Text("Collapsed"))
    }
}

/// How much a tap adds, the day's target, and whether this movement stands first.
private struct RepCounterSettingsRows: View {
    let row: RepCounterPage.Row
    let first: Bool
    @ObservedObject var model: RepCounterModel
    @WatchedRepository() private var repo: Repository

    var body: some View {
        VStack(spacing: 0) {
            line(RepCounterText.perTap.words) {
                Picker(RepCounterText.perTap.words, selection: Binding(get: { row.amount }, set: { model.set(row, amount: $0, repo: repo) })) {
                    ForEach(options(RepCounterPage.amounts, row.amount), id: \.self) { Text(verbatim: "\($0)").tag($0) }
                }
            }
            line(RepCounterText.target.words) {
                Picker(RepCounterText.target.words, selection: Binding(get: { row.target ?? 0 }, set: { model.set(row, target: $0, repo: repo) })) {
                    ForEach(options(RepCounterPage.targets, row.target ?? 0), id: \.self) { n in
                        Text(verbatim: n == 0 ? RepCounterText.noTarget.words : "\(n)").tag(n)
                    }
                }
            }
            if !first {
                Button { model.set(row, first: true, repo: repo) } label: {
                    Text(verbatim: RepCounterText.first.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func line<C: View>(_ title: String, @ViewBuilder _ picker: () -> C) -> some View {
        HStack {
            Text(verbatim: title).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
            Spacer(minLength: 8)
            picker().labelsHidden().pickerStyle(.menu).tint(ForgeColor.text)
        }
        .frame(minHeight: 44)
    }

    /// A value from elsewhere stays selectable.
    private func options(_ all: [Int], _ now: Int) -> [Int] { all.contains(now) ? all : (all + [now]).sorted() }
}

private struct RepCounterUndo: View {
    let page: RepCounterPage
    @ObservedObject var model: RepCounterModel
    @WatchedRepository() private var repo: Repository

    var body: some View {
        ZStack(alignment: .leading) { line }
    }

    @ViewBuilder private var line: some View {
        if model.failed {
            Text("Not saved. Try again.").font(ForgeFont.caption).foregroundStyle(StrandPalette.statusWarningForeground)
        } else if let undo = page.undo {
            Button { model.undo(undo.id, repo: repo) } label: {
                Label { Text(verbatim: undo.text) } icon: { Image(systemName: "arrow.uturn.backward") }
                    .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// In the plus sheet, for somebody who counts: the movements in use, each one tap, and the undo.
struct ForgeRepCounterCard: View {
    @ObservedObject private var model = RepCounterModel.shared
    @WatchedRepository(.data(.strength)) private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let page = model.page {
                ForEach(page.rows.filter(\.used).prefix(3)) { row in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: row.name).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            Text(verbatim: row.line).font(ForgeFont.caption).monospacedDigit().foregroundStyle(ForgeColor.secondary)
                        }
                        .accessibilityElement(children: .combine)
                        Spacer(minLength: 8)
                        RepCounterTap(row: row) { model.tap(row, repo: repo) }
                    }
                    .frame(minHeight: 48)
                }
                RepCounterUndo(page: page, model: model)
            } else {
                ForgeLinesLoading(lines: 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 12)
        .task(id: "\(repo.reloadKey(.strength))") { await model.load(repo: repo) }
    }
}
#endif
