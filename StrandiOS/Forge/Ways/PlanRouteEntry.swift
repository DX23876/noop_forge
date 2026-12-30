#if os(iOS)
import SwiftUI
import StrandCore
import StrandTraining
import UniformTypeIdentifiers

/// The first thing on the routes page: plan one or open one from a file. The photograph is of the sport the wearer's own routes are mostly in.
///
/// Analysis migration required: no.
struct PlanRouteEntry: View {
    let family: PlannedDay.Family?
    @State private var plans = false
    @State private var choosesFile = false
    @State private var isReading = false
    @State private var note: String?
    @EnvironmentObject private var repo: Repository

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { plans = true } label: {
                RoutePhotoCard(photo: photo, title: String(localized: "Your next route"), line: String(localized: "Tap points on the map and see how far it is and how long it takes you."))
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            ForgeCardButtons(first: AppPages.title(.planRoute), second: String(localized: "Open a GPX file"), tint: ForgeColor.trainingAccent, busy: isReading,
                             onFirst: { plans = true }, onSecond: { choosesFile = true })
            if let note {
                Text(verbatim: note).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationDestination(isPresented: $plans) { PlanRoutePage(family: family) }
        .fileImporter(isPresented: $choosesFile, allowedContentTypes: [UTType(filenameExtension: "gpx") ?? .xml, .xml]) { result in
            if case .success(let file) = result { bring(file) }
        }
    }

    private var photo: String {
        guard let family, RoutePlan.families.contains(family) else { return "routePhoto_running" }
        return "routePhoto_\(family.rawValue)"
    }

    private func bring(_ file: URL) {
        isReading = true
        note = nil
        Task {
            defer { isReading = false }
            do {
                let data = try await Task.detached(priority: .userInitiated) { () throws -> Data in
                    let isScoped = file.startAccessingSecurityScopedResource()
                    defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
                    return try Data(contentsOf: file)
                }.value
                guard let store = await repo.storeHandle() else { throw CancellationError() }
                let sport = family.flatMap { RoutePlan.families.contains($0) ? $0 : nil } ?? .running
                let route = try await PlannedRouteBook.bring(data, fileName: file.lastPathComponent, family: sport, store: store, now: WaysClock.now)
                PlannedRouteChanges.shared.happened()
                note = String(localized: "\(ShownWay(PlannedRouteBook.Entry(route)).title) is in your routes.")
            } catch let r as PlannedRouteBook.Refusal {
                note = RoutePlanText.refusal(r).words
            } catch {
                note = String(localized: "This could not be read.")
            }
        }
    }
}
#endif
