#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// A pause of the training and the way back (`PlanPauseBook`), for its page and for the last step of the status sheet. The
/// reason is a health note: it stays on this page and never reaches a notification, a picture or the plan's file.
///
/// Analysis migration required: no.
@MainActor
final class PlanPauseModel: ObservableObject {
    @Published private(set) var state: PlanPauseBook.State?
    @Published private(set) var loaded = false
    @Published private(set) var failed = false
    @Published private(set) var followed = false
    @Published private(set) var preview: PlanPauseBook.State?
    @Published private(set) var refusal: String?
    @Published private(set) var busy = false
    /// The way back from the last change, until the page is left.
    @Published private(set) var undoable = false
    private var before: PlanPause?
    private var changedId: String?

    // What the form holds.
    @Published var reason: PlanPause.Reason?
    @Published var parts: Set<BodyCare.Part> = []
    @Published var seeDoctor = false
    @Published var from = Date()
    @Published var knowsBack = false
    @Published var back = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
    private let formId = UUID().uuidString

    private var today: String { Repository.localDayKey(Date()) }
    private var now: Int { Int(Date().timeIntervalSince1970) }

    /// How far back a pause may begin: whoever fell ill says so afterwards.
    static let daysBack = 60

    var draft: PlanPause? {
        reason.map {
            PlanPause(id: formId, reason: $0, from: Repository.localDayKey(from), back: knowsBack ? Repository.localDayKey(back) : nil,
                      parts: $0 == .injured ? BodyCare.Part.allCases.filter(parts.contains) : [], seeDoctor: $0 == .ill && seeDoctor)
        }
    }

    /// `aligns` brings the wearer's own status in line with the pause; the status sheet, which has just set it, asks first.
    func load(repo: Repository, aligns: Bool = true) async {
        #if DEBUG
        if let demo = PlanDemoStates.pause(PlanDemoStates.argument("--demo-planpause"), today: today) { state = demo; followed = true; loaded = true; return }
        #endif
        guard let store = await repo.storeHandle() else { failed = !loaded; return }
        failed = false
        followed = await StudioPlanSync.followed(store: store, today: today)
        state = await PlanPauseBook.read(store, today: today)
        if aligns, let next = ActivityStatus.following(state, changed: false, from: ActivityStatusStore.load()) { ActivityStatusStore.save(next) }
        loaded = true
    }

    /// What the pause in the form would do; nothing is written.
    func look(repo: Repository) async {
        guard let draft, let store = await repo.storeHandle() else { preview = nil; return }
        do {
            preview = try await PlanPauseBook.preview(draft, store: store, today: today, now: now)
            refusal = nil
        } catch { preview = nil; refusal = Self.words(error) }
    }

    func begin(repo: Repository) async {
        guard let draft else { return }
        await change(repo: repo) { store in
            let s = try await PlanPauseBook.set(draft, store: store, today: self.today, now: self.now)
            self.before = nil
            self.changedId = draft.id
            return s
        }
    }

    func end(cleared: Bool, repo: Repository) async {
        guard let pause = state?.pause else { return }
        await change(repo: repo) { store in
            let s = try await PlanPauseBook.end(id: pause.id, cleared: cleared, store: store, today: self.today, now: self.now)
            self.before = pause
            self.changedId = pause.id
            return s
        }
    }

    /// The last change taken back: a new pause goes, an ended one stands again as it was.
    func undo(repo: Repository) async {
        guard let id = changedId else { return }
        let before = before
        await change(repo: repo, undoable: false) { store in
            if let before { return try await PlanPauseBook.set(before, store: store, today: self.today, now: self.now) }
            try await PlanPauseBook.undo(id: id, store: store, today: self.today, now: self.now)
            return await PlanPauseBook.read(store, today: self.today)
        }
    }

    /// Takes the running pause back altogether, as if it had never been set.
    func remove(repo: Repository) async {
        guard let pause = state?.pause else { return }
        await change(repo: repo) { store in
            try await PlanPauseBook.undo(id: pause.id, store: store, today: self.today, now: self.now)
            self.before = pause
            self.changedId = pause.id
            return await PlanPauseBook.read(store, today: self.today)
        }
    }

    private func change(repo: Repository, undoable: Bool = true, _ write: (WhoopStore) async throws -> PlanPauseBook.State?) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        guard let store = await repo.storeHandle() else { refusal = Self.notSaved; return }
        do {
            let s = try await write(store)
            state = s
            preview = nil
            refusal = nil
            self.undoable = undoable
            if let next = ActivityStatus.following(s, changed: true, from: ActivityStatusStore.load()) { ActivityStatusStore.save(next) }
            // The areas spared elsewhere in the app are the same ones; that call reads the guidance again as well.
            if let p = s?.pause, !p.parts.isEmpty, s?.phase == .paused { BodyCarePrefs.change(repo: repo) { PlanPauseBook.marks(p, in: $0, today: self.today) } }
            else { await repo.refreshTrainingGuidance() }
            await repo.studioRemindersChanged()
        } catch { refusal = Self.words(error) }
    }

    static let notSaved = String(localized: "This could not be saved. Please try again.")
    private static func words(_ error: Error) -> String { (error as? PlanPauseBook.Refusal).map { PlanPauseText.refusal($0).words } ?? notSaved }
}

struct ForgePlanPausePage: View {
    @WatchedRepository(.refresh) private var repo: Repository
    @StateObject private var model = PlanPauseModel()

    var body: some View {
        ForgePlainPage(title: AppPages.title(.planPause), tab: .training, refresh: { await model.load(repo: repo) }) {
            if model.failed {
                ForgeStateLine(.failed(retry: { Task { await model.load(repo: repo) } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else if !model.loaded {
                ForgeStateLine(.loading(lines: 3)).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else if let state = model.state, state.phase != .over {
                PlanPauseStanding(model: model, state: state)
            } else {
                ForgePagePhoto(name: "msg_pause_boots_waiting")
                Text(verbatim: model.followed ? PlanPauseText.explain.words : String(localized: "You follow no plan. During a pause the app suggests no training."))
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
                PlanPauseForm(model: model)
                if model.undoable { undoRow }
            }
        }
        .task { await model.load(repo: repo) }
    }

    private var undoRow: some View {
        Button { Task { await model.undo(repo: repo) } } label: {
            Text("Undo").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(model.busy)
    }
}

/// The pause as it stands: since when, until when, what the plan does meanwhile and the way out.
struct PlanPauseStanding: View {
    @ObservedObject var model: PlanPauseModel
    let state: PlanPauseBook.State
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: PlanPauseWords.head(state)).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: PlanPauseText.reason(state.pause.reason).words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                if !state.pause.parts.isEmpty {
                    Text(verbatim: state.pause.parts.map(TrainingFlagshipText.part).joined(separator: ", "))
                        .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(PlanPauseWords.follows(state), id: \.self) { line in
                    Text(verbatim: line).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                }
                if !state.unknownExercises.isEmpty {
                    Text(verbatim: PlanPauseText.unknown.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if let note = PlanPauseWords.note(state) { Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if let refusal = model.refusal {
                Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            if state.phase == .paused {
                StudioFirstButton(title: (state.pause.seeDoctor ? PlanPauseText.cleared : PlanPauseText.imBack).words, symbol: "figure.walk", busy: model.busy) {
                    Task { await model.end(cleared: state.pause.seeDoctor, repo: repo) }
                }
            }
            if model.undoable {
                quiet(String(localized: "Undo")) { await model.undo(repo: repo) }
            } else if state.phase != .wayBack {
                quiet(PlanPauseText.undo.words) { await model.remove(repo: repo) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func quiet(_ title: String, _ run: @escaping () async -> Void) -> some View {
        Button { Task { await run() } } label: {
            Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText).frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(model.busy)
    }
}

/// Why, since when, until when, and what follows from it before anything is written.
struct PlanPauseForm: View {
    @ObservedObject var model: PlanPauseModel
    /// The status sheet has asked for the reason and the days already.
    var asksAll = true
    var onDone: () -> Void = {}
    @EnvironmentObject private var repo: Repository
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if asksAll { reasons }
            if model.reason == .injured { areas }
            if model.reason == .ill {
                Toggle(isOn: $model.seeDoctor) {
                    Text(verbatim: PlanPauseText.askDoctor.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                }
                .tint(ForgeColor.trainingAccent).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
            if asksAll, model.reason != nil { days }
            if let preview = model.preview { follows(preview) }
            else if let refusal = model.refusal {
                Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task(id: model.draft) { await model.look(repo: repo) }
    }

    private var reasons: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(String(localized: "Why do you pause?"))
            grid(PlanPause.Reason.allCases, chosen: { model.reason == $0 }, name: { PlanPauseText.reason($0).words }) { r in
                withAnimation(.snappy) { model.reason = r }
            }
        }
    }

    private var areas: some View {
        VStack(alignment: .leading, spacing: 8) {
            heading(PlanPauseText.areas.words)
            grid(BodyCare.Part.allCases, chosen: { model.parts.contains($0) }, name: { TrainingFlagshipText.part($0) }) { part in
                if model.parts.contains(part) { model.parts.remove(part) } else { model.parts.insert(part) }
            }
            Text("Choose none if you cannot train at all.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var days: some View {
        let cal = Calendar.current, now = Date()
        let first = cal.date(byAdding: .day, value: -PlanPauseModel.daysBack, to: now) ?? now, last = cal.date(byAdding: .year, value: 1, to: now) ?? now
        return VStack(alignment: .leading, spacing: 12) {
            DatePicker(selection: $model.from, in: first...last, displayedComponents: .date) { Text("First day off").font(ForgeFont.rowLabel) }
            // With fever or chest complaints nobody is told a day to come back.
            if !(model.reason == .ill && model.seeDoctor) {
                Divider()
                Toggle(isOn: Binding(get: { !model.knowsBack }, set: { open in withAnimation(.snappy) { model.knowsBack = !open } })) {
                    Text(verbatim: PlanPauseText.openEnd.words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                }
                if model.knowsBack {
                    DatePicker(selection: $model.back, in: (cal.date(byAdding: .day, value: 1, to: model.from) ?? model.from)...last, displayedComponents: .date) {
                        Text("First day back").font(ForgeFont.rowLabel)
                    }
                }
            }
        }
        .foregroundStyle(ForgeColor.text).tint(ForgeColor.trainingAccent)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func follows(_ s: PlanPauseBook.State) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if !s.pause.seeDoctor {
                heading(String(localized: "What follows from this"))
            }
            ForEach(PlanPauseWords.follows(s), id: \.self) { Text(verbatim: $0).font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
            if !s.unknownExercises.isEmpty { Text(verbatim: PlanPauseText.unknown.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            if let note = PlanPauseWords.note(s) { Text(verbatim: note).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary) }
            if let refusal = model.refusal { Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text) }
            StudioFirstButton(title: model.followed ? String(localized: "Pause the plan") : PlanPauseText.title.words, symbol: "pause.fill", busy: model.busy) {
                Task { await model.begin(repo: repo); if model.refusal == nil { onDone() } }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    private func heading(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
    }

    private func grid<T: Hashable>(_ all: [T], chosen: @escaping (T) -> Bool, name: @escaping (T) -> String, tap: @escaping (T) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 8) {
            ForEach(all, id: \.self) { item in
                let on = chosen(item)
                Button { tap(item) } label: {
                    Text(verbatim: name(item)).font(ForgeFont.text(.callout, on ? .semibold : .regular))
                        .foregroundStyle(on ? ForgeColor.onTrainingAccent : ForgeColor.text)
                        .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().fill(on ? ForgeColor.trainingFill : ForgeColor.card)).contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// The last step of the status sheet while a plan is followed: "And your plan?". Whoever is active again is asked whether the
/// training goes on too.
struct PlanPauseStep: View {
    let status: ActivityStatus
    let onDone: () -> Void
    @EnvironmentObject private var repo: Repository
    @StateObject private var model = PlanPauseModel()

    /// Whether there is anything to ask after this status.
    static func asks(_ status: ActivityStatus, repo: Repository) async -> Bool {
        guard PageReady.planPause, let store = await repo.storeHandle() else { return false }
        let today = Repository.localDayKey(Date())
        let paused = await PlanPauseBook.read(store, today: today)?.phase == .paused
        if status.state == .active { return paused }
        guard !paused else { return false }
        return await StudioPlanSync.followed(store: store, today: today)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("And your plan?").font(ForgeFont.roundedText(.title2, .bold)).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                if status.state == .active {
                    if let state = model.state { PlanPauseStanding(model: model, state: state) }
                    leave(model.state?.phase == .paused ? String(localized: "Keep the pause") : String(localized: "Done"))
                } else {
                    Text(verbatim: PlanPauseText.explain.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    PlanPauseForm(model: model, asksAll: false, onDone: onDone)
                    leave(String(localized: "Leave the plan as it is"))
                }
            }
            .padding(20)
        }
        .background(ForgeColor.canvas.ignoresSafeArea())
        .task {
            if status.state != .active {
                model.reason = status.pauseReason
                if let until = status.validUntil { model.back = until; model.knowsBack = true }
            }
            await model.load(repo: repo, aligns: false)
        }
    }

    private func leave(_ title: String) -> some View {
        Button {
            // A pause that stays keeps its status: the two always say the same.
            if status.state == .active, let next = ActivityStatus.following(model.state, changed: true, from: ActivityStatusStore.load()) {
                ActivityStatusStore.save(next)
            }
            onDone()
        } label: {
            Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.trainingAccent.legibleText)
                .frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

#endif
