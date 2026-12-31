#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// The movement check: the last one beside the wearer's own earlier values, what fits it, and the start of the next.
///
/// Analysis migration required: no.
struct ForgeMovementCheckPage: View {
    @FollowsSettings(UnitPrefs.systemKey) private var followed
    @WatchedRepository() private var repo: Repository
    @State private var page: MovementShown.CheckPage?
    @State private var failed = false
    @State private var testing = false
    @State private var confirmsDelete = false
    @State private var notDeleted = false

    var body: some View {
        ForgePlainPage(title: AppPages.title(.movementCheck), tab: .training) {
            if let page {
                content(page)
            } else if failed {
                ForgeStateLine(.failed(retry: { Task { await load() } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: UnitPrefs.bodySystem) { await load() }
        .fullScreenCover(isPresented: $testing, onDismiss: { Task { await load() } }) {
            if let page { MovementCheckRun(page: page) }
        }
        .confirmationDialog("Delete", isPresented: $confirmsDelete) {
            Button("Delete", role: .destructive) { delete() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func load() async {
        guard let book = await MovementReading.book(repo) else { failed = true; return }
        let today = MovementReading.today, person = MovementShown.person(), system = UnitPrefs.bodySystem
        let read = await Task.detached(priority: .userInitiated) {
            MovementShown.checkPage(book, today: today, person: person, system: system)
        }.value
        guard !Task.isCancelled else { return }
        failed = false
        page = read
    }

    private func delete() {
        guard let day = page?.lastDay else { return }
        Task {
            guard let store = await repo.storeHandle() else { notDeleted = true; return }
            do { try await MovementBook.delete(day: day, store: store); notDeleted = false } catch { notDeleted = true }
            await load()
        }
    }

    private func content(_ p: MovementShown.CheckPage) -> some View {
        ForEach(MovementCheckPageBlock.allCases, id: \.self) { block($0, p) }
    }

    /// The page's blocks stand in the core for both phones (`MovementCheckPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: MovementCheckPageBlock, _ p: MovementShown.CheckPage) -> some View {
        switch block {
        case .start:
            VStack(alignment: .leading, spacing: 0) {
                if let first = p.tests.first { GoalHeroImage(name: first.photo).frame(height: 200) }
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: p.due ?? p.intro).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                    Text(verbatim: p.care).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    MovementBigButton(title: p.start) { testing = true }.padding(.top, 4)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
            }
            .forgeCard(radius: ForgeRadius.card, padding: 0)
        case .suggestion:
            if let fits = p.suggestion {
                VStack(alignment: .leading, spacing: 8) {
                    heading(p.suggestionTitle)
                    NavigationLink(value: ForgeRoute.programme(fits.id)) { MovementTile(card: fits, height: 148) }.buttonStyle(StudioPressStyle())
                }
            }
        case .last:
            if let last = p.last {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        heading(last)
                        Spacer(minLength: 8)
                        Button { confirmsDelete = true } label: {
                            Image(systemName: "trash").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
                                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityLabel(Text("Delete"))
                    }
                    ForgeGroup {
                        ForEach(Array(p.rows.enumerated()), id: \.element.id) { index, row in
                            if index > 0 { ForgeRowDivider(inset: 16) }
                            result(row)
                        }
                    }
                    if notDeleted { Text("This could not be saved. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
                }
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func result(_ row: MovementShown.TestRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: row.title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
            ForEach(Array(row.values.enumerated()), id: \.offset) { _, v in
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        if let side = v.side { Text(verbatim: side).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                        Spacer(minLength: 8)
                        Text(verbatim: v.text).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).multilineTextAlignment(.trailing)
                    }
                    if let change = v.change { Text(verbatim: change).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                }
            }
            if let note = row.note { Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The training colour's big button.
struct MovementBigButton: View {
    let title: String
    var isBusy = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isBusy { ProgressView().tint(ForgeColor.onTrainingAccent) }
                Text(verbatim: title)
            }
            .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
        }
        .buttonStyle(StudioPressStyle())
        .disabled(isBusy)
    }
}

/// The four tests, one after the other. Nothing is written before the last one, and a test can be left out.
private struct MovementCheckRun: View {
    let page: MovementShown.CheckPage
    @FollowsSettings(UnitPrefs.systemKey) private var followed
    @WatchedRepository() private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var place = 0
    @State private var answers: [String: Answer] = [:]
    @State private var saving = false
    @State private var notSaved = false

    private struct Answer: Equatable {
        var left: Double?, right: Double?
        var hurt = false
    }

    private var test: MovementShown.Test { page.tests[min(place, page.tests.count - 1)] }
    private var isLast: Bool { place >= page.tests.count - 1 }
    private var answer: Answer { answers[test.id] ?? Answer() }
    private var isAnswered: Bool { answer.hurt || (answer.left != nil && (!test.perSide || answer.right != nil)) }
    private var results: [MovementResult] {
        page.tests.compactMap { t -> MovementResult? in
            guard let kind = MovementTest(rawValue: t.id), let a = answers[t.id] else { return nil }
            let result = MovementResult(test: kind, left: a.left, right: a.right, hurt: a.hurt)
            return result.isComplete ? result : nil
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    GoalHeroImage(name: test.photo).frame(height: 240)
                        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
                    Text(verbatim: test.title).font(ForgeFont.roundedText(.title, .bold)).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    ForEach(Array(test.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: "\(index + 1)").font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.secondary).frame(minWidth: 20, alignment: .leading)
                            Text(verbatim: step).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    questions
                    ForgeChoiceChip(title: page.hurts, isOn: answer.hurt, tint: ForgeColor.trainingAccent) { change { $0.hurt.toggle() } }
                    if answer.hurt { Text(verbatim: page.hurtLine).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
                    if notSaved { Text("This could not be saved. Please try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(place)
            .safeAreaInset(edge: .bottom) {
                MovementBigButton(title: buttonTitle, isBusy: saving) { next() }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(.ultraThinMaterial)
            }
            .forgeScreenBackground()
            .navigationTitle(Text(verbatim: "\(place + 1) / \(page.tests.count)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if place > 0 {
                    ToolbarItem(placement: .primaryAction) { Button("Back") { place -= 1 }.disabled(saving) }
                }
            }
        }
        .interactiveDismissDisabled(!results.isEmpty)
    }

    private var buttonTitle: String {
        if isLast { return results.isEmpty ? String(localized: "Close") : String(localized: "Save") }
        return isAnswered ? String(localized: "Next") : String(localized: "Skip")
    }

    @ViewBuilder private var questions: some View {
        if !answer.hurt {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: test.question).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                side(test.perSide ? page.left : nil, value: answer.left, start: test.starts.first ?? 10) { v in change { $0.left = v } }
                if test.perSide {
                    side(page.right, value: answer.right, start: test.starts.last ?? 10) { v in change { $0.right = v } }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
    }

    @ViewBuilder private func side(_ name: String?, value: Double?, start: Double, set: @escaping (Double) -> Void) -> some View {
        if test.levels.isEmpty {
            // The first tap takes the starting value, the ones after it move it; holding runs on.
            Stepper {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    if let name { Text(verbatim: name).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
                    Text(verbatim: value.map { UnitFormatter.lengthText($0, system: UnitPrefs.bodySystem) } ?? "?")
                        .font(ForgeFont.section.monospacedDigit()).foregroundStyle(value == nil ? ForgeColor.secondary : ForgeColor.text)
                }
            } onIncrement: {
                set(value.map { min(test.highest, $0 + page.step) } ?? start)
            } onDecrement: {
                set(value.map { max(test.lowest, $0 - page.step) } ?? start)
            }
            .accessibilityLabel(Text(verbatim: [test.question, name].compactMap { $0 }.joined(separator: " ")))
            .accessibilityValue(Text(verbatim: value.map { UnitFormatter.lengthText($0, system: UnitPrefs.bodySystem) } ?? ""))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                if let name { Text(verbatim: name).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
                ForgeFlowLayout(spacing: 8) {
                    ForEach(Array(test.levels.enumerated()), id: \.offset) { index, level in
                        ForgeChoiceChip(title: level, isOn: value == Double(index + 1), tint: ForgeColor.trainingAccent) { set(Double(index + 1)) }
                    }
                }
            }
            .accessibilityElement(children: .contain)
        }
    }

    private func change(_ edit: (inout Answer) -> Void) {
        var a = answer
        edit(&a)
        answers[test.id] = a
        notSaved = false
    }

    private func next() {
        guard isLast else { place += 1; return }
        let given = results
        guard !given.isEmpty else { dismiss(); return }
        saving = true
        Task {
            defer { saving = false }
            guard let store = await repo.storeHandle() else { notSaved = true; return }
            do {
                try await MovementBook.keep(MovementCheck(day: MovementReading.today, results: given), store: store)
                dismiss()
            } catch { notSaved = true }
        }
    }
}
#endif
