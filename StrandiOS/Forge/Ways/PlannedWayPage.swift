#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining

/// The page of a planned route. It reads the route again after it was changed and closes once it is deleted.
///
/// Analysis migration required: no.
struct PlannedWayPage: View {
    let id: String
    @State private var way: ShownWay
    private let changes = PlannedRouteChanges.shared
    @EnvironmentObject private var repo: Repository
    @Environment(\.dismiss) private var dismiss

    init(id: String, way: ShownWay) {
        self.id = id
        _way = State(initialValue: way)
    }

    var body: some View {
        WayPage(way: way).task(id: changes.count) { await read() }
    }

    private func read() async {
        guard let store = await repo.storeHandle() else { return }
        do {
            guard let route = try await PlannedRouteBook.route(id, store: store) else {
                if !Task.isCancelled { dismiss() }
                return
            }
            let pace = try? await RouteSuggestions.easySpeed(route.plan.family, store: store, now: WaysClock.now, timeZone: .current)
            guard !Task.isCancelled else { return }
            show(route, pace: pace)
            guard route.plan.isBare else { return }
            var whole = route
            whole.plan = await AppleWays.shared.completing(route.plan)
            if !Task.isCancelled { show(whole, pace: pace) }
        } catch {
            // What was read before stays.
        }
    }

    private func show(_ route: PlannedRoute, pace: Double?) {
        way = ShownWay(PlannedRouteBook.Entry(route), seconds: route.plan.seconds(metersPerSecond: pace))
    }
}

/// What can be done with a planned route beside following it: change it, give it on as a file, delete it.
struct PlannedWayActions: View {
    let id: String
    let title: String
    /// What the file leaves out beside that.
    var note: String?
    @State private var exports = false
    @State private var asksDelete = false
    @State private var refusal: String?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        ForgeGroup {
            NavigationLink(destination: PlanRoutePage(id: id)) {
                ForgeRow(systemImage: "pencil", tint: ForgeColor.trainingAccent, title: String(localized: "Change the route"), plainMark: true)
            }
            .buttonStyle(.plain)
            ForgeRowDivider(inset: 56)
            Button { exports = true } label: {
                ForgeRow(systemImage: "doc", tint: ForgeColor.trainingAccent, title: String(localized: "Export as a GPX file"),
                         subtitle: String(localized: "For watches, bike computers and other apps"), showsChevron: false, plainMark: true)
            }
            .buttonStyle(.plain)
            .confirmationDialog("Export as a GPX file", isPresented: $exports, titleVisibility: .visible) {
                Button("The whole route") { export(whole: true) }
                Button("Without start, end and private places") { export(whole: false) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(verbatim: [String(localized: "The whole route shows where it starts and ends. That can be your home."), note].compactMap { $0 }.joined(separator: " "))
            }
            ForgeRowDivider(inset: 56)
            Button { asksDelete = true } label: {
                ForgeRow(systemImage: "trash", tint: ForgeColor.destructive, title: String(localized: "Delete this route"), showsChevron: false, plainMark: true)
            }
            .buttonStyle(.plain)
            .confirmationDialog("Delete this route?", isPresented: $asksDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive, action: delete)
                Button("Cancel", role: .cancel) {}
            }
        }
        if let refusal {
            Text(verbatim: refusal).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func export(whole: Bool) {
        refusal = nil
        Task {
            do {
                guard let store = await repo.storeHandle() else { throw CancellationError() }
                guard let data = try await PlannedRouteBook.gpx(id, whole: whole, title: title, store: store, now: WaysClock.now, timeZone: .current) else {
                    refusal = WayText.nothingToShare.words
                    return
                }
                let file = NoopScratch.file(PlannedRouteBook.fileName(title))
                try data.write(to: file)
                FileExport.exportFile(at: file)
            } catch let r as PlannedRouteBook.Refusal {
                refusal = RoutePlanText.refusal(r).words
            } catch let r as WayBook.PlaceRefusal {
                refusal = WayText.refusal(r).words
            } catch {
                refusal = String(localized: "The export file could not be created or shared.")
            }
        }
    }

    private func delete() {
        refusal = nil
        Task {
            do {
                guard let store = await repo.storeHandle() else { throw CancellationError() }
                try await PlannedRouteBook.delete(id, store: store)
                PlanRouteModel.forget(id)
                PlannedRouteChanges.shared.happened()
            } catch {
                refusal = String(localized: "That was not deleted. Try again.")
            }
        }
    }
}
#endif
