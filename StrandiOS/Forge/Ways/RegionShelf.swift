#if os(iOS)
import Foundation
import Observation
import StrandCore
import StrandTraining

/// The map data on this phone and how a region gets here. Nothing goes online by itself: the list is loaded after a tap, and each
/// region after a question that names who sends it and how large it is. Checking a file is the core's (`RouteRegions.install`).
///
/// Shared, so that a region goes on loading while the wearer looks at another page.
///
/// Analysis migration required: no.
@MainActor
@Observable
final class RegionShelf {
    static let shared = RegionShelf()

    private(set) var installed: [RouteRegions.Installed]?
    private(set) var rows: [RouteRegions.Row] = []
    /// The region that is loading, or "" while the list is.
    private(set) var loading: String?
    private(set) var progress: Double?
    private(set) var problem: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    nonisolated static let folder = URL.applicationSupportDirectory.appendingPathComponent("regions", isDirectory: true)
    /// The list as it was last loaded, for the names of the regions without network.
    private nonisolated static let listFile = folder.appendingPathComponent("list.json")
    private nonisolated static let ephemeral = URLSession(configuration: .ephemeral)

    /// Reads what is on the phone. No network.
    func read() async {
        let language = AppLanguage.activeLocale.language.languageCode?.identifier ?? "en"
        let (installed, rows) = await Task.detached(priority: .userInitiated) {
            let list = (try? Data(contentsOf: Self.listFile)).flatMap { try? RouteRegions.list($0) }
            return (RouteRegions.installed(in: Self.folder), list.map { RouteRegions.rows($0, folder: Self.folder, language: language) } ?? [])
        }.value
        self.installed = installed
        self.rows = rows
    }

    func loadList() {
        guard let list = RouteRegionHost.list else { return }
        start("") {
            let (data, answer) = try await Self.ephemeral.data(from: list)
            guard (answer as? HTTPURLResponse)?.statusCode == 200, data.count <= RouteRegionHost.mostListBytes else { throw RouteRegions.Refusal.notAList }
            _ = try RouteRegions.list(data)
            try FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
            try data.write(to: Self.listFile, options: .atomic)
        }
    }

    func load(_ entry: RouteRegions.Entry) {
        guard let list = RouteRegionHost.list else { return }
        start(entry.id) { [weak self] in
            let file = try await RegionDownload.file(RouteRegionHost.file(entry, list: list), bytes: entry.bytes, session: Self.ephemeral) { part in
                Task { @MainActor in if self?.loading == entry.id { self?.progress = part } }
            }
            defer { try? FileManager.default.removeItem(at: file) }
            // Reads the whole file, so not here.
            try await Task.detached(priority: .userInitiated) { _ = try RouteRegions.install(file, as: entry, folder: Self.folder) }.value
        }
    }

    func cancel() { task?.cancel() }

    func remove(_ id: String) {
        do { try RouteRegions.remove(id, folder: Self.folder); problem = nil } catch { problem = String(localized: "That was not deleted. Try again.") }
        Task { await read() }
    }

    private func start(_ id: String, _ work: @escaping () async throws -> Void) {
        guard loading == nil else { return }
        loading = id
        progress = nil
        problem = nil
        task = Task {
            do {
                try await work()
            } catch let refusal as RouteRegions.Refusal {
                problem = RouteRegionText.refusal(refusal).words
            } catch {
                // Stopped by the wearer is no failure to report.
                if !Task.isCancelled { problem = RouteRegionHostText.noNetwork.words }
            }
            await read()
            loading = nil
            progress = nil
        }
    }
}
#endif
