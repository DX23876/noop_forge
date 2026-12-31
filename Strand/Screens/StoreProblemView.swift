import SwiftUI
import StrandCore
import StrandDesign
import WhoopStore
#if os(iOS)
import UIKit
#endif

/// Over the whole app while its store does not open: what happened, that the strap keeps its history meanwhile, and
/// what the wearer can do. After a rebuild it says once what came over. iPhone and Mac; Android draws the same page
/// from `storage.problem` (`StoreProblemOverlay`).
///
/// Nothing here changes a file without a tap: trying again opens it, a copy reads it, and restoring or rebuilding
/// keep the old one.
struct StoreProblemHost: View {
    let model: AppModel
    @StateObject private var state = StoreProblemModel()

    var body: some View {
        ZStack {
            if let result = state.result {
                StoreRebuildResultPage(result: result) { state.acknowledge() }
            } else if let problem = state.problem {
                StoreProblemPageView(state: state, page: StoreProblemPage(problem), app: model)
            }
        }
        .task { await state.watch(app: model) }
        .alert(state.asks.title, isPresented: $state.asking, actions: { buttons }, message: { Text(verbatim: state.asks.message) })
    }

    @ViewBuilder private var buttons: some View {
        switch state.asks {
        case .rebuild:
            Button("Rebuild") { state.rebuild(allowEmpty: false, app: model) }
            Button("Cancel", role: .cancel) {}
        case .startEmpty:
            Button("Start with empty data", role: .destructive) { state.rebuild(allowEmpty: true, app: model) }
            Button("Cancel", role: .cancel) {}
        case .restoreLarge:
            Button("Restore") { state.restore(allowOversize: true) }
            Button("Cancel", role: .cancel) {}
        case .restart:
            Button { AppRestart.now() } label: { AppRestart.buttonTitle }
        case .notice:
            Button("OK", role: .cancel) {}
        }
    }
}

/// Says that a store opened after the app had already started without one (`AppModel.runStoreSteps`).
@MainActor
final class LateStoreOpening: ObservableObject {
    @Published private(set) var count = 0
    func noteOpened() { count += 1 }
}

/// Draws the app anew after such an opening. Pages read the store when they appear, and many keep what they read,
/// also that there was nothing.
struct RedrawsForLateStore<Content: View>: View {
    @ObservedObject var opening: LateStoreOpening
    @ViewBuilder let content: () -> Content

    var body: some View { content().id(opening.count) }
}

/// Follows the store's state until it is open and runs what the page offers.
@MainActor
final class StoreProblemModel: ObservableObject {
    enum Work: Equatable { case retry, copy, restore, rebuild }

    enum Question {
        case rebuild(String), startEmpty(String), restoreLarge(String), restart(String), notice(String)

        var title: Text {
            switch self {
            case .rebuild: return Text("Rebuild your data?")
            case .startEmpty: return Text("Start with empty data?")
            case .restoreLarge: return Text("Backup problem")
            case .restart: return Text("Backup imported")
            case .notice: return Text("That did not work")
            }
        }

        var message: String {
            switch self {
            case .rebuild(let text), .startEmpty(let text), .restoreLarge(let text), .restart(let text), .notice(let text): return text
            }
        }
    }

    @Published private(set) var problem: StoreOpenProblem?
    @Published private(set) var result: StoreRebuildResult?
    @Published private(set) var work: Work?
    @Published private(set) var percent = 0
    @Published var asking = false
    /// Kept while the alert fades out, so its words do not change under the wearer's eyes.
    @Published private(set) var asks = Question.notice("")

    private var demo: StoreProblemDemo?
    private var settled = false
    private let path = try? StorePaths.defaultDatabasePath()

    /// Asks once a second until a store has opened in this process, then never again. Only seconds with the app in
    /// front count towards a passing problem's patience.
    func watch(app: AppModel) async {
        #if DEBUG
        // `--demo-store-problem damaged|newer|migration|full|unreadable|foreign|result|empty`: the page without a
        // broken file, for photographs. The buttons then do nothing to the store.
        if let index = CommandLine.arguments.firstIndex(of: "--demo-store-problem"), index + 1 < CommandLine.arguments.count {
            demo = StoreProblemDemo(name: CommandLine.arguments[index + 1])
            switch demo {
            case .some(.problem(let shown)): problem = shown
            case .some(.result(let report)): result = StoreRebuildResult(report)
            case .none: break
            }
            if demo != nil { return }
        }
        #endif
        guard let path else { return }
        var seen = 0
        while !Task.isCancelled {
            let state = StoreOpenStatus.state(path: path)
            if state.opened {
                await settle(path: path)
                // Whatever a launch without a store left undone.
                await app.runStoreSteps()
                return
            }
            if Self.inFront { seen += 1 }
            if work == nil {
                let shown = StoreOpenStatus.problemToShow(path: path, seenFor: TimeInterval(seen))
                if shown != problem { problem = shown }
                // A locked file opens as soon as the system allows it; the page then goes away by itself.
                if let waiting = state.problem, !waiting.lasts, seen % 5 == 0, Self.inFront { _ = await app.repo.storeHandle() }
            }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
        }
    }

    func acknowledge() {
        result = nil
        guard demo == nil, let path else { return }
        StoreRescue.acknowledge(path: path)
    }

    func retry(app: AppModel) {
        run(.retry) { path in
            await self.reopen(path: path, app: app)
            guard !StoreOpenStatus.state(path: path).opened else { return }
            self.ask(.notice(String(localized: "Your data still can't be opened.")))
        }
    }

    func askRebuild() {
        guard let problem else { return }
        ask(.rebuild(StoreRebuildText.question(problem)))
    }

    func rebuild(allowEmpty: Bool, app: AppModel) {
        run(.rebuild) { path in
            ScreenIdle.hold(.storeRebuild, true)
            self.percent = 0
            let meter = Task { @MainActor in
                while !Task.isCancelled {
                    if let done = StoreRescue.progress(path: path) { self.percent = Int(done * 100) }
                    try? await Task.sleep(nanoseconds: 500_000_000)
                }
            }
            defer {
                meter.cancel()
                ScreenIdle.hold(.storeRebuild, false)
            }
            do {
                let report = try await WhoopStore.rescue(path: path, allowEmpty: allowEmpty)
                app.live.append(log: report.logLine)
                await self.reopen(path: path, app: app)
            } catch let error as StoreRescueError {
                app.live.append(log: "Store: rebuild stopped, \(StoreRebuildText.code(error))")
                if case .nothingReadable = error {
                    self.ask(.startEmpty(StoreRebuildText.message(error)))
                } else {
                    self.ask(.notice(StoreRebuildText.message(error)))
                }
            } catch {
                self.ask(.notice(StoreRebuildText.message(.failed(""))))
            }
        }
    }

    func restore(allowOversize: Bool = false) {
        run(.restore) { _ in
            switch await DataBackup.runImport(allowOversize: allowOversize) {
            case .imported:
                self.ask(.restart(String(localized: "Your data has been restored. Quit and reopen Forge for it to take effect.")))
            case .restoreTooLarge(let name, let limit):
                let cap = ByteCountFormatter.string(fromByteCount: limit, countStyle: .file)
                self.ask(.restoreLarge(String(localized: "\(name) is larger than the \(cap) Forge restores without asking. That limit guards against a malicious archive expanding to fill this \(Platform.deviceNoun) — a backup you exported yourself is not that. Restoring it needs the space the database will take. You'll be asked to choose the file again.")))
            case .failure(let message):
                self.ask(.notice(message))
            // There is no store to add to yet.
            case .addable:
                self.ask(.notice(BackupProblemText.message(.addable)))
            case .cancelled, .exported, .exportedOversize:
                break
            }
        }
    }

    func saveCopy() {
        run(.copy) { path in
            if let message = await StoreCopySaver.save(storeAt: path) { self.ask(.notice(message)) }
        }
    }

    /// One thing at a time, and none of them in a demo start.
    private func run(_ kind: Work, _ job: @escaping @MainActor (String) async -> Void) {
        guard work == nil, demo == nil, let path else { return }
        work = kind
        Task { @MainActor in
            await job(path)
            self.work = nil
        }
    }

    /// `watch` sees the open store within a second and has the app take it.
    private func reopen(path: String, app: AppModel) async {
        StoreOpenStatus.allowRetry(path: path)
        guard await app.repo.storeHandle() != nil else { return }
        await settle(path: path)
    }

    /// The store is open: the page goes, or says once what a rebuild carried over.
    private func settle(path: String) async {
        guard !settled else { return }
        settled = true
        let report = await Task.detached { StoreRescue.unreadReport(path: path) }.value
        problem = nil
        result = report.map(StoreRebuildResult.init)
    }

    private func ask(_ question: Question) {
        asks = question
        asking = true
    }

    private static var inFront: Bool {
        #if os(iOS)
        return UIApplication.shared.applicationState == .active
        #else
        return true
        #endif
    }
}

// MARK: - The page

private struct StoreProblemPageView: View {
    @ObservedObject var state: StoreProblemModel
    let page: StoreProblemPage
    let app: AppModel
    @StateObject private var report = ProjectReportModel()
    @State private var reporting = false

    var body: some View {
        StoreNoticePage {
            StoreNoticeWords(title: page.title, lines: page.lines)
            if state.work == .rebuild {
                StoreRebuildProgress(percent: state.percent)
            } else {
                Button { state.retry(app: app) } label: {
                    if state.work == .retry { Text("Working…") } else { Text(verbatim: retryTitle) }
                }
                .buttonStyle(NoopButtonStyle(.primary, fullWidth: true, multiline: true))
                .disabled(state.work != nil)
                others
            }
        }
        .sheet(isPresented: $reporting) { reportSheet }
    }

    private var retryTitle: String { page.actions.first { $0.step == .retry }?.title ?? "" }

    private var others: some View {
        let rows = page.actions.filter { $0.step != .retry }
        return NoopCard(padding: 0) {
            VStack(spacing: 0) {
                ForEach(rows, id: \.step) { action in
                    if action.step != rows.first?.step { Divider().padding(.leading, NoopMetrics.space4) }
                    StoreActionRow(action: action, busy: isRunning(action.step)) { tap(action.step) }
                }
            }
        }
        .disabled(state.work != nil)
    }

    private func isRunning(_ step: StoreProblemPage.Step) -> Bool {
        switch step {
        case .copy: return state.work == .copy
        case .restore: return state.work == .restore
        default: return false
        }
    }

    private func tap(_ step: StoreProblemPage.Step) {
        switch step {
        case .retry: state.retry(app: app)
        case .copy: state.saveCopy()
        case .restore: state.restore()
        case .report:
            if report.draft.isEmpty { report.draft = StoreProblemPage.reportDraft(code: page.code) }
            reporting = true
        case .rebuild: state.askRebuild()
        }
    }

    private var reportSheet: some View {
        NavigationStack {
            ReportProblemView(model: report)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { reporting = false } }
                }
        }
        .environmentObject(app)
        .environmentObject(app.live)
        .environmentObject(app.repo)
        #if os(macOS)
        .frame(minWidth: NoopMetrics.detailSheetMinWidth, minHeight: NoopMetrics.detailSheetMinHeight)
        #endif
    }
}

private struct StoreActionRow: View {
    let action: StoreProblemPage.Action
    let busy: Bool
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack(spacing: NoopMetrics.space3) {
                VStack(alignment: .leading, spacing: NoopMetrics.spaceHalf) {
                    Text(verbatim: action.title)
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                    if let detail = action.detail {
                        Text(verbatim: detail)
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.textSecondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if busy { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, NoopMetrics.space4)
            .padding(.vertical, NoopMetrics.space3)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct StoreRebuildProgress: View {
    let percent: Int

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            ProgressView(value: Double(min(max(percent, 0), 100)), total: 100) {
                Text("Rebuilding your data")
                    .font(StrandFont.headline)
                    .foregroundStyle(StrandPalette.textPrimary)
            } currentValueLabel: {
                Text(verbatim: "\(percent) %")
                    .font(StrandFont.captionNumber)
                    .foregroundStyle(StrandPalette.textSecondary)
            }
            .tint(StrandPalette.accent)
            Text("Keep Forge open. If it is interrupted, your old file is still there.")
                .font(StrandFont.subhead)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct StoreRebuildResultPage: View {
    let result: StoreRebuildResult
    let onContinue: () -> Void

    var body: some View {
        StoreNoticePage {
            StoreNoticeWords(title: result.title, lines: [result.text])
            if !result.carried.isEmpty { ForgeListGroup("Carried over") { rows(result.carried) } }
            if !result.left.isEmpty { ForgeListGroup("Left behind") { rows(result.left) } }
            Button(action: onContinue) { Text("Continue") }
                .buttonStyle(NoopButtonStyle(.primary, fullWidth: true))
        }
    }

    private func rows(_ rows: [StoreRebuildResult.Row]) -> some View {
        ForEach(rows, id: \.name) { row in
            HStack(alignment: .firstTextBaseline, spacing: NoopMetrics.space3) {
                Text(verbatim: row.name).font(StrandFont.body).foregroundStyle(StrandPalette.textPrimary)
                Spacer(minLength: NoopMetrics.space2)
                Text(verbatim: row.value).font(StrandFont.bodyNumber).foregroundStyle(StrandPalette.textSecondary)
            }
            .padding(.vertical, NoopMetrics.space1)
            .accessibilityElement(children: .combine)
        }
    }
}

private struct StoreNoticeWords: View {
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space3) {
            Text(verbatim: title)
                .font(StrandFont.title1)
                .foregroundStyle(StrandPalette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            ForEach(lines, id: \.self) { line in
                Text(verbatim: line).font(StrandFont.body).foregroundStyle(StrandPalette.textSecondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// An opaque page over everything, readable at any text size and no wider than a column of text on the Mac.
private struct StoreNoticePage<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            StrandPalette.surfaceBase.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: NoopMetrics.space6) { content() }
                    .frame(maxWidth: 520, alignment: .leading)
                    .padding(.horizontal, NoopMetrics.pageMargin)
                    .padding(.vertical, NoopMetrics.space10)
                    .frame(maxWidth: .infinity)
            }
            // Held off the edge, so that long text ends below the clock instead of running behind it.
            .padding(.top, NoopMetrics.space1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}
