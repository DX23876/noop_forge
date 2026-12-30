#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// One ready programme: its photo, the start, the weekdays it is kept on and its exercises.
///
/// Analysis migration required: no.
struct ForgeProgrammePage: View {
    let id: String
    @WatchedRepository() private var repo: Repository
    @UnobservedAppModel private var appModel: AppModel
    @AppStorage("training.weekStartsOn") private var weekStartRaw = TrainingWeekStart.monday.rawValue
    @State private var detail: MovementShown.Detail?
    @State private var failed = false
    @State private var notSaved = false
    @State private var saved = false
    @State private var guided: StudioSession?
    @State private var drill: MovementShown.Drill?
    @StateObject private var studio = StudioController()
    @State private var writing: Task<Void, Never>?

    private var programme: MovementProgramme? { MovementProgrammes.programme(id) }

    var body: some View {
        ForgePlainPage(title: detail?.card.title ?? programme.map { MovementText.title($0).words } ?? "", tab: .training) {
            if let detail {
                content(detail)
            } else if failed {
                ForgeStateLine(.failed(retry: { Task { await load() } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        .task { await load() }
        .sheet(item: $drill) { MovementDrillSheet(drill: $0) }
        .fullScreenCover(item: $guided) { session in
            StudioGuidedSessionView(session: session, profile: nil, heartRate: { appModel.bpm }, onFinish: { finish in
                Task {
                    await studio.recordGuided(session, plan: nil, finish: finish, repo: repo)
                    // Under a minute nothing is kept, so nothing is said.
                    if StudioSessionRecord.workout(session, activeSeconds: finish.seconds, startTs: finish.startTs, endTs: finish.endTs) != nil {
                        withAnimation(.easeOut(duration: 0.2)) { saved = true }
                    }
                }
            })
        }
    }

    private func load() async {
        guard let programme, let book = await MovementReading.book(repo) else { failed = true; return }
        await show(programme, week: book.week)
    }

    private func show(_ programme: MovementProgramme, week: MovementWeek) async {
        let start = TrainingWeekStart(rawValue: weekStartRaw) ?? .monday
        let person = MovementShown.person()
        let read = await Task.detached(priority: .userInitiated) {
            MovementShown.detail(programme, week: week, weekStart: start, person: person)
        }.value
        guard !Task.isCancelled else { return }
        failed = false
        detail = read
    }

    @ViewBuilder private func content(_ d: MovementShown.Detail) -> some View {
        if saved {
            Label("Saved with your workouts.", systemImage: "checkmark.circle").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        VStack(alignment: .leading, spacing: 0) {
            StudioPhotoHeader(photo: d.card.photo, eyebrow: d.card.line, title: d.card.title, height: 240)
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: d.card.summary).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Text(verbatim: [d.needs, d.care].compactMap { $0 }.joined(separator: " ")).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Button {
                    saved = false
                    guided = programme?.session(weekday: StudioDay.weekday(MovementReading.today) ?? .monday)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").accessibilityHidden(true)
                        Text(verbatim: d.start)
                    }
                    .font(ForgeFont.roundedText(.headline, .bold)).foregroundStyle(ForgeColor.onTrainingAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(ForgeColor.trainingFill)).contentShape(Capsule())
                }
                .buttonStyle(StudioPressStyle())
                .padding(.top, 4)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 0)
        exercises(d)
        days(d)
    }

    private func exercises(_ d: MovementShown.Detail) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: d.exercises).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            ForgeGroup {
                ForEach(Array(d.drills.enumerated()), id: \.offset) { index, one in
                    if index > 0 { ForgeRowDivider(inset: 80) }
                    Button { drill = one } label: { row(one) }.buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ one: MovementShown.Drill) -> some View {
        HStack(spacing: 12) {
            if let exercise = MovementShown.exercise(one.id) {
                TrainingExercisePicture(exercise: exercise, side: 52)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: one.name).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.text)
                Text(verbatim: one.dose).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(ForgeFont.text(.footnote, .semibold)).foregroundStyle(ForgeColor.secondary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func days(_ d: MovementShown.Detail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: d.daysTitle).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            HStack(spacing: 4) {
                ForEach(d.weekdays) { day in
                    Button { toggle(day.id, in: d) } label: {
                        Text(verbatim: day.short).font(ForgeFont.text(.footnote, .semibold)).lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(day.isOn ? ForgeColor.onTrainingAccent : ForgeColor.text)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(RoundedRectangle(cornerRadius: ForgeRadius.control, style: .continuous).fill(day.isOn ? ForgeColor.trainingFill : ForgeColor.fill))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: day.name))
                    .accessibilityAddTraits(day.isOn ? .isSelected : [])
                }
            }
            Text(verbatim: d.daysNote).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
            if notSaved {
                Text("The plan could not be saved.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }

    /// Shown at once and written behind it; what the store then says stands.
    private func toggle(_ day: Int, in d: MovementShown.Detail) {
        guard let programme, let place = d.weekdays.firstIndex(where: { $0.id == day }) else { return }
        var next = d
        next.weekdays[place].isOn.toggle()
        detail = next
        notSaved = false
        let chosen = Set(next.weekdays.filter(\.isOn).compactMap { TrainingWeekday(rawValue: $0.id) })
        let before = writing
        writing = Task {
            // One after the other: a quick second tap must not be overtaken by the first.
            await before?.value
            guard let store = await repo.storeHandle() else { notSaved = true; await load(); return }
            do { try await MovementBook.keep(programme: programme.id, on: chosen, store: store) } catch { notSaved = true; await load() }
        }
    }
}

/// How one exercise goes: the figure to turn and the steps.
struct MovementDrillSheet: View {
    let drill: MovementShown.Drill
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let animation = MovementShown.exercise(drill.id).flatMap({ Exercise3DCatalog.animation(for: $0) }) {
                        Exercise3DCard(animation: animation, title: drill.name, height: 300)
                    }
                    Text(verbatim: drill.name).font(ForgeFont.section).foregroundStyle(ForgeColor.text)
                        .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(verbatim: drill.dose).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.secondary)
                    ForEach(Array(drill.steps.enumerated()), id: \.offset) { index, step in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(verbatim: "\(index + 1)").font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.secondary).frame(minWidth: 20, alignment: .leading)
                            Text(verbatim: step).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    if let exercise = MovementShown.exercise(drill.id) { ExerciseReportButton(exercise: exercise) }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .forgeScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
#endif
