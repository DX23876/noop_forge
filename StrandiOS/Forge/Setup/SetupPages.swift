#if os(iOS)
import StrandAnalytics
import StrandCore
import StrandDesign
import StrandTraining
import SwiftUI

// The pages of the setup the phone alone has: figure, goal, training, look, values and the end. Which of them come and
// in which order is `SetupFlow`, their words are `SetupText`; Android draws the same pages (`SetupPages.kt`). Every tap is
// kept at once in the store the app itself reads: goals in `OnboardingPriorities`, training in `SetupAnswers` and the
// equipment selection, the look in the theme store, the figure in its own setting.
//
// Analysis migration required: no. Presentation only.

// MARK: - The figure as the guide

/// Who helps through the setup. Kept beside the wizard, because a look tried on the way builds the wizard again.
enum SetupGuide {
    static var last: Figure.Person?

    /// Who says the line of a page, and what it does meanwhile.
    struct Stand: Equatable {
        let who: Figure.Person
        let gesture: Figure.Gesture
    }
}

private struct SetupGuideKey: EnvironmentKey { static let defaultValue: SetupGuide.Stand? = nil }

extension EnvironmentValues {
    /// The figure that says a page's line, nil for nobody.
    var setupGuide: SetupGuide.Stand? {
        get { self[SetupGuideKey.self] }
        set { self[SetupGuideKey.self] = newValue }
    }
}

/// Reads who was chosen earlier and whether anybody was asked, without a place on the page.
struct SetupFigureReader: View {
    @EnvironmentObject private var repo: Repository
    let onRead: (Figure.Person?, Bool) -> Void

    var body: some View {
        Color.clear
            .accessibilityHidden(true)
            .task {
                guard let store = await repo.storeHandle(), let answer = try? await Figure.answer(store) else { return }
                let who = (try? await Figure.person(store)) ?? nil
                guard !Task.isCancelled else { return }
                SetupGuide.last = who
                onRead(who, answer == .yes || answer == .no)
            }
    }
}

/// The figure with the page's line in a bubble beside it. It plays its gesture as the page opens and again after a tap; with
/// Reduce Motion it only shows the picture, and at accessibility sizes the words have the row to themselves.
struct SetupGuideLine: View {
    let who: Figure.Person
    let gesture: Figure.Gesture
    var tall: CGFloat = 92
    let text: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var turn = 1
    @State private var onScreen = true

    /// Room for raised arms and what it holds.
    private var wide: CGFloat { (tall * 0.62).rounded() }

    var body: some View {
        let scene = who.scene(gesture)
        HStack(alignment: .bottom, spacing: 8) {
            if !typeSize.isAccessibilitySize {
                FigureStage(person: who, outfit: nil, still: scene.rests(moving: TodayFigure.shared.moves && who.hasClips),
                            act: FigureAct(what: .gesture, turn: turn, scene: scene),
                            moves: TodayFigure.shared.moves && onScreen, tall: tall, onDone: { _ in })
                    .frame(width: wide, height: tall)
                    .contentShape(Rectangle())
                    .onTapGesture { turn += 1 }
                    .forgeTracksOnScreen($onScreen)
            }
            Text(verbatim: text)
                .font(ForgeFont.body)
                .foregroundStyle(ForgeColor.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(ForgeColor.card, in: UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 4,
                                                                        bottomTrailingRadius: 16, topTrailingRadius: 16,
                                                                        style: .continuous))
                .padding(.bottom, 16)
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: who.name + ": " + text))
    }
}

struct SetupFigurePage: View {
    @EnvironmentObject private var repo: Repository
    @Binding var chosen: Figure.Person?
    @Binding var answered: Bool
    @State private var failed = false
    @State private var saving: Task<Void, Never>?

    var body: some View {
        StepShell(title: SetupText.title(.figure), subtitle: SetupText.line(.figure)) {
            VStack(spacing: 24) {
                VStack(spacing: 12) {
                    FigureChoices(chosen: answered ? chosen : nil, ring: SetupAccent.fill) { choose($0) }
                    nobody
                }
                .padding(12)
                .background(ForgeCardSurface(radius: ForgeRadius.card))
                if answered, let chosen {
                    SetupGuideLine(who: chosen, gesture: SetupStep.figure.gesture, tall: 148, text: SetupText.greeting(chosen))
                        .id(chosen)
                        .transition(.opacity)
                }
                if failed {
                    Text("This could not be saved. Try again.").font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
            }
        }
        .strandHaptic(.selection, trigger: chosen)
    }

    /// The no, as wide as the three together and as easy to choose.
    private var nobody: some View {
        let isOn = answered && chosen == nil
        return Button { choose(nil) } label: {
            Text(verbatim: SetupText.noFigure).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).fill(ForgeColor.fill))
                .overlay { RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).strokeBorder(SetupAccent.fill, lineWidth: isOn ? 2 : 0) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The last tap counts: one save after another, so a quick change of mind never ends on the first one.
    private func choose(_ who: Figure.Person?) {
        withAnimation(StrandMotion.gentle) { chosen = who; answered = true }
        SetupGuide.last = who
        let before = saving
        saving = Task {
            await before?.value
            failed = await !TodayFigure.shared.choose(who, repo)
        }
    }
}

// MARK: - A choice with a photo

/// The one accent of the setup, whatever theme is chosen on its design page: the ember of its buttons and its progress.
enum SetupAccent {
    static let fill = StrandPalette.forgeEmber
    static let on = StrandPalette.forgeOnEmber
}

enum SetupPhotos {
    /// A tile or card whose photo is missing shows the calm card surface instead of an empty frame.
    static func exists(_ photo: String) -> Bool { UIImage(named: "setupPhoto_" + photo) != nil }

    /// Whose picture stands on a page: the wearer's own sex, nil where the profile does not say.
    static var person: MedalSeries.Person? {
        let d = UserDefaults.standard
        return MedalSeries.Person(sex: d.string(forKey: "profile.sex") ?? "", bodyFormulaSex: d.string(forKey: "profile.bodyFormulaSex") ?? "")
    }
}

/// One answer as a photo with its words on it. The words decide the height, so large type makes the picture taller.
private struct SetupPhotoTile: View {
    let photo: String
    let title: String
    var line: String?
    var minHeight: CGFloat = 164
    /// Its place among several picks; nil shows a tick instead.
    var rank: Int?
    let on: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
        let pictured = SetupPhotos.exists(photo)
        let ink = pictured ? Color.white : ForgeColor.text  // theme-ok: on a photo
        let quiet = pictured ? ink.opacity(0.9) : ForgeColor.secondary
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Spacer(minLength: 0)
                    SetupMark(on: on, rank: rank, ring: pictured ? ink.opacity(0.85) : ForgeColor.tertiary)
                }
                Spacer(minLength: 32)
                Text(verbatim: title).font(ForgeFont.cardTitle).foregroundStyle(ink)
                if let line {
                    Text(verbatim: line).font(ForgeFont.caption).foregroundStyle(quiet)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if pictured { picture } else { ForgeCardSurface(radius: ForgeRadius.card) }
            }
            .clipShape(shape)
            .overlay(shape.strokeBorder(SetupAccent.fill, lineWidth: on ? 3 : 0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: [title, line].compactMap { $0 }.joined(separator: ". ")))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var picture: some View {
        Color.black.overlay {  // theme-ok: on a photo
            Image("setupPhoto_" + photo).resizable().scaledToFill()
        }
        .overlay {
            LinearGradient(stops: [.init(color: .clear, location: 0.25), .init(color: .black.opacity(0.72), location: 0.72),  // theme-ok: on a photo
                                   .init(color: .black.opacity(0.84), location: 1)], startPoint: .top, endPoint: .bottom)  // theme-ok: on a photo
        }
    }
}

/// The mark of a choice: its rank or a tick in the accent, an empty ring while it is not chosen.
private struct SetupMark: View {
    let on: Bool
    var rank: Int?
    var ring = ForgeColor.tertiary

    var body: some View {
        ZStack {
            Circle().fill(SetupAccent.fill).opacity(on ? 1 : 0)
            Circle().strokeBorder(ring, lineWidth: on ? 0 : 1.5)
            if on {
                Group {
                    if let rank { Text(verbatim: "\(rank)") } else { Image(systemName: "checkmark") }
                }
                .font(ForgeFont.rounded(13, .bold))
                .foregroundStyle(SetupAccent.on)
            }
        }
        .frame(width: 26, height: 26)
        .accessibilityHidden(true)
    }
}

/// Two photos side by side, one under the other with large type.
private struct SetupPhotoGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: () -> Content

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 12, content: content)
    }
}

// MARK: - Goal

struct SetupGoalPage: View {
    @FollowsSettings("profile.bodyFormulaSex", "profile.sex", "onboarding.todayLaid") private var followed
    /// In the order they were tapped, which is their rank.
    @Binding var picked: [OnboardingPackage]
    @ObservedObject private var today = ForgeTodayWidgetStore.shared

    var body: some View {
        let person = SetupPhotos.person
        StepShell(title: SetupText.title(.goal), subtitle: SetupText.line(.goal)) {
            VStack(spacing: 16) {
                SetupPhotoGrid {
                    ForEach(SetupText.leadGoals, id: \.self) { goal in
                        SetupPhotoTile(photo: SetupText.photo(goal, person: person) ?? "sleep", title: SetupText.goal(goal),
                                       rank: rank(goal), on: rank(goal) != nil) { toggle(goal) }
                            .accessibilityValue(Text(verbatim: rank(goal).map { "\($0)" } ?? ""))
                    }
                }
                VStack(spacing: 0) {
                    ForEach(SetupText.otherGoals, id: \.self) { goal in
                        if goal != SetupText.otherGoals.first { Divider().padding(.leading, 16) }
                        row(goal)
                    }
                }
                .background(ForgeCardSurface(radius: ForgeRadius.card))
                if !proposal.isEmpty { TodayProposalCard(titles: proposal) }
            }
        }
        .strandHaptic(.selection, trigger: picked)
    }

    /// What Today starts with, nothing once somebody arranged it themselves.
    private var proposal: [String] {
        guard !picked.isEmpty, let tiles = TodayStart.tiles(picked: picked, layout: today.tokens) else { return [] }
        return tiles.map(\.title)
    }

    private func rank(_ goal: OnboardingPackage) -> Int? { picked.firstIndex(of: goal).map { $0 + 1 } }

    private func toggle(_ goal: OnboardingPackage) {
        withAnimation(StrandMotion.gentle) {
            if let index = picked.firstIndex(of: goal) {
                picked.remove(at: index)
            } else if picked.count < OnboardingPackage.maxPicked {
                picked.append(goal)
            }
        }
    }

    private func row(_ goal: OnboardingPackage) -> some View {
        let on = rank(goal) != nil
        return Button { toggle(goal) } label: {
            HStack(spacing: 12) {
                Text(verbatim: SetupText.goal(goal)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                SetupMark(on: on, rank: rank(goal))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(verbatim: rank(goal).map { "\($0)" } ?? ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Training

struct SetupExperiencePage: View {
    @FollowsSettings("profile.bodyFormulaSex", "profile.sex") private var followed
    @Binding var answers: SetupAnswers

    var body: some View {
        let person = SetupPhotos.person
        StepShell(title: SetupText.title(.experience), subtitle: SetupText.line(.experience)) {
            SetupPhotoGrid {
                ForEach(TrainingExperience.allCases, id: \.self) { level in
                    let words = SetupText.experience(level)
                    SetupPhotoTile(photo: SetupText.photo(level, person: person), title: words.title, line: words.line, minHeight: 196,
                                   on: answers.trains == true && answers.experience == level) {
                        answers.experience = level
                        answers.trains = true
                    }
                }
                SetupPhotoTile(photo: SetupText.photo(nil, person: person), title: SetupText.noTraining, line: SetupText.noTrainingLine,
                               minHeight: 196, on: answers.trains == false) {
                    answers.experience = nil
                    answers.trains = false
                }
            }
        }
        .strandHaptic(.selection, trigger: answers)
    }
}

struct SetupDaysPage: View {
    @Binding var answers: SetupAnswers

    var body: some View {
        StepShell(title: SetupText.title(.trainingDays), subtitle: SetupText.line(.trainingDays)) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(SetupAnswers.dayOptions, id: \.self) { count in tile(count) }
            }
            .padding(.top, 8)
        }
        .strandHaptic(.selection, trigger: answers)
    }

    /// The number with a week of seven dots under it, as many of them filled.
    private func tile(_ count: Int) -> some View {
        let on = answers.days == count
        let shape = RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous)
        return Button { answers.days = count } label: {
            VStack(spacing: 12) {
                Text(verbatim: "\(count)").font(ForgeFont.figure(40)).foregroundStyle(ForgeColor.text)
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { day in
                        Circle().fill(day < count ? SetupAccent.fill : ForgeColor.fill).frame(width: 7, height: 7)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 116)
            .background(ForgeCardSurface(radius: ForgeRadius.card))
            .overlay(shape.strokeBorder(SetupAccent.fill, lineWidth: on ? 3 : 0))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: SetupText.days(count)))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

struct SetupPlacePage: View {
    @FollowsSettings("training.availableEquipment") private var followed
    @Binding var answers: SetupAnswers

    var body: some View {
        StepShell(title: SetupText.title(.equipment), subtitle: SetupText.line(.equipment)) {
            VStack(spacing: 12) {
                ForEach(SetupAnswers.Place.allCases, id: \.self) { place in
                    let words = SetupText.place(place)
                    SetupPhotoTile(photo: SetupText.photo(place), title: words.title, line: words.line, minHeight: 132,
                                   on: answers.place == place) {
                        withAnimation(StrandMotion.gentle) { change { $0.place = place } }
                    }
                    if place == .home, answers.place == .home { kit }
                }
            }
        }
        .strandHaptic(.selection, trigger: answers)
    }

    private var kit: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: SetupText.kit).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
            FlowLayout(spacing: 8) {
                ForEach(SetupAnswers.homeKit, id: \.self) { item in chip(item) }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
    }

    private func chip(_ item: String) -> some View {
        let has = answers.homeItems.contains(item)
        return Button {
            change { a in
                var items = a.homeItems
                if has { items.remove(item) } else { items.insert(item) }
                a.kit = SetupAnswers.homeKit.filter(items.contains)
            }
        } label: {
            Text(verbatim: TrainingDisplayNames.equipment(item))
                .font(ForgeFont.rowLabel)
                .foregroundStyle(has ? SetupAccent.on : ForgeColor.text)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(has ? SetupAccent.fill : ForgeColor.fill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(has ? .isSelected : [])
    }

    /// Keeps the answer and the equipment selection it stands for; one the wearer made themselves stays.
    private func change(_ edit: (inout SetupAnswers) -> Void) {
        var next = answers
        edit(&next)
        if let equipment = next.equipmentToStore(current: Array(TrainingPreferences.usualEquipment)) {
            TrainingPreferences.setEquipment(Set(equipment))
            next.writtenEquipment = equipment
        }
        answers = next
    }
}

// MARK: - The look

struct SetupDesignPage: View {
    @AppStorage(NoopVisualStyle.ForgeColorProfile.storageKey) private var selected = ""
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Read once for the seven tiles.
    @State private var facts = TodayPreviewFacts.current()

    var body: some View {
        StepShell(title: SetupText.title(.design), subtitle: SetupText.line(.design)) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 2 : 3), spacing: 16) {
                ForEach(ThemeCatalog.all, id: \.id) { theme in tile(theme) }
            }
        }
    }

    private func tile(_ theme: Theme) -> some View {
        let on = selected == theme.id
        return Button { choose(theme) } label: {
            VStack(spacing: 8) {
                TodayPreviewTile(theme: theme, facts: facts)
                    .overlay(RoundedRectangle(cornerRadius: ForgeRadius.inner, style: .continuous).strokeBorder(SetupAccent.fill, lineWidth: on ? 3 : 0))
                HStack(spacing: 4) {
                    if on { Image(systemName: "checkmark").foregroundStyle(SetupAccent.fill).accessibilityHidden(true) }
                    Text(verbatim: ForgeDesignPrefs.themeName(theme)).foregroundStyle(ForgeColor.text)
                }
                .font(ForgeFont.rowLabel)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: ForgeDesignPrefs.themeName(theme)))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The whole app takes the look at once, the setup with it: it is built again and comes back on this page.
    private func choose(_ theme: Theme) {
        guard selected != theme.id else { return }
        OnboardingAmbience.shared.keepThroughRepaint()
        UserThemeStore.shared.select(theme.id)
    }
}

// MARK: - The four values

struct SetupValuesPage: View {
    private enum Sheet: String, Identifiable {
        case accuracy, expectations
        var id: String { rawValue }
    }

    @State private var sheet: Sheet?
    /// Read again when the scores are renamed below, so the cards follow the choice at once.
    @State private var ownLanguage = ScoreNaming.inAppLanguage()

    var body: some View {
        StepShell(title: SetupText.title(.values), subtitle: SetupText.line(.values)) {
            VStack(spacing: 12) {
                ForEach(SetupValue.allCases, id: \.self) { value in SetupValueCard(value: value).id("\(value.rawValue)\(ownLanguage)") }
                Text(verbatim: SetupText.pastHelps).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 4)
                // Asked once, where the scores are introduced, and only where the language has words of its own for them.
                if ScoreNaming.translatedHere { ScoreNamesChoice(ownLanguage: $ownLanguage) }
                link(Text("What to expect")) { sheet = .expectations }
                link(Text(AccuracyText.onboardingLink)) { sheet = .accuracy }
            }
        }
        .sheet(item: $sheet) { shown in
            NavigationStack {
                switch shown {
                case .accuracy: AccuracyView(onClose: { sheet = nil })
                case .expectations:
                    ExpectationsStep()
                        .padding(.horizontal, 20)
                        .background(StrandPalette.surfaceBase.ignoresSafeArea())
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { sheet = nil } } }
                        .environment(\.setupGuide, nil)
                }
            }
        }
    }

    private func link(_ text: Text, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            text.font(ForgeFont.rowLabel).foregroundStyle(SetupAccent.fill.legibleText)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One value: a photo of the moment it is about, what it tells and when it is there for the first time.
private struct SetupValueCard: View {
    let value: SetupValue
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        layout {
            if SetupPhotos.exists(SetupText.photo(value)) {
                Color.clear
                    .frame(width: typeSize.isAccessibilitySize ? nil : 104)
                    .frame(minHeight: 120, maxHeight: typeSize.isAccessibilitySize ? 140 : .infinity)
                    .overlay { Image("setupPhoto_" + SetupText.photo(value)).resizable().scaledToFill() }
                    .clipped()
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: SetupText.name(value)).font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Text(verbatim: SetupText.tells(value)).font(ForgeFont.body).foregroundStyle(ForgeColor.text)
                Label { Text(verbatim: SetupText.appears(value)) } icon: { Image(systemName: "clock").accessibilityHidden(true) }
                    .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .background(ForgeCardSurface(radius: ForgeRadius.card))
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The end

/// The weekly goal the setup proposes, in the goals the app already has.
@MainActor
enum SetupWeeklyGoalStart {
    static func draft(picked: [OnboardingPackage], answers: SetupAnswers) -> (words: SetupWeeklyGoal.Proposal, goal: PeriodGoal)? {
        guard let words = SetupWeeklyGoal.proposal(lead: picked.first?.rawValue, answers: answers),
              let metric = PeriodMetric(rawValue: words.metric) else { return nil }
        let goal = PeriodGoal(metric: metric, period: .week, target: Double(words.target), threshold: metric.defaultThreshold)
        // A goal of the same kind is there already, or there is no room for one more.
        guard PeriodGoalStore.shared.canAdd(goal) == nil else { return nil }
        return (words, goal)
    }

    static func add(picked: [OnboardingPackage], answers: SetupAnswers) {
        guard let goal = draft(picked: picked, answers: answers)?.goal else { return }
        PeriodGoalStore.shared.commit(goal, today: Repository.localDayKey(Date()))
    }
}

/// The last page: one next step, and the first weekly goal to take along or leave.
struct SetupDonePage: View {
    let device: SetupDevice
    let connected: Bool
    let again: Bool
    let guide: Figure.Person?
    let picked: [OnboardingPackage]
    let answers: SetupAnswers
    @Binding var takesGoal: Bool
    @State private var appear = false

    var body: some View {
        let next = SetupText.next(device: device, connected: connected, again: again)
        StepShell {
            VStack(spacing: 32) {
                if let guide {
                    SetupGuideLine(who: guide, gesture: SetupStep.done.gesture, tall: 164, text: SetupText.farewell(guide))
                } else {
                    ForgeWelcomeMark(size: 104)
                }
                VStack(spacing: 12) {
                    Text(verbatim: next.title).font(ForgeFont.largeTitle).foregroundStyle(ForgeColor.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: next.line).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .frame(maxWidth: 420)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                if let goal = SetupWeeklyGoalStart.draft(picked: picked, answers: answers)?.words {
                    Toggle(isOn: $takesGoal) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: SetupText.weeklyGoal).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                            Text(verbatim: SetupText.weeklyGoal(goal)).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        }
                    }
                    .tint(SetupAccent.fill)
                    .padding(16)
                    .background(ForgeCardSurface(radius: ForgeRadius.card))
                }
            }
            .padding(.top, 32)
            .opacity(appear ? 1 : 0)
        }
        .onAppear { withAnimation(StrandMotion.hero) { appear = true } }
    }
}
#endif
