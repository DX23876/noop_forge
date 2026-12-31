#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// What the three pages of the ready programmes read: the wearer's checks and kept days.
///
/// Analysis migration required: no.
enum MovementReading {
    /// Nil when the store could not be read. In a photo round the state named after `--demo-movement`.
    @MainActor static func book(_ repo: Repository) async -> MovementBook? {
        #if DEBUG
        if let demo = MovementShown.demo(PlanDemoStates.argument("--demo-movement"), today: today) { return demo }
        #endif
        guard let store = await repo.storeHandle() else { return nil }
        return await MovementBook.read(store)
    }

    static var today: String { Repository.localDayKey(Date()) }
}

/// Every ready programme in one place: mobility, stretching and core to play at once, and the strength plans to follow.
struct ForgeProgrammesPage: View {
    @WatchedRepository() private var repo: Repository
    @Environment(\.dynamicTypeSize) private var typeSize
    @StateObject private var hub = TrainingHubModel()
    @State private var page: MovementShown.Page?
    @State private var failed = false
    /// Empty for every kind.
    @State private var kind = ""
    @State private var length = "any"
    /// The strength plan that is being written.
    @State private var saving: String?
    @State private var notSaved = false
    @State private var opened: TrainingProgram?

    var body: some View {
        ForgePlainPage(title: AppPages.title(.programmes), tab: .training) {
            if let page {
                content(page)
            } else if failed {
                ForgeStateLine(.failed(retry: { Task { await load() } })).forgeCard(radius: ForgeRadius.card, padding: 16)
            } else {
                ForgeStateLine(.loading(lines: 4)).forgeCard(radius: ForgeRadius.card, padding: 16)
            }
        }
        // Runs again on the way back from a programme or the check.
        .task { await load() }
        .sheet(item: $opened) { program in
            NavigationStack { TrainingProgramDetailView(program: program, model: hub, presentedAsSheet: true).environmentObject(repo) }
        }
    }

    private func load() async {
        guard let book = await MovementReading.book(repo) else { failed = true; return }
        let today = MovementReading.today
        let person = MovementShown.person()
        // The exercise library is read for it the first time.
        let read = await Task.detached(priority: .userInitiated) { MovementShown.page(book, today: today, person: person) }.value
        guard !Task.isCancelled else { return }
        failed = false
        page = read
    }

    @ViewBuilder private func content(_ page: MovementShown.Page) -> some View {
        let cards = page.cards.filter { (kind.isEmpty || $0.kind == kind) && $0.lengths.contains(length) }
        let showsStrength = (kind.isEmpty || kind == "strength") && page.strengthLengths.contains(length)
        ForEach(ProgrammesPageBlock.allCases, id: \.self) { block($0, page, cards, showsStrength) }
    }

    /// The page's blocks stand in the core for both phones (`ProgrammesPageBlock`): no default here, so that none is left out.
    @ViewBuilder private func block(_ block: ProgrammesPageBlock, _ page: MovementShown.Page, _ cards: [MovementShown.Card],
                                    _ showsStrength: Bool) -> some View {
        // What fits and the check stand only while nothing is narrowed down.
        let whole = kind.isEmpty && length == "any"
        switch block {
        case .choices:
            VStack(alignment: .leading, spacing: 4) {
                chips(page.kinds, chosen: $kind)
                chips(page.lengths, chosen: $length)
            }
        case .suggestion:
            if whole, let fits = page.suggestion {
                section(page.suggestionTitle) { tile(fits, height: 168) }
            }
        case .check:
            if whole {
                ForgeGroup {
                    NavigationLink(value: ForgeRoute.movementCheck) {
                        ForgeRow(systemImage: AppPages.ID.movementCheck.symbol, tint: ForgeColor.trainingData, title: page.checkTitle,
                                 subtitle: page.checkLine, plainMark: true)
                    }
                }
                .buttonStyle(.plain)
            }
        case .kinds:
            ForEach(page.kinds.filter { k in cards.contains { $0.kind == k.id } }) { k in
                section(k.title) {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(cards.filter { $0.kind == k.id }) { tile($0, height: 148) }
                    }
                }
            }
        case .strength:
            if showsStrength { strength(page) }
        case .nothing:
            if cards.isEmpty, !showsStrength {
                Text(verbatim: page.nothing).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 12), count: typeSize.isAccessibilitySize ? 1 : 2)
    }

    private func chips(_ choices: [MovementShown.Choice], chosen: Binding<String>) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(choices) { c in
                    ForgeChoiceChip(title: c.title, isOn: chosen.wrappedValue == c.id, tint: ForgeColor.trainingAccent) { chosen.wrappedValue = c.id }
                }
            }
        }
        .scrollClipDisabled()
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: title).font(ForgeFont.section).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func tile(_ card: MovementShown.Card, height: CGFloat) -> some View {
        NavigationLink(value: ForgeRoute.programme(card.id)) { MovementTile(card: card, height: height) }
            .buttonStyle(StudioPressStyle())
    }

    private func strength(_ page: MovementShown.Page) -> some View {
        section(MovementText.strength.words) {
            ForgeGroup {
                ForEach(Array(page.strength.enumerated()), id: \.element.id) { index, plan in
                    if index > 0 { ForgeRowDivider(inset: 56) }
                    Button { pick(plan.id) } label: {
                        ForgeRow(systemImage: "dumbbell", tint: ForgeColor.trainingData, title: plan.title,
                                 subtitle: plan.line + "\n" + plan.summary, plainMark: true)
                            .overlay(alignment: .trailing) { if saving == plan.id { ProgressView().padding(.trailing, 16) } }
                    }
                    .buttonStyle(.plain)
                    .disabled(saving != nil)
                }
            }
            if notSaved {
                Text("The plan could not be saved.").font(ForgeFont.caption).foregroundStyle(ForgeColor.text)
            }
            Text("A plan you pick here rests until you follow it, and everything in it can be edited.")
                .font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Writes the plan as a resting one and opens it, as the list of ready-made plans does.
    private func pick(_ id: String) {
        guard saving == nil else { return }
        saving = id
        notSaved = false
        Task {
            defer { saving = nil }
            if !hub.loaded { await hub.load(repo: repo) }
            let templates = TrainingProgramCatalog.templates(exercises: hub.exercises)
            guard let template = templates.first(where: { $0.id == id }) else { notSaved = true; return }
            let made = template.make(Int(Date().timeIntervalSince1970), TrainingPreferences.weightStep(for: ["barbell"]))
            guard await hub.saveBuiltPlan(made.program, routines: made.routines, activate: false, repo: repo) else { notSaved = true; return }
            opened = made.program
        }
    }
}

/// A programme as its photo with the name and the minutes on it.
struct MovementTile: View {
    let card: MovementShown.Card
    let height: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: card.title).font(ForgeFont.calloutStrong).foregroundStyle(ForgeColor.onDarkPhoto)
            Text(verbatim: card.line).font(ForgeFont.caption).foregroundStyle(ForgeColor.onDarkPhotoSecondary)
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .bottomLeading)
        .background {
            GoalHeroImage(name: card.photo)
                .overlay {
                    LinearGradient(stops: [.init(color: .black.opacity(0), location: 0.25),
                                           .init(color: .black.opacity(0.8), location: 1)], startPoint: .top, endPoint: .bottom)
                }
        }
        .clipShape(RoundedRectangle(cornerRadius: ForgeRadius.card, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The programmes kept for today, on the Training tab under the start button.
struct MovementTodayRows: View {
    let rows: [MovementShown.Row]

    var body: some View {
        ForgeGroup {
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { ForgeRowDivider(inset: 56) }
                NavigationLink(value: ForgeRoute.programme(row.id)) {
                    ForgeRow(systemImage: AppPages.ID.programmes.symbol, tint: ForgeColor.trainingData, title: row.title,
                             subtitle: row.line, plainMark: true)
                }
                .buttonStyle(.plain)
            }
        }
    }
}
#endif
