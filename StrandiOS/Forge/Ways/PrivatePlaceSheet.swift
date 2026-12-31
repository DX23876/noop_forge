#if os(iOS)
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// Marks a private place or changes one: the map under a circle that stands still, a name, how far around it is hidden.
struct PrivatePlaceSheet: View {
    @FollowsSettings private var followed
    struct Edited: Identifiable {
        let place: PrivacyPlace?
        var id: String { place?.id ?? "" }
    }

    let edited: Edited
    let onDone: () -> Void
    @State private var name: String
    @State private var radiusM: Double
    /// Where the circle stands; nil until the map was moved or the phone was asked.
    @State private var middle: RouteFix?
    /// Where the map is sent to.
    @State private var target: RouteFix?
    /// The wearer put the circle there: moved the map, asked for here, or is changing a place they marked.
    @State private var isChosen: Bool
    @State private var answer: WhereIAm.Answer?
    @State private var finder = WhereIAm()
    @State private var isBusy = false
    @State private var refusal: String?
    @State private var asksDelete = false
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    init(edited: Edited, onDone: @escaping () -> Void) {
        self.edited = edited
        self.onDone = onDone
        let at = edited.place.map { RouteFix(lat: $0.lat, lon: $0.lon) }
        _name = State(initialValue: edited.place?.name ?? "")
        _radiusM = State(initialValue: edited.place?.radiusM ?? PrivacyPlace.usualRadiusM)
        _middle = State(initialValue: at)
        _target = State(initialValue: at)
        _isChosen = State(initialValue: at != nil)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PlacePicker(target: target, radiusM: radiusM, onMove: moved)
                    Text("Move the map until the circle lies on the place.").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Use where I am now", systemImage: "location", action: useHere)
                        .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent.legibleText)
                        .frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain).disabled(isBusy)
                    if let answer { WhereIAmNote(answer: answer, instead: String(localized: "Choose the place on the map.")) }
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Name", text: $name, prompt: Text("Home")).font(ForgeFont.text(.body)).textInputAutocapitalization(.sentences)
                            .frame(minHeight: 44)
                        Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Hidden within \(RaceUnits.distance(radiusM))").font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text).monospacedDigit()
                            Slider(value: $radiusM, in: PrivacyPlace.radii, step: 100) { Text("How far around it is hidden") }
                                .tint(ForgeColor.accent)
                                .accessibilityValue(Text(verbatim: RaceUnits.distance(radiusM)))
                        }
                    }
                    .forgeCard(radius: ForgeRadius.card, padding: 16)
                    if let refusal { Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
                    if edited.place != nil {
                        Button("Delete this place", role: .destructive) { asksDelete = true }
                            .font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.destructive).frame(minHeight: 44).contentShape(Rectangle()).buttonStyle(.plain)
                    }
                }
                .padding(ForgeSpacing.gutterDetail)
            }
            .background(ForgeColor.canvas.ignoresSafeArea())
            .navigationTitle(edited.place == nil ? Text("Add a place") : Text("Private place"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!isChosen || middle == nil || isBusy) }
            }
            .alert("Delete this place?", isPresented: $asksDelete) {
                Button("Delete", role: .destructive, action: delete)
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Pictures you share after this show the routes around it.")
            }
        }
        .interactiveDismissDisabled(isBusy)
        .task { await lookNearUsualWays() }
    }

    /// A new place starts where most ways lie, so that nobody begins with the whole continent.
    private func lookNearUsualWays() async {
        guard edited.place == nil, target == nil, let store = await repo.storeHandle() else { return }
        let page = try? await WayBook.page(store: store, detailM: 80, now: WaysClock.now, timeZone: .current)
        guard target == nil, let b = page?.map.usualBounds else { return }
        target = RouteFix(lat: (b[0] + b[2]) / 2, lon: (b[1] + b[3]) / 2)
    }

    private func moved(_ to: RouteFix) {
        middle = to
        // The map comes to rest a little beside where it was sent.
        if target.map({ RouteMatch.length([$0, to]) > 30 }) ?? true { isChosen = true }
    }

    private func useHere() {
        isBusy = true
        Task {
            let got = await finder.ask()
            answer = got
            if case .here(let fix) = got { target = fix; middle = fix; isChosen = true }
            isBusy = false
        }
    }

    private func save() {
        guard let middle else { return }
        write { store in
            _ = try await WayBook.savePlace(id: edited.place?.id, name: name, lat: middle.lat, lon: middle.lon, radiusM: radiusM, store: store, now: WaysClock.now)
        }
    }

    private func delete() {
        guard let id = edited.place?.id else { return }
        write { store in try await WayBook.deletePlace(id, store: store, now: WaysClock.now) }
    }

    private func write(_ change: @escaping (WhoopStore) async throws -> Void) {
        isBusy = true
        Task {
            defer { isBusy = false }
            do {
                guard let store = await repo.storeHandle() else { refusal = String(localized: "That was not saved. Try again."); return }
                try await change(store)
                onDone()
                dismiss()
            } catch let reason as WayBook.PlaceRefusal {
                refusal = WayText.refusal(reason).words
            } catch {
                refusal = String(localized: "That was not saved. Try again.")
            }
        }
    }
}
#endif
