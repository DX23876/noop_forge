// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation
import StrandTraining

// RouteRegions.swift: which regions of map data there are, which are on the phone, and putting one there.
//
// Nothing here goes online. The host loads the list and a file, and only after a tap and a yes to `RouteRegionText.ask`. Which region holds a place is worked
// out here, so that nobody is asked for it. The files are kept outside the database and outside backups: they can be loaded again.
//
// The rule for a file, in this order: the version named in the list is one the app reads; its size is that of the list; its SHA-256 is that of the list; the checksums of
// its header and of every block fit; its own id is the one that was asked for. Only then it takes the place of an older one. When a loop is looked for, the header and each block that is
// read are checked again.
//
// Analysis migration required: no.

public enum RouteRegions {
    /// One region in the list (`Tools/RouteRegions/scripts/region_list.py` writes it).
    public struct Entry: Codable, Equatable, Sendable {
        /// Lower case letters, digits and hyphens.
        public var id: String
        /// The name by language code; `en` is always there.
        public var names: [String: String]
        /// Two letters, `DE`.
        public var country: String
        public var box: WayRegionFile.Box
        /// The day of the map data.
        public var date: String
        /// Beside the list, a plain file name.
        public var file: String
        public var bytes: Int
        public var sha256: String
        /// The version of the file (`WayRegionFile.version`).
        public var version: Int
        /// Who made the data of this file.
        public var attribution: [RouteCredits.Source]
        public init(id: String, names: [String: String], country: String, box: WayRegionFile.Box, date: String, file: String, bytes: Int, sha256: String, version: Int, attribution: [RouteCredits.Source] = RouteCredits.sources) {
            self.id = id; self.names = names; self.country = country; self.box = box; self.date = date; self.file = file; self.bytes = bytes; self.sha256 = sha256; self.version = version
            self.attribution = attribution
        }
        /// `language` as `de` or `de-AT`.
        public func name(_ language: String) -> String { names[language] ?? names[String(language.prefix(2))] ?? names["en"] ?? id }
    }

    public struct List: Codable, Equatable, Sendable {
        public static let format = 1
        public var format = Self.format
        public var regions: [Entry]
        public init(regions: [Entry]) { self.regions = regions }
    }

    public enum Refusal: String, Error, Codable, CaseIterable, Sendable {
        case notAList, listTooNew
        /// Not the file the list names.
        case wrongFile
        case notARegion, damaged, tooNew, tooOld, notEnoughSpace
        init(_ p: WayRegionFile.Problem) {
            switch p { case .notARegion: self = .notARegion; case .damaged: self = .damaged; case .tooNew: self = .tooNew; case .tooOld: self = .tooOld }
        }
    }

    public enum State: String, Codable, CaseIterable, Sendable {
        case notLoaded, loaded
        /// Loaded, and the list has newer map data.
        case update
        /// The list has a file this app cannot read yet.
        case needsNewerApp
        /// On the phone, and it cannot be read. Loading it again helps.
        case broken
    }

    public struct Row: Codable, Equatable, Sendable {
        public var entry: Entry
        public var state: State
        /// The day of the map data on the phone.
        public var loadedDate: String?
        /// Holds the asked place.
        public var isHere: Bool
    }

    /// A region on the phone. `problem` when it cannot be read.
    public struct Installed: Codable, Equatable, Sendable {
        public var id: String, bytes: Int
        public var date: String?, box: WayRegionFile.Box?
        public var problem: Refusal?
    }

    static let ending = "ways", free = 50_000_000

    public static func list(_ data: Data) throws -> List {
        struct Head: Decodable { var format: Int }
        guard let head = try? JSONDecoder().decode(Head.self, from: data) else { throw Refusal.notAList }
        guard head.format <= List.format else { throw Refusal.listTooNew }
        guard let list = try? JSONDecoder().decode(List.self, from: data), Set(list.regions.map(\.id)).count == list.regions.count,
              list.regions.allSatisfy({ isSafe($0.id) && isSafe($0.file) && $0.bytes > 0 && $0.sha256.count == 64 && $0.names["en"]?.isEmpty == false && !$0.attribution.isEmpty }) else { throw Refusal.notAList }
        return list
    }

    /// The list as the page shows it: regions that hold `here` first, then what is on the phone, then the rest by country and name. `here` is used for the
    /// order and nothing else.
    public static func rows(_ list: List, folder: URL, here: RouteFix? = nil, language: String = "en") -> [Row] {
        let mine = Dictionary(installed(in: folder).map { ($0.id, $0) }) { a, _ in a }
        return list.regions.map { e in
            let m = mine[e.id], state: State
            // An unreadable file that a newer list can replace is as good as none, whatever is wrong with it.
            if let m, m.problem == nil { state = e.version <= WayRegionFile.version && (m.date ?? "") < e.date ? .update : .loaded }
            else if e.version > WayRegionFile.version { state = .needsNewerApp }
            else { state = m == nil ? .notLoaded : .broken }
            return Row(entry: e, state: state, loadedDate: m?.date, isHere: here.map(e.box.contains) ?? false)
        }.sorted { a, b in
            func rank(_ r: Row) -> Int { r.isHere ? 0 : (r.state == .loaded || r.state == .update || r.state == .broken ? 1 : 2) }
            return (rank(a), a.entry.country, a.entry.name(language), a.entry.id) < (rank(b), b.entry.country, b.entry.name(language), b.entry.id)
        }
    }

    public static func installed(in folder: URL) -> [Installed] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).filter { $0.hasSuffix("." + ending) && !$0.hasPrefix(".") }.sorted()
        return names.map { name in
            let at = folder.appendingPathComponent(name), id = String(name.dropLast(ending.count + 1)), bytes = size(at)
            do {
                let f = try open(at)
                return Installed(id: id, bytes: bytes, date: f.date, box: f.box)
            } catch { return Installed(id: id, bytes: bytes, problem: refusal(error)) }
        }
    }

    /// Checks a loaded file against the list and puts it in its place. An older one stays until the new one is known to be good. `file` itself is left where
    /// it is. Reads the whole file: not on the main thread.
    @discardableResult
    public static func install(_ file: URL, as entry: Entry, folder: URL) throws -> Installed {
        guard isSafe(entry.id) else { throw Refusal.notAList }
        guard entry.version <= WayRegionFile.version else { throw Refusal.tooNew }
        let fm = FileManager.default, name = stagedPrefix + UUID().uuidString
        staging.withLock { _ = $0.insert(name) }
        defer { staging.withLock { _ = $0.remove(name) } }
        sweep(folder)
        guard size(file) == entry.bytes else { throw Refusal.wrongFile }
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        if let space = (try? fm.attributesOfFileSystem(forPath: folder.path))?[.systemFreeSize] as? NSNumber, space.intValue < entry.bytes + free { throw Refusal.notEnoughSpace }
        let staged = folder.appendingPathComponent(name)
        defer { try? fm.removeItem(at: staged) }
        try fm.copyItem(at: file, to: staged)
        guard try ExerciseMediaPack.sha256(of: staged) == entry.sha256.lowercased() else { throw Refusal.wrongFile }
        let read: WayRegionFile
        do { read = try open(staged); try read.check() } catch { throw refusal(error) }
        guard read.id == entry.id else { throw Refusal.wrongFile }
        #if canImport(Darwin)
        var values = URLResourceValues(), one = staged
        values.isExcludedFromBackup = true
        try one.setResourceValues(values)
        #endif
        // One step on the same disk: a search that still reads the old file keeps it until it is done.
        guard rename(staged.path, place(entry.id, folder).path) == 0 else { throw CocoaError(.fileWriteUnknown) }
        return Installed(id: read.id, bytes: entry.bytes, date: read.date, box: read.box)
    }

    /// Copies left behind when the app ended while it checked one. Those of an `install` that is running stay.
    private static func sweep(_ folder: URL) {
        let mine = staging.withLock { $0 }
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name.hasPrefix(stagedPrefix) && !mine.contains(name) {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
        }
    }
    private static let stagedPrefix = ".new-", staging = Staging()
    private final class Staging: @unchecked Sendable {
        private let lock = NSLock()
        private var names = Set<String>()
        func withLock<T>(_ body: (inout Set<String>) -> T) -> T { lock.lock(); defer { lock.unlock() }; return body(&names) }
    }

    public static func remove(_ id: String, folder: URL) throws {
        sweep(folder)
        let at = place(id, folder)
        guard isSafe(id), FileManager.default.fileExists(atPath: at.path) else { return }
        try FileManager.default.removeItem(at: at)
    }

    /// The files on the phone that hold a place, the one with the most room around it first, and the ids of those that cannot be read. Where such a file lies is
    /// not known.
    static func holding(_ here: RouteFix, folder: URL) -> (files: [WayRegionFile], broken: [String]) {
        var files: [WayRegionFile] = [], broken: [String] = []
        for i in installed(in: folder) {
            guard i.problem == nil, let f = try? open(place(i.id, folder)) else { broken.append(i.id); continue }
            if f.box.contains(here) { files.append(f) }
        }
        return (files.sorted { $0.box.room(here) > $1.box.room(here) }, broken)
    }

    static func refusal(_ e: Error) -> Refusal { (e as? WayRegionFile.Problem).map(Refusal.init) ?? .damaged }
    private static func open(_ url: URL) throws -> WayRegionFile { try WayRegionFile(try Data(contentsOf: url, options: .mappedIfSafe)) }
    private static func place(_ id: String, _ folder: URL) -> URL { folder.appendingPathComponent(id + "." + ending) }
    private static func size(_ url: URL) -> Int { ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0 }
    private static func isSafe(_ name: String) -> Bool {
        !name.isEmpty && name.count <= 80 && !name.hasPrefix(".") && !name.contains("..") && name.utf8.allSatisfy { (97...122).contains($0) || (48...57).contains($0) || $0 == 45 || $0 == 46 }
    }
}

/// Who made the data, and where that has to stand.
public enum RouteCredits {
    /// Beside every loop, on every map and on every picture with one. Leads to `copyright`.
    public static let line = CatalogPhrase("loops.credit", "© OpenStreetMap contributors")
    public static let copyright = "https://www.openstreetmap.org/copyright"

    public struct Source: Codable, Equatable, Sendable { public var name: String, text: String, url: String? }
    /// For the page with the licences. The sentences of the sources, in their own words and not translated.
    public static let sources = [
        Source(name: "OpenStreetMap", text: "© OpenStreetMap contributors. Available under the Open Database License (ODbL) 1.0.", url: copyright),
        Source(name: "Overture Maps Foundation", text: "© OpenStreetMap contributors, Overture Maps Foundation. Transportation data, Open Database License (ODbL) 1.0.", url: "https://docs.overturemaps.org/attribution/"),
        Source(name: "Heights", text: "SRTM and GMTED2010 data courtesy of the U.S. Geological Survey.", url: nil),
        Source(name: "Heights", text: "Produced using Copernicus data and information funded by the European Union - EU-DEM layers.", url: nil),
        Source(name: "Heights", text: "© offene Daten Österreichs – Digitales Geländemodell (DGM) Österreich.", url: nil),
    ]
    /// Under the sources: a region file is a database made from theirs.
    public static let license = CatalogPhrase("loops.license", "The region files are made from this data and are available under the same licence, the Open Database License (ODbL) 1.0.")
}

/// The words around the regions.
public enum RouteRegionText {
    public static let title = CatalogPhrase("regions.title", "Map data on this phone")
    public static let intro = CatalogPhrase("regions.intro", "Load a region once. After that, loops are found without network.")
    /// Before a download, with a yes and a no.
    public static func ask(_ e: RouteRegions.Entry, language: String) -> CatalogPhrase {
        CatalogPhrase("regions.ask", "Load %@ (%lld MB)? The server sees your internet address and which region you load. It is not told where you are.", [.text(e.name(language)), .int(megabytes(e.bytes))])
    }
    public static func megabytes(_ bytes: Int) -> Int { max(1, Int((Double(bytes) / 1e6).rounded(.up))) }

    public static func state(_ s: RouteRegions.State) -> CatalogPhrase {
        switch s {
        case .notLoaded: return CatalogPhrase("regions.state.notLoaded", "Not loaded")
        case .loaded: return CatalogPhrase("regions.state.loaded", "Loaded")
        case .update: return CatalogPhrase("regions.state.update", "Newer map data available")
        case .needsNewerApp: return CatalogPhrase("regions.state.needsNewerApp", "Needs a newer version of the app")
        case .broken: return CatalogPhrase("regions.state.broken", "Cannot be read. Load it again.")
        }
    }

    public static func refusal(_ r: RouteRegions.Refusal) -> CatalogPhrase {
        switch r {
        case .notAList: return CatalogPhrase("regions.refusal.notAList", "The list of regions could not be read. Try again later.")
        case .listTooNew: return CatalogPhrase("regions.refusal.listTooNew", "The list of regions needs a newer version of the app.")
        case .wrongFile, .damaged: return CatalogPhrase("regions.refusal.damaged", "The file did not arrive complete. Load it again.")
        case .notARegion: return CatalogPhrase("regions.refusal.notARegion", "This is not a file with map data.")
        case .tooNew: return CatalogPhrase("regions.refusal.tooNew", "This map data needs a newer version of the app.")
        case .tooOld: return CatalogPhrase("regions.refusal.tooOld", "This map data is too old for the app. Load it again.")
        case .notEnoughSpace: return CatalogPhrase("regions.refusal.space", "There is not enough free space for this region.")
        }
    }
}
