#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining

/// Planning a route: the map above, what the route comes to and its few choices below. While a point is chosen its actions stand in that place.
///
/// Analysis migration required: no.
struct PlanRoutePage: View {
    /// What happens with the saved route beside closing the page.
    private let onSaved: (PlannedRoute) -> Void
    @State private var model: PlanRouteModel
    @State private var target: PlanRouteMap.Target?
    @State private var answer: WhereIAm.Answer?
    @State private var isLocating = false
    @State private var isSaving = false
    @State private var locator = WhereIAm()
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    init(id: String? = nil, family: PlannedDay.Family? = nil, shape: RoutePlan.Shape = .oneWay, onSaved: @escaping (PlannedRoute) -> Void = { _ in }) {
        self.onSaved = onSaved
        _model = State(initialValue: PlanRouteModel.open(id, family: family, shape: shape))
    }

    var body: some View {
        GeometryReader { room in
            VStack(spacing: 0) {
                PlanRouteMap(model: model, target: target, onLocate: locate)
                    .frame(height: room.size.height * 0.56)
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if let i = model.chosen { PlanRoutePoint(model: model, index: i) { split(at: i) } } else { PlanRouteFigures(model: model) }
                        if let answer { WhereIAmNote(answer: answer, instead: String(localized: "Move the map to your start.")) }
                        if model.chosen == nil { PlanRouteChoices(model: model) }
                        if let refusal = model.refusal { note(refusal) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, ForgeSpacing.gutterDetail).padding(.vertical, 16)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .background(ForgeBackground(tab: .training))
        .navigationTitle(Text(verbatim: model.id == nil ? AppPages.title(.planRoute) : String(localized: "Change the route")))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save).disabled(!model.canSave || isSaving)
            }
        }
        .sheet(isPresented: $model.asks) { PlanRouteConsent { yes in model.use(apple: yes) } }
        .task { await model.open(repo) }
        .task(id: model.plan.family) { await model.readPace(repo) }
        .strandHaptic(.light, trigger: model.plan.points.count)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
    }

    private func locate() {
        guard !isLocating else { return }
        isLocating = true
        Task {
            let got = await locator.ask()
            isLocating = false
            if case .here(let place) = got {
                answer = nil
                target = .init(place: place)
            } else {
                answer = got
            }
        }
    }

    private func split(at i: Int) {
        isSaving = true
        Task {
            let isDone = await model.split(at: i, repo)
            isSaving = false
            if isDone { dismiss() }
        }
    }

    private func save() {
        isSaving = true
        Task {
            let saved = await model.save(repo)
            isSaving = false
            guard let saved else { return }
            onSaved(saved)
            dismiss()
        }
    }
}

/// How far, how long and how much up, with what is to be known about the line. Before the first point: what to do.
struct PlanRouteFigures: View {
    let model: PlanRouteModel
    @FollowsSettings(UnitPrefs.distanceSystemKey, UnitPrefs.systemKey) private var followed

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.plan.points.count < 2 {
                Text(model.plan.points.isEmpty ? "Tap the map to set your start." : "Tap where you want to go next.")
                    .font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text)
                Text("Tap a point to move or delete it.").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 16) { distance; more }
                    VStack(alignment: .leading, spacing: 4) { distance; more }
                }
                .accessibilityElement(children: .combine)
                ForEach(notes, id: \.self) { text in
                    Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(ForgeColor.secondary)
                }
                if model.plan.usesMapData { Text(verbatim: RouteCredits.line.words).font(ForgeFont.micro).foregroundStyle(ForgeColor.secondary) }
                if model.isUnreachable {
                    ForgeStateLine(.empty(String(localized: "Apple Maps did not answer. The rest is straight lines for now."),
                                          step: (String(localized: "Try again"), model.again)))
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var distance: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(verbatim: RaceUnits.distance(model.plan.meters)).font(ForgeFont.figure(32)).foregroundStyle(ForgeColor.text)
            if model.isFinding { ProgressView().controlSize(.small).accessibilityLabel(Text("Looking for the way")) }
        }
    }

    private var more: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let seconds = model.plan.pacing(model.pace)?.seconds {
                Text("About \(DurationText.words(seconds / 60))").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
            }
            Text(verbatim: ShownWay.climbWords(aboutM: RoutePlanText.climbAboutM(model.plan.climb))).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
        }
    }

    private var notes: [String] {
        // While it is still looked for, a straight piece is no news.
        var out: [String] = model.isFinding ? [] : RoutePlanText.notes(model.plan).map(\.words)
        if model.ridesOnFootways { out.append(String(localized: "The line follows ways for walking. Check whether you may ride there.")) }
        out.append((model.pace == nil ? RoutePlanText.paceUnknown : RoutePlanText.paceMethod).words)
        return out
    }
}

/// The shape, the sport, the name and where the ways come from.
struct PlanRouteChoices: View {
    @Bindable var model: PlanRouteModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            WaysChipRow(label: String(localized: "Shape"), items: RoutePlan.Shape.allCases.map { .init(id: $0.rawValue, title: RoutePlanText.shape($0).words) },
                        chosen: model.plan.shape.rawValue) { id in if let shape = RoutePlan.Shape(rawValue: id) { model.edit(.shape(shape)) } }
            WaysChipRow(label: String(localized: "Sport"), items: RoutePlan.families.map { .init(id: $0.rawValue, title: StudioKind.name($0)) },
                        chosen: model.plan.family.rawValue) { id in if let family = PlannedDay.Family(rawValue: id) { model.edit(.family(family)) } }
            ForgeGroup {
                TextField("Name", text: $model.name, prompt: Text("Name, if you like")).font(ForgeFont.text(.body)).textInputAutocapitalization(.sentences)
                    .submitLabel(.done).padding(.horizontal, 16).frame(minHeight: 48)
                if model.plan.canReverse {
                    ForgeRowDivider(inset: 16)
                    Button { model.edit(.reverse) } label: {
                        ForgeRow(systemImage: "arrow.left.arrow.right", tint: ForgeColor.trainingAccent, title: String(localized: "Turn the direction around"), showsChevron: false, plainMark: true)
                    }
                    .buttonStyle(.plain)
                }
                if model.hasMapData {
                    ForgeRowDivider(inset: 16)
                    ForgeToggleRow(title: LocalizedStringKey(RoutePlanText.avoidSteep.key), isOn: Binding(get: { model.plan.avoidsSteep }, set: { model.edit(.avoidSteep($0)) }))
                        .padding(.horizontal, 16)
                }
                if !model.hasMapData {
                    ForgeRowDivider(inset: 16)
                    ForgeToggleRow(title: LocalizedStringKey("Follow paths with Apple Maps"), isOn: Binding(get: { model.usesApple }, set: { model.turn(apple: $0) }))
                        .padding(.horizontal, 16)
                }
            }
        }
    }
}

/// What can be done with the chosen point.
struct PlanRoutePoint: View {
    let model: PlanRouteModel
    let index: Int
    let onSplit: () -> Void
    @State private var asksSplit = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Point \(index + 1)").font(ForgeFont.cardTitle).foregroundStyle(ForgeColor.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Done") { model.choose(nil) }.font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
            }
            if model.tap != .add {
                Text(model.tap == .move(index) ? "Tap the new place on the map." : "Tap where the new point goes.")
                    .font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            ForgeGroup {
                row("arrow.up.and.down.and.arrow.left.and.right", String(localized: "Move"), isOn: model.tap == .move(index)) { model.wait(for: .move(index)) }
                ForgeRowDivider(inset: 56)
                row("plus", String(localized: "Add a point after it"), isOn: model.tap == .insert(index)) { model.wait(for: .insert(index)) }
                    .disabled(model.plan.isFull)
                ForgeRowDivider(inset: 56)
                if model.plan.canSplit(at: index) {
                    row("scissors", String(localized: "Cut the route in two here"), isOn: false) { asksSplit = true }
                        .disabled(!model.canSave)
                        .confirmationDialog("Cut the route in two here", isPresented: $asksSplit, titleVisibility: .visible) {
                            Button("Save both parts", action: onSplit)
                            Button("Cancel", role: .cancel) {}
                        } message: { Text("Both parts are saved as routes of their own. A route you saved before stays as it is.") }
                    ForgeRowDivider(inset: 56)
                }
                row("trash", String(localized: "Delete"), tint: ForgeColor.destructive, isOn: false, action: model.removeChosen)
            }
        }
    }

    private func row(_ symbol: String, _ title: String, tint: Color = ForgeColor.trainingAccent, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ForgeRow(systemImage: isOn ? "hand.tap" : symbol, tint: tint, title: title, showsChevron: false, plainMark: true)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
#endif
