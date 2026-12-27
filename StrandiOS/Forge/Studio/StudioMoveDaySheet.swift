#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// A planned day on another day of its week (`PlanMove`): choose the day, then a way, see what follows, do it. Rules are told
/// and never forbid; only what cannot be (a day gone by, a race) is refused, with its reason.
///
/// Analysis migration required: no.
struct StudioMoveDaySheet: View {
    struct Item: Identifiable {
        let plan: StudioPlan
        let from: String
        /// One session of the day; nil moves the whole day.
        var sessionId: String?
        var id: String { "\(plan.id)|\(from)|\(sessionId ?? "")" }
    }

    @ObservedObject var studio: StudioController
    let item: Item
    let limits: PlanLimits
    @WatchedRepository() private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @State private var to: String?
    @State private var options: [PlanMove.Option] = []
    @State private var way: PlanMove.Way?
    @State private var refusal: String?
    @State private var busy = false
    @State private var moved = false
    @State private var notice: String?

    private var option: PlanMove.Option? { options.first { $0.way == way } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: names).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                        Text(verbatim: PlanPauseWords.day(item.from)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        Text(verbatim: PlanMoveText.onlyThisWeek.words).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if !moved { chooseDay }
                    if !moved, options.count > 1 { chooseWay }
                    if let option { follows(option) }
                    else if let refusal {
                        Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(Text(verbatim: PlanMoveText.title.words))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(ForgeColor.trainingAccent)
        .presentationDetents([.medium, .large])
        .task(id: to) { await read() }
    }

    private var names: String {
        item.plan.sessions(on: item.from).filter { item.sessionId == nil || $0.id == item.sessionId }.map(StudioSessionText.title).joined(separator: ", ")
    }

    private var chooseDay: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("To which day?").font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 8)], spacing: 8) {
                ForEach(studio.moveDays(item.plan, around: item.from), id: \.self) { day in
                    let open = day >= studio.today && day != item.from, on = to == day, busyDay = !item.plan.sessions(on: day).isEmpty
                    Button { to = day } label: {
                        VStack(spacing: 2) {
                            Text(verbatim: StudioDateText.weekday(day)).font(ForgeFont.text(.callout, on ? .semibold : .regular))
                            Circle().fill(busyDay ? (on ? ForgeColor.onTrainingAccent : ForgeColor.trainingAccent) : .clear).frame(width: 5, height: 5)
                        }
                        .foregroundStyle(on ? ForgeColor.onTrainingAccent : ForgeColor.text)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Capsule().fill(on ? ForgeColor.trainingAccent : ForgeColor.card)).contentShape(Capsule())
                    }
                    .buttonStyle(.plain).disabled(!open).opacity(open ? 1 : 0.4)
                    .accessibilityLabel(Text(verbatim: busyDay ? "\(PlanPauseWords.day(day)), \(String(localized: "has training"))" : PlanPauseWords.day(day)))
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("A dot marks a day with training.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
        }
    }

    private var chooseWay: some View {
        ForgeGroup {
            ForEach(Array(options.enumerated()), id: \.element.way) { index, option in
                if index > 0 { ForgeRowDivider(inset: 16) }
                Button { way = option.way } label: {
                    HStack(spacing: 12) {
                        Text(verbatim: PlanMoveText.way(option.way).words).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        Image(systemName: way == option.way ? "checkmark.circle.fill" : "circle").font(ForgeFont.text(.title3))
                            .foregroundStyle(way == option.way ? ForgeColor.trainingAccent : ForgeColor.tertiary).accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).frame(maxWidth: .infinity, minHeight: 52).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(way == option.way ? .isSelected : [])
            }
        }
    }

    private func follows(_ option: PlanMove.Option) -> some View {
        ForgeFollows(title: PlanMoveText.way(option.way).words,
                     lines: option.steps.map { step in
                         let session = item.plan.weekIndex(of: step.from).flatMap { w in item.plan.week(w).first { $0.id == step.id } }
                         return ForgeFollows.Line(label: session.map(StudioSessionText.title) ?? names, before: StudioDateText.weekday(step.from), after: StudioDateText.weekday(step.to))
                     },
                     nothing: PlanMoveText.nothingFollows.words,
                     warnings: option.warnings.isEmpty ? [PlanMoveText.nothingFollows.words] : option.warnings.map { "\($0.days.map(StudioDateText.weekday).joined(separator: ", ")): \(PlanMoveText.warning($0.kind).words)" },
                     act: String(localized: "Move it"), undo: moved ? { Task { await putBack() } } : nil,
                     refusal: refusal ?? notice, busy: busy, tint: ForgeColor.trainingAccent) { Task { await move(option) } }
    }

    private func read() async {
        guard let to, !moved else { return }
        do {
            options = try await studio.moveOptions(item.plan, from: item.from, to: to, sessionId: item.sessionId, repo: repo)
            guard !Task.isCancelled else { return }
            way = options.first?.way
            refusal = nil
        } catch {
            guard !Task.isCancelled else { return }
            options = []
            way = nil
            refusal = (error as? PlanMove.Refusal).map { PlanMoveText.refusal($0).words } ?? String(localized: "The plan could not be read. Please try again.")
        }
    }

    private func move(_ option: PlanMove.Option) async {
        busy = true
        defer { busy = false }
        let result = await studio.moveDay(option, in: item.plan, limits: limits, repo: repo)
        moved = result.done
        notice = result.notice
        refusal = result.done ? nil : String(localized: "That did not work. Your plan is unchanged.")
    }

    private func putBack() async {
        busy = true
        defer { busy = false }
        if await studio.putBack(item.plan, repo: repo) { moved = false; notice = nil; refusal = nil }
        else { refusal = PlanPauseModel.notSaved }
    }
}
#endif
