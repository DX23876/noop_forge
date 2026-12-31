#if os(iOS)
import CoreLocation
import SwiftUI
import StrandCore
import StrandDesign
import StrandTraining
import WhoopStore

/// One stretch: its line, every time over it, and its name.
struct StretchPage: View {
    @FollowsSettings private var followed
    let history: StretchHistory
    /// Named, renamed or forgotten; the list reads itself again.
    let onChange: () -> Void
    @State private var asksName = false
    @State private var asksForget = false
    @State private var name = ""
    @State private var refusal: String?
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    private var stretch: RouteStretch { history.stretch }
    private var title: String { stretch.name ?? RouteText.foundName.words }

    var body: some View {
        ForgePlainPage(title: title, tab: .training) {
            ForgeWayMap(ways: [.init(id: stretch.id, lines: [stretch.line.map(\.coordinate)])], spoken: String(localized: "Map of the route: \(title)"))
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: RaceUnits.distance(stretch.meters)).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Text(verbatim: RouteText.passes(history.rows.count).words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
                if let since = RouteText.sincePrevious(history.secondsToPrevious) { Text(verbatim: since.words).font(ForgeFont.body).foregroundStyle(ForgeColor.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            if !history.rows.isEmpty {
                ForgeGroup {
                    ForEach(history.rows, id: \.startTs) { row in
                        if row.startTs != history.rows.first?.startTs { ForgeRowDivider(inset: 56) }
                        ForgeBoardRow(place: row.place <= 3 ? row.place : nil, title: StudioDateText.dayOfMonth(row.day), value: RunningText.clock(row.seconds),
                                      workout: ShownWay.Workout(sessionId: row.sessionId))
                    }
                }
            }
            if let refusal { Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
            ForgeGroup {
                Button { name = stretch.name ?? ""; asksName = true } label: {
                    ForgeRow(systemImage: "pencil", tint: ForgeColor.trainingAccent, title: stretch.name == nil ? String(localized: "Give it a name") : String(localized: "Rename"),
                             showsChevron: false, plainMark: true)
                }
                .buttonStyle(.plain)
                if stretch.name != nil {
                    ForgeRowDivider(inset: 56)
                    Button { asksForget = true } label: {
                        ForgeRow(systemImage: "trash", tint: ForgeColor.destructive, title: String(localized: "Remove this stretch"), showsChevron: false, plainMark: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .alert("Name of the stretch", isPresented: $asksName) {
            TextField("Name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Save") { change { _ = try await RouteBook.name(stretch, name, store: $0, now: WaysClock.now) } }
        }
        .alert("Remove this stretch?", isPresented: $asksForget) {
            Button("Remove", role: .destructive) { change { try await RouteBook.forget(stretch.id, store: $0) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your workouts stay. Only the name and the comparison go.")
        }
    }

    private func change(_ act: @escaping (WhoopStore) async throws -> Void) {
        Task {
            guard let store = await repo.storeHandle() else { return }
            do {
                try await act(store)
                onChange()
                dismiss()
            } catch let r as RouteBook.StretchRefusal {
                refusal = RouteText.refusal(r).words
            } catch {
                refusal = String(localized: "This could not be saved. Try again.")
            }
        }
    }
}

/// Marks a part of a workout's way as a stretch: from, to, a name.
struct MarkStretchPage: View {
    @FollowsSettings private var followed
    let row: WorkoutRow
    @State private var key: WorkoutKey?
    @State private var way: RouteBook.Way?
    @State private var looked = false
    @State private var from = 0.0
    @State private var to = 0.0
    @State private var name = ""
    @State private var refusal: String?
    @State private var busy = false
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ForgePlainPage(title: String(localized: "Make a stretch"), tab: .training) {
            if let way { form(way) }
            else if looked { ForgeStateLine(.empty(RouteText.refusal(.noRoute).words)).forgeCard(radius: ForgeRadius.card, padding: 16) }
            else { ForgeStateLine(.loading(lines: 5)).forgeCard(radius: ForgeRadius.card, padding: 16) }
        }
        .task {
            guard way == nil, let store = await repo.storeHandle() else { looked = true; return }
            key = await SessionMeasures.key(startTs: row.startTs, sport: row.sport, store: store)
            if let key { way = try? await RouteBook.way(key, store: store, timeZone: .current) }
            to = way.map { min($0.meters, max(1_000, RouteStretch.minMeters)) } ?? 0
            looked = true
        }
    }

    @ViewBuilder private func form(_ way: RouteBook.Way) -> some View {
        ForgeWayMap(ways: [.init(id: "all", lines: [Self.line(way.points)], strong: false), .init(id: "part", lines: [Self.line(way.part(from: from, to: to))])],
                    spoken: String(localized: "The chosen part, from \(RaceUnits.distance(from)) to \(RaceUnits.distance(to))"))
        Text("Every later workout over this part is timed, in this direction.").font(ForgeFont.body).foregroundStyle(ForgeColor.secondary)
            .fixedSize(horizontal: false, vertical: true)
        VStack(alignment: .leading, spacing: 12) {
            slider(String(localized: "From"), $from, in: 0...max(1, way.meters - RouteStretch.minMeters)) { to = max(to, from + RouteStretch.minMeters) }
            slider(String(localized: "To"), $to, in: RouteStretch.minMeters...max(RouteStretch.minMeters + 1, way.meters)) { from = min(from, max(0, to - RouteStretch.minMeters)) }
            Rectangle().fill(ForgeColor.separator).frame(height: 0.5)
            TextField("Name", text: $name, prompt: Text("Name of the stretch")).font(ForgeFont.text(.body)).textInputAutocapitalization(.sentences).frame(minHeight: 44)
        }
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        if let refusal { Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true) }
        ForgeCardButtons(first: String(localized: "Save"), tint: ForgeColor.trainingAccent, busy: busy, onFirst: save)
    }

    private func slider(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>, moved: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.text)
                Spacer(minLength: 8)
                Text(verbatim: RaceUnits.distance(value.wrappedValue)).font(ForgeFont.rowLabel).monospacedDigit().foregroundStyle(ForgeColor.secondary)
            }
            .accessibilityHidden(true)
            Slider(value: value, in: range, step: 10) { Text(verbatim: title) }
                .tint(ForgeColor.trainingAccent)
                .accessibilityValue(Text(verbatim: RaceUnits.distance(value.wrappedValue)))
                .onChange(of: value.wrappedValue) { _, _ in moved() }
        }
    }

    private func save() {
        guard let key else { return }
        busy = true
        Task {
            defer { busy = false }
            guard let store = await repo.storeHandle() else { return }
            do {
                _ = try await RouteBook.mark(name, in: key, fromM: from, toM: to, store: store, timeZone: .current, now: WaysClock.now)
                dismiss()
            } catch let r as RouteBook.StretchRefusal {
                refusal = RouteText.refusal(r).words
            } catch {
                refusal = String(localized: "This could not be saved. Try again.")
            }
        }
    }

    private static func line(_ points: [RouteBook.Way.Point]) -> [CLLocationCoordinate2D] { points.map { CLLocationCoordinate2D(latitude: $0.lat, longitude: $0.lon) } }
}
#endif
