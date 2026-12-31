#if os(iOS)
import StrandCore
import StrandDesign
import SwiftUI
import UserNotifications
import WhoopStore

/// Something to plan for later today or another day: what, when, how often and whether to be reminded. The same sheet
/// changes a plan; one that repeats is changed from the day on it was opened on.
struct ForgeDayPlanSheet: View {
    @FollowsSettings("training.weekStartsOn") private var followed
    /// What the sheet opens with: a time for a new plan, or a plan on one of its days.
    enum Target: Identifiable {
        case new(Date)
        case plan(DayPlan.Occurrence)
        var id: String {
            switch self {
            case .new(let at): return "new-\(at.timeIntervalSince1970)"
            case .plan(let p): return p.id
            }
        }
    }

    private enum Repeats: Hashable { case once, daily, days }

    let target: Target
    let onChanged: () -> Void
    /// Opens the training plan, offered beside a new plan.
    let onTraining: () -> Void

    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var title = ""
    @State private var at = Date()
    @State private var duration: Int?
    @State private var repeats = Repeats.once
    @State private var weekdays: Set<Int> = []
    @State private var hasEnd = false
    @State private var end = Date()
    @State private var remind: Int? = 0
    @State private var problem: String?
    @State private var saving = false
    /// The stored plan is read; before that a save would write a single day over a series.
    @State private var isRead = false
    @State private var asksRemove = false
    @State private var silent = false
    @FocusState private var typing: Bool

    private var plan: DayPlan.Occurrence? { if case .plan(let p) = target { return p }; return nil }
    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("What do you plan?", text: $title).focused($typing).submitLabel(.done)
                    DatePicker(selection: $at, displayedComponents: [.date, .hourAndMinute]) { Text("Time") }.tint(ForgeColor.accent)
                    Picker("Duration", selection: $duration) {
                        Text("Open-ended").tag(Int?.none)
                        ForEach(durations, id: \.self) { Text(verbatim: DurationText.words(Double($0))).tag(Int?.some($0)) }
                    }
                }
                Section {
                    Picker("Repeat", selection: $repeats) {
                        Text("Once").tag(Repeats.once)
                        Text("Every day").tag(Repeats.daily)
                        Text("On these days").tag(Repeats.days)
                    }
                    if repeats == .days { days }
                    if repeats != .once {
                        Toggle("It ends on a day", isOn: $hasEnd).tint(ForgeColor.accent)
                        if hasEnd { DatePicker(selection: $end, in: at..., displayedComponents: .date) { Text("Last day") }.tint(ForgeColor.accent) }
                    }
                    Picker("Reminder", selection: $remind) {
                        Text("No reminder").tag(Int?.none)
                        ForEach(reminders, id: \.self) { Text(verbatim: Self.reminderText($0)).tag(Int?.some($0)) }
                    }
                } footer: {
                    if remind != nil, silent {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Notifications are off")
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { UIApplication.shared.open(url) }
                            }
                            .font(ForgeFont.captionStrong)
                        }
                    } else {
                        NoticeWaitingLine(.dayPlan)
                    }
                }
                if let problem { Text(verbatim: problem).foregroundStyle(StrandPalette.statusCritical) }
                if let plan {
                    Section { Button("Delete", role: .destructive) { if plan.repeats { asksRemove = true } else { remove(onlyThisDay: false) } } }
                } else {
                    Section { Button("Plan training") { dismiss(); onTraining() } }
                }
            }
            .forgeListBackground()
            .navigationTitle(plan == nil ? Text("Plan something") : Text("Edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(saving || !isRead || trimmed.isEmpty || (repeats == .days && weekdays.isEmpty))
                }
            }
            .choiceSheet(Text("Delete"), isPresented: $asksRemove) {
                [SheetChoice(Text("Only this day"), role: .destructive) { remove(onlyThisDay: true) },
                 SheetChoice(Text("This and all following days"), role: .destructive) { remove(onlyThisDay: false) }]
            }
        }
        .presentationDetents([.large])
        .task { await fill() }
        // Read again after a visit to the settings.
        .task(id: [remind ?? -1, scenePhase == .active ? 1 : 0]) { silent = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }

    private var days: some View {
        ForgeFlowLayout(spacing: 6) {
            ForEach(MedicationFormat.week, id: \.self) { day in
                ForgeChoiceChip(title: MedicationFormat.short(day), isOn: weekdays.contains(day)) {
                    if weekdays.remove(day) == nil { weekdays.insert(day) }
                }
                .accessibilityLabel(Text(verbatim: MedicationFormat.long(day)))
            }
        }
        .padding(.vertical, 2)
    }

    // MARK: Choices

    /// A length or a lead another phone wrote stays among the choices.
    private var durations: [Int] { Set([15, 30, 45, 60, 90, 120, 180] + [duration].compactMap { $0 }).sorted() }
    private var reminders: [Int] { Set([0, 10, 30, 60, 1_440] + [remind].compactMap { $0 }).sorted() }

    static func reminderText(_ minutes: Int) -> String {
        switch minutes {
        case 0: return String(localized: "At the time")
        case 1_440: return String(localized: "The day before")
        default: return String(localized: "\(DurationText.words(Double(minutes))) before")
        }
    }

    // MARK: Reading and writing

    private func fill() async {
        switch target {
        case .new(let date):
            at = date
            typing = true
            isRead = true
        case .plan(let p):
            title = p.title
            at = Date(timeIntervalSince1970: TimeInterval(p.at))
            duration = p.durationMin
            remind = nil
            guard let row = try? await repo.storeHandle()?.dayPlan(id: p.planId) else {
                problem = String(localized: "This could not be read.")
                return
            }
            remind = row.remindBefore
            weekdays = Set(row.weekdays)
            repeats = row.weekdays.isEmpty ? .once : row.weekdays.count == 7 ? .daily : .days
            if let last = row.endDay.flatMap(StoreReader.localDay(fromKey:)) { hasEnd = true; end = last }
            isRead = true
        }
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            guard let store = await repo.storeHandle() else { problem = String(localized: "Not saved. Try again."); return }
            // Refused, the sheet stays open and says so instead of keeping a reminder that never comes. A second tap saves.
            if remind != nil, !silent, !(await MedicationReminder.allowed(asking: true)) { silent = true; return }
            let clock = WallClock.reading(Int(at.timeIntervalSince1970), timeZone: .current)
            let chosen: [Int] = repeats == .once ? [] : repeats == .daily ? Array(1...7) : weekdays.sorted()
            // The picker shows the plan's day when the last one lies before it; what is saved is what it shows.
            let last = max(end, at)
            let entry = DayPlan.Entry(title: title, day: clock.day, minute: clock.minute, durationMin: duration, weekdays: chosen,
                                      endDay: hasEnd && repeats != .once ? WallClock.reading(Int(last.timeIntervalSince1970), timeZone: .current).day : nil,
                                      remindBefore: remind)
            do {
                try await DayPlan.save(entry, id: plan?.planId, from: plan?.day, store: store, now: Int(Date().timeIntervalSince1970))
            } catch {
                problem = String(localized: "Not saved. Try again.")
                return
            }
            await DayPlanReminder.refresh(store: store)
            onChanged()
            dismiss()
        }
    }

    private func remove(onlyThisDay: Bool) {
        guard let plan else { return }
        Task {
            guard let store = await repo.storeHandle(),
                  (try? await DayPlan.remove(planId: plan.planId, day: plan.day, onlyThisDay: onlyThisDay, store: store, now: Int(Date().timeIntervalSince1970))) != nil else {
                problem = String(localized: "Not deleted. Your entry is still there.")
                return
            }
            await DayPlanReminder.refresh(store: store)
            onChanged()
            dismiss()
        }
    }
}

/// What is planned for the days to come, under today's line. A plan that repeats stands here once, with its next day.
struct ForgeDayComingUp: View {
    let plans: [DayPlan.Occurrence]
    let onOpen: (DayPlan.Occurrence) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Coming up").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).padding(.bottom, 4)
                .accessibilityAddTraits(.isHeader)
            ForEach(plans) { plan in
                Button { onOpen(plan) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(verbatim: plan.title).font(ForgeFont.text(.callout)).foregroundStyle(ForgeColor.text)
                        Spacer(minLength: 8)
                        Text(Date(timeIntervalSince1970: TimeInterval(plan.at)),
                             format: .dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute().locale(AppLanguage.activeLocale))
                            .font(ForgeFont.text(.footnote)).foregroundStyle(ForgeColor.secondary)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
    }
}
#endif
