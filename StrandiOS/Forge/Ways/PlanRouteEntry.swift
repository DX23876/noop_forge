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
            ForgeCardButtons(first: AppPages.title(.planRoute), second: String(localized: "Open files"), tint: ForgeColor.trainingAccent, busy: isReading,
                             onFirst: { plans = true }, onSecond: { choosesFile = true })
            if let note {
                Text(verbatim: note).font(ForgeFont.body).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .navigationDestination(isPresented: $plans) { PlanRoutePage(family: family) }
        .fileImporter(isPresented: $choosesFile, allowedContentTypes: Self.types, allowsMultipleSelection: true) { result in
            if case .success(let files) = result, !files.isEmpty { bring(files) }
        }
    }

    private static let types: [UTType] = ["gpx", "fit", "tcx"].compactMap { UTType(filenameExtension: $0) } + [.xml]

    private var photo: String {
        guard let family, RoutePlan.families.contains(family) else { return "routePhoto_running" }
        return "routePhoto_\(family.rawValue)"
    }

    private func bring(_ files: [URL]) {
        isReading = true
        note = nil
        Task {
            defer { isReading = false }
            guard let store = await repo.storeHandle() else { note = String(localized: "This could not be read."); return }
            let sport = family.flatMap { RoutePlan.families.contains($0) ? $0 : nil } ?? .running
            var brought: [PlannedRoute] = [], refusals: [String] = []
            for file in files {
                do {
                    let data = try await Self.data(file)
                    let route = try await PlannedRouteBook.bring(data, fileName: file.lastPathComponent, family: sport, store: store, now: WaysClock.now)
                    if !brought.contains(where: { $0.id == route.id }) { brought.append(route) }
                } catch let r as PlannedRouteBook.Refusal {
                    refusals.append(RoutePlanText.refusal(r).words)
                } catch {
                    refusals.append(String(localized: "This could not be read."))
                }
            }
            if !brought.isEmpty { PlannedRouteChanges.shared.happened() }
            if files.count > 1 {
                note = RoutePlanText.brought(brought.count, failed: refusals.count).map(\.words).joined(separator: "\n")
            } else if let route = brought.first {
                note = String(localized: "\(ShownWay(PlannedRouteBook.Entry(route)).title) is in your routes.")
            } else {
                note = refusals.first
            }
        }
    }

    private nonisolated static func data(_ file: URL) async throws -> Data {
        let isScoped = file.startAccessingSecurityScopedResource()
        defer { if isScoped { file.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: file)
    }
}
#endif
