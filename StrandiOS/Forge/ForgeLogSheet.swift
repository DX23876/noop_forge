#if os(iOS)
import SwiftUI
import PhotosUI
import StrandDesign
import StrandAnalytics
import StrandCore
import WhoopStore

/// What the plus sheet can open. The shell maps each to a screen that already exists, so the sheet only gathers the
/// entry points that were spread over the quick-action menu, Today and More.
enum ForgeLogChoice: Hashable {
    case coachWrite, coachSpeak
    /// A photo for the coach to read (PNG, base64), when the provider can read one.
    case coachPhoto(String)
    /// An entry of the shared plus sheet (`PlusMenu`).
    case entry(PlusMenu.Entry)
}

/// The plus (usability round, 2026-12-26): what is due first, then what most people log every day, large and always in
/// the same places, the weight as a number that is typed right here, and everything else under "More". The order, the
/// names and what is due come from the core (`PlusSheet`), as on Android.
struct ForgeLogSheet: View {
    let onPick: (ForgeLogChoice) -> Void
    /// Whether the coach's provider can read a photo; the Photo button only shows when it can.
    var acceptsPhotos = false
    @WatchedRepository() private var repo: Repository
    @UnobservedAppModel private var model: AppModel
    @EnvironmentObject private var profile: ProfileStore
    @State private var photoItem: PhotosPickerItem?
    @AppStorage(CoachFeaturePrefs.enabledKey) private var coachFeatureEnabled = false
    /// The id of the entry picked last, offered again when it stands under "More".
    @AppStorage("forge.logSheet.lastItem") private var lastItemID = ""
    @AppStorage(HydrationStore.enabledKey) private var hydrationEnabled = false
    @State private var waterML: Double?
    @State private var content = PlusSheet.plain
    @State private var showsMore = false
    @State private var weighedIn = false
    /// What a tap in the sheet itself did, said under the entries.
    @State private var fastNote: String?
    /// The fast was tapped among what is due or frequent, so what happened is said up there and not under "More".
    @State private var fastNoteOnTop = false
    /// The journal's one-tap sets ("Morning": creatine, magnesium): one tap enters all of them for today, now.
    @State private var stacks: [JournalStack] = []
    @State private var appliedStack: String?
    /// The one fast the core stores, so the entry reads "Start fast" or "End fast".
    @ObservedObject private var fasting = ForgeFastingModel.shared
    @AppStorage(AppleInspiredColorsPrefs.enabledKey) private var colouredIcons = AppleInspiredColorsPrefs.defaultEnabled

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForgeQuickLineField(coachOn: coachFeatureEnabled, onPick: onPick)
                if fastNoteOnTop { fastNoteLine }
                // The due parts keep their full look below; a line above each says why it stands first.
                ForEach(content.due) { due in
                    VStack(alignment: .leading, spacing: 6) {
                        // Gone in the same moment as the weigh-in it asked for, while the row itself keeps its place.
                        if due.block != .workout, !(due.block == .weight && weighedIn) {
                            Text(verbatim: due.line).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        dueBlock(due)
                    }
                }
                DueDoses()
                ForEach(content.blocks, id: \.self) { block($0) }
                if coachFeatureEnabled { coachRow }
                if !stacks.isEmpty { sets }
                if let last = content.more.first(where: { $0.id.rawValue == Self.known(lastItemID) }), !showsMore { againRow(last) }
                more
            }
            .padding(.horizontal, ForgeSpacing.gutter)
            .padding(.top, 24)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(ForgeColor.canvas.ignoresSafeArea())
        .onChange(of: photoItem) { _, item in
            Task { await handlePhoto(item) }
        }
        .task { stacks = (try? await repo.storeHandle()?.journalStacks()) ?? [] }
        .task { await fasting.load(repo: repo) }
        // Read again when a fast starts or ends in the sheet, so its entry says the other thing.
        .task(id: fasting.running?.id) { await read() }
        .task(id: hydrationEnabled) {
            guard hydrationEnabled else { return }
            waterML = await repo.hydrationTotal(day: Repository.logicalDayKey(Date()))
        }
    }

    private func read() async {
        guard let store = await repo.storeHandle(), let board = await QuickLogWidgetBridge.board(repo: repo) else { return }
        let reminder = BodyMeasurementReminder.dailyEnabled
            ? PlusMenu.Reminder(weekdays: BodyMeasurementReminder.dailyWeekdays, minutes: BodyMeasurementReminder.dailyMinutes) : nil
        content = await PlusSheet.read(store: store, reader: repo.storeReader(store), board: board,
                                       workoutRunning: model.activeWorkout != nil, reminder: reminder)
    }

    // MARK: Parts

    @ViewBuilder private func dueBlock(_ due: PlusSheet.DueLine) -> some View {
        switch due.block {
        case .workout: wideRow(.startWorkout, title: due.line)
        case .fast: wideRow(.fasting, title: PlusSheet.title(.fasting, fasting: true))
        case .journal: wideRow(.journal, title: PlusSheet.title(.journal, fasting: false))
        case .weight, .quickLog, .frequent, .water, .counter: block(due.block)
        }
    }

    @ViewBuilder private func block(_ block: PlusMenu.Block) -> some View {
        switch block {
        case .frequent: tiles(content.frequent)
        case .weight: ForgeLogWeightRow(lastKg: content.lastKg, weighedIn: $weighedIn)
        case .water: if hydrationEnabled { waterCounter }
        case .quickLog: ForgeQuickLogCard()
        case .counter: ForgeRepCounterCard()
        case .workout, .fast, .journal: EmptyView()
        }
    }

    /// Two in a row, so the words keep their room at large text sizes.
    private func tiles(_ entries: [PlusSheet.EntryName]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
            ForEach(entries) { entry in
                Button { pick(entry.id) } label: {
                    HStack(spacing: 10) {
                        mark(entry.id)
                        Text(verbatim: entry.title)
                            .font(ForgeFont.rowLabel)
                            .foregroundStyle(ForgeColor.text)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous).fill(ForgeColor.card))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func wideRow(_ entry: PlusMenu.Entry, title: String) -> some View {
        Button { pick(entry) } label: {
            HStack(spacing: 12) {
                mark(entry)
                Text(verbatim: title).font(ForgeFont.text(.body, .semibold)).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.tertiary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 40)
            .forgeCard(radius: ForgeRadius.card, padding: 12)
        }
        .buttonStyle(.plainRow)
    }

    private func mark(_ entry: PlusMenu.Entry) -> some View {
        Image(systemName: entry.symbol)
            .font(.system(.title3, weight: .semibold))
            .foregroundStyle(MenuHues.color(entry.hue, enabled: colouredIcons))
            .frame(minWidth: 28)
            .accessibilityHidden(true)
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { withAnimation(.snappy) { showsMore.toggle() } } label: {
                HStack(spacing: 8) {
                    Text("More").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down").font(.system(.footnote, weight: .semibold))
                        .foregroundStyle(ForgeColor.secondary)
                        .rotationEffect(.degrees(showsMore ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsMore ? Text("Expanded") : Text("Collapsed"))
            if showsMore { tiles(content.more) }
            if !fastNoteOnTop { fastNoteLine }
        }
    }

    @ViewBuilder private var fastNoteLine: some View {
        if let fastNote {
            Label { Text(verbatim: fastNote) } icon: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive)
            }
            .font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
        }
    }

    private var coachRow: some View {
        HStack(spacing: 8) {
            coachButton(.coachWrite, "Write", "bubble.left.fill")
            coachButton(.coachSpeak, "Speak", "mic.fill")
            if acceptsPhotos {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    coachIcon("Photo", "camera.fill")
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Log with the coach"))
            }
        }
    }

    private var sets: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your sets").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                .accessibilityAddTraits(.isHeader)
            FlowRows(spacing: 8) {
                ForEach(stacks, id: \.id) { stack in
                    Button { Task { await apply(stack) } } label: {
                        HStack(spacing: 8) {
                            Image(systemName: appliedStack == stack.id ? "checkmark.circle.fill" : "square.stack.fill")
                                .font(.system(.subheadline, weight: .semibold))
                                .foregroundStyle(ForgeColor.accent)
                            Text(verbatim: stack.name)
                                .font(ForgeFont.text(.callout, .medium))
                                .foregroundStyle(ForgeColor.text)
                        }
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(ForgeColor.fill))
                    }
                    .buttonStyle(.plain)
                    .disabled(appliedStack == stack.id)
                }
            }
        }
    }

    // MARK: Doing

    /// Enters the set's entries for today at the current time.
    private func apply(_ stack: JournalStack) async {
        guard let store = await repo.storeHandle() else { return }
        let day = JournalBookModel.today
        try? await JournalBook.apply(stack: stack, store: store, day: day, minuteOfDay: JournalBookModel.minuteNow())
        repo.journalWritten(day: day)
        appliedStack = stack.id
    }

    private func pick(_ entry: PlusMenu.Entry) {
        guard entry != .fasting else {
            // Starting or ending a fast is no entry to log again, and it needs no page: the sheet does it and says so.
            let onTop = !content.more.contains { $0.id == .fasting }
            Task {
                let ending = fasting.running != nil
                await fasting.toggle(repo: repo)
                withAnimation(.smooth) {
                    fastNoteOnTop = onTop
                    fastNote = ending ? String(localized: "Fast ended") : String(localized: "Fast started. Nutrition shows the clock.")
                }
            }
            return
        }
        lastItemID = entry.rawValue
        onPick(.entry(entry))
    }

    /// The names the sheet remembered before 2026-12-26, as today's entries.
    static func known(_ id: String) -> String {
        ["workout": "addWorkout", "bloodPressure": "healthRecords", "records": "healthRecords", "liveHR": "liveHeartRate"][id] ?? id
    }

    /// The entry logged last, when it stands under "More": someone who logs the same thing every day keeps it one tap away.
    private func againRow(_ entry: PlusSheet.EntryName) -> some View {
        Button { pick(entry.id) } label: {
            HStack(spacing: 12) {
                mark(entry.id)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Log again").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    Text(verbatim: entry.title).font(ForgeFont.text(.body, .semibold)).foregroundStyle(ForgeColor.text)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.clockwise").foregroundStyle(ForgeColor.tertiary).accessibilityHidden(true)
            }
            .frame(minHeight: 40)
            .forgeCard(radius: ForgeRadius.card, padding: 12)
        }
        .buttonStyle(.plainRow)
    }

    /// Water counted in place: the day's total and two taps that add a cup or a bottle, the same amounts and
    /// the same store the water page logs through.
    private var waterCounter: some View {
        HStack(spacing: 12) {
            Image(systemName: "drop.fill")
                .font(.system(.body, weight: .semibold))
                .foregroundStyle(StrandPalette.metricCyan)
                .frame(width: 40, height: 40)
                .background(Circle().fill(StrandPalette.metricCyan.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text("Water today").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                Text(verbatim: waterText)
                    .font(ForgeFont.text(.body, .semibold)).monospacedDigit().foregroundStyle(ForgeColor.text)
                    .contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            addWater("+ Cup", ml: HydrationStore.localCupML)
            addWater("+ Bottle", ml: WaterText.units.bottleMl)
        }
        .frame(minHeight: 52)
        .forgeCard(radius: ForgeRadius.card, padding: 12)
    }

    /// As the water tile writes it: the goal's figure only once the goal is reached.
    private var waterText: String {
        let figure = WaterText.units.total(waterML ?? 0, of: Double(repo.hydrationGoalML(profileSex: profile.sex)))
        return WaterText.text(figure)
    }

    private func addWater(_ title: LocalizedStringKey, ml: Int) -> some View {
        Button {
            Task {
                // Read back the combined total, the figure shown before the tap (imported water included).
                await repo.logHydration(amountMl: ml)
                let total = await repo.hydrationTotal(day: Repository.logicalDayKey(Date()))
                withAnimation(.smooth) { waterML = total }
            }
        } label: {
            Text(title).font(ForgeFont.rowLabel)
                .foregroundStyle(StrandPalette.metricCyan)
                .padding(.horizontal, 12).frame(minHeight: 36)
                .background(Capsule().fill(StrandPalette.metricCyan.opacity(0.14)))
                .tapArea(4)
        }
        .buttonStyle(.plain)
    }

    private func coachButton(_ choice: ForgeLogChoice, _ title: LocalizedStringKey, _ image: String) -> some View {
        Button { onPick(choice) } label: { coachIcon(title, image) }
            .buttonStyle(.plain)
            .accessibilityHint(Text("Log with the coach"))
    }

    private func coachIcon(_ title: LocalizedStringKey, _ image: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: image).font(.system(.footnote, weight: .semibold)).foregroundStyle(ForgeColor.accent)
                .accessibilityHidden(true)
            Text(title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(Capsule().fill(ForgeColor.fill))
        .contentShape(Capsule())
    }

    /// Scales the picked photo down (long side 1024 pt) before it is encoded, so a full-resolution image
    /// is never sent.
    private func handlePhoto(_ item: PhotosPickerItem?) async {
        guard let item, let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        let longSide = max(image.size.width, image.size.height)
        let scale = min(1, 1024 / max(longSide, 1))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let scaled = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        guard let png = scaled.pngData() else { return }
        photoItem = nil
        onPick(.coachPhoto(png.base64EncodedString()))
    }
}

extension PlusMenu.Entry {
    var symbol: String {
        switch self {
        case .startWorkout: return "figure.run"
        case .food: return "fork.knife"
        case .drink: return "drop.fill"
        case .journal: return "book.fill"
        case .addWorkout: return "calendar.badge.plus"
        case .counter: return "plus.circle"
        case .sleep: return "moon.fill"
        case .fasting: return "timer"
        case .status: return "bandage.fill"
        case .healthRecords: return "testtube.2"
        case .breathe: return "wind"
        case .liveHeartRate: return "waveform.path.ecg"
        }
    }

    /// Its topic's hue, or a free one where the sheet already shows that colour (menu colours, 2026-12-18). Purple and
    /// indigo belong to the journal and the sleep, so the lab values take pink.
    var hue: AppleInspiredColorRole {
        switch self {
        case .startWorkout: return MenuTopic.training.role
        case .food: return MenuTopic.food.role
        case .drink: return MenuTopic.water.role
        case .journal: return MenuTopic.journal.role
        case .addWorkout: return .yellow
        case .counter: return .blue
        case .sleep: return MenuTopic.sleep.role
        case .fasting: return .mint
        case .status: return MenuTopic.neutral.role
        case .healthRecords: return .pink
        case .breathe: return .cyan
        case .liveHeartRate: return MenuTopic.heart.role
        }
    }
}

/// The weight as a number in the wearer's own unit, typed in the plus sheet itself (owner, 2026-12-26: at most two taps).
/// It starts from the last weigh-in and from today; the day is one tap away. A note or a water mark opens the weight page's
/// own form. What was saved is said at once and can be taken back right there.
struct ForgeLogWeightRow: View {
    let lastKg: Double?
    /// True while a weigh-in of today, saved here, stands: the line that asked for it goes.
    @Binding var weighedIn: Bool
    @WatchedRepository() private var repo: Repository
    @EnvironmentObject private var profile: ProfileStore
    @AppStorage(UnitPrefs.systemKey) private var unitSystemRaw = UnitSystem.metric.rawValue
    @AppStorage(AppleInspiredColorsPrefs.enabledKey) private var colouredIcons = AppleInspiredColorsPrefs.defaultEnabled
    @State private var text = ""
    @State private var saved: BodyWeightRow?
    /// Another day than today; the time of day stays now's.
    @State private var day: Date?
    @State private var picksDay = false
    @State private var failed = false
    @State private var saving = false
    @State private var draft: WeightLogDraft?
    @FocusState private var focused: Bool

    private var units: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
    private var kg: Double? { WeightLogSheet.kilograms(text, units: units) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "scalemass.fill")
                    .font(.system(.title3, weight: .semibold))
                    .foregroundStyle(MenuHues.color(MenuTopic.body.role, enabled: colouredIcons))
                    .frame(minWidth: 28)
                    .accessibilityHidden(true)
                Text("Weight").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).accessibilityHidden(true)
                Spacer(minLength: 8)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    TextField("0", text: $text)
                        .keyboardType(.decimalPad)
                        .focused($focused)
                        .multilineTextAlignment(.trailing)
                        .font(ForgeFont.text(.title3, .semibold)).monospacedDigit()
                        .foregroundStyle(ForgeColor.text)
                        .fixedSize()
                        .accessibilityLabel(Text("Weight"))
                    Text(verbatim: UnitFormatter.massUnit(units)).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
                .contentShape(Rectangle())
                .onTapGesture { focused = true }
                Button { Task { await save() } } label: {
                    Text("Save").font(ForgeFont.rowLabel).foregroundStyle(kg == nil ? ForgeColor.tertiary : ForgeColor.accent)
                        .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(kg == nil || saving)
            }
            HStack(spacing: 8) {
                if failed {
                    Text("Not saved. Try again.").foregroundStyle(StrandPalette.statusWarningForeground)
                } else if !text.isEmpty, kg == nil {
                    Text(verbatim: WeightLogSheet.rangeText(units)).foregroundStyle(StrandPalette.statusWarningForeground)
                } else if let saved {
                    Label { Text("Logged: \(UnitFormatter.massFromKilograms(saved.weightKg, system: units))") } icon: {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive)
                    }
                    .foregroundStyle(ForgeColor.text)
                    link("Undo") { Task { await undo(saved) } }
                }
                Spacer(minLength: 8)
                if saved == nil {
                    Button { withAnimation(.snappy) { picksDay.toggle() } } label: {
                        pill(Text(verbatim: dayName))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Day: \(dayName)"))
                    .accessibilityHint(Text("Changes the day of the weigh-in"))
                    link("Add a note") { draft = WeightLogDraft(seedKg: kg ?? lastKg ?? profile.weightKg, at: at) }
                }
            }
            .font(ForgeFont.caption)
            if picksDay {
                DatePicker("Day", selection: Binding(get: { day ?? Date() }, set: { picked in
                    day = Calendar.current.isDateInToday(picked) ? nil : picked
                    withAnimation(.snappy) { picksDay = false }
                }), in: ...Date(), displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            }
        }
        .forgeCard(radius: ForgeRadius.card, padding: 12)
        .onAppear { seed(lastKg) }
        // The old number is selected as the field opens, so typing replaces it.
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            if focused, let field = note.object as? UITextField { field.selectAll(nil) }
        }
        // Typing after a save starts another weigh-in.
        .onChange(of: focused) { _, typing in if typing { saved = nil } }
        .onChange(of: lastKg) { _, kg in seed(kg) }
        .sheet(item: $draft) { draft in
            WeightLogSheet(draft: draft, unitSystem: units, onSave: { kg, at, note, mark in
                await store(kg: kg, at: at, note: note, mark: mark)
            }, onDelete: nil)
        }
    }

    private var dayName: String {
        guard let day else { return String(localized: "Today") }
        return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).locale(AppLanguage.activeLocale))
    }

    /// The chosen day at this time of day, never in the future.
    private var at: Date {
        guard let day else { return Date() }
        let time = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return min(Date(), Calendar.current.date(bySettingHour: time.hour ?? 12, minute: time.minute ?? 0, second: 0, of: day) ?? day)
    }

    private func link(_ title: LocalizedStringKey, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { pill(Text(title)) }.buttonStyle(.plain)
    }

    /// A quiet capsule 32 points tall in a 44 point target: as bare 12 point words these did not read as buttons.
    private func pill(_ text: Text) -> some View {
        text.font(ForgeFont.footnoteStrong).foregroundStyle(ForgeColor.accent)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(Capsule().fill(ForgeColor.fill))
            .frame(minHeight: 44).contentShape(Rectangle())
    }

    /// The last weigh-in stands in the field until the wearer types; a value they are typing is never replaced.
    private func seed(_ kg: Double?) {
        guard !focused, saved == nil, let kg else { return }
        text = WeightLogSheet.fieldText(kg, units: units)
    }

    private func save() async {
        guard let kg else { return }
        focused = false
        await store(kg: kg, at: at, note: nil, mark: nil)
    }

    private func store(kg: Double, at: Date, note: String?, mark: BodyWeightRow.WaterMark?) async {
        saving = true
        defer { saving = false }
        let row = await repo.logWeight(kg: kg, at: at, note: note, source: .manual, waterMark: mark)
        failed = row == nil
        guard row != nil else { return }
        await repo.reconcileProfileWeight(profile)
        withAnimation(.smooth) {
            saved = row
            picksDay = false
            weighedIn = Calendar.current.isDateInToday(at)
        }
        text = WeightLogSheet.fieldText(kg, units: units)
    }

    /// Takes the weigh-in back: the row, the line that asked for it and the old number are there again.
    private func undo(_ row: BodyWeightRow) async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        guard await repo.deleteWeight(id: row.id) else { failed = true; return }
        await repo.reconcileProfileWeight(profile)
        withAnimation(.smooth) { saved = nil; weighedIn = false }
        seed(lastKg)
    }
}

/// Lays chips out left to right and wraps them onto further rows.
struct FlowRows: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowHeight: CGFloat = 0, maxX: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width { x = 0; y += rowHeight + spacing; rowHeight = 0 }
            x += size.width + spacing
            maxX = max(maxX, x - spacing)
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX { x = bounds.minX; y += rowHeight + spacing; rowHeight = 0 }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
#endif
