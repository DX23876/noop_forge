import Foundation
import ZIPFoundation

/// The files of a picked export (a folder, a `.zip` or one bare file) as names first and bytes on demand, in chunks.
/// Opening an export costs its file list; only a file somebody asks for is read, and never whole.
struct ExportEntries {
    /// One file: its path inside the export, lowercased, and its size as the file system or the archive states it.
    struct Entry {
        let path: String
        let size: Int
        fileprivate let open: (_ onChunk: (Data) throws -> Void) throws -> Void
        var name: String { (path as NSString).lastPathComponent }
    }

    /// Bytes handed out at a time.
    static let chunkBytes = 1 << 20
    static let maxEntries = 200_000
    /// Ceiling on everything read out of one export, so an archive built to unpack without end stops.
    static let maxTotalBytes = 32 << 30

    let entries: [Entry]
    let isArchive: Bool

    /// nil when `url` holds nothing with one of `extensions`. A file that is not an archive is its own only entry.
    init?(url: URL, extensions: Set<String>) throws {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else {
            throw ImportError.fileNotFound(url.path)
        }
        func wanted(_ path: String) -> Bool { extensions.contains((path as NSString).pathExtension) }

        var found: [Entry] = []
        if isFolder.boolValue {
            let base = url.standardizedFileURL.resolvingSymlinksInPath().path + "/"
            guard let walk = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
                                                            options: [.skipsHiddenFiles]) else {
                throw ImportError.fileNotFound(url.path)
            }
            for case let file as URL in walk where found.count < Self.maxEntries {
                let full = file.standardizedFileURL.resolvingSymlinksInPath().path
                let path = (full.hasPrefix(base) ? String(full.dropFirst(base.count)) : file.lastPathComponent).lowercased()
                let values = try? file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard wanted(path), values?.isRegularFile == true else { continue }
                found.append(Self.file(file, path: path, size: values?.fileSize ?? 0))
            }
            isArchive = false
        } else if let archive = try? Archive(url: url, accessMode: .read) {
            var seen = Set<String>()
            for entry in archive where entry.type == .file && found.count < Self.maxEntries {
                let path = entry.path.lowercased()
                guard wanted(path), seen.insert(path).inserted else { continue }
                found.append(Entry(path: path, size: Int(exactly: entry.uncompressedSize) ?? Int.max) { onChunk in
                    _ = try archive.extract(entry, bufferSize: Self.chunkBytes) { try onChunk($0) }
                })
            }
            isArchive = true
        } else {
            let path = url.lastPathComponent.lowercased()
            if wanted(path) {
                found.append(Self.file(url, path: path, size: (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0))
            }
            isArchive = false
        }
        guard !found.isEmpty else { return nil }
        // A folder lists in no fixed order; the same export has to be read the same way every time.
        entries = found.sorted { $0.path < $1.path }
    }

    private static func file(_ url: URL, path: String, size: Int) -> Entry {
        Entry(path: path, size: size) { onChunk in
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            while try pooled({
                guard let chunk = try handle.read(upToCount: chunkBytes), !chunk.isEmpty else { return false }
                try onChunk(chunk)
                return true
            }) {}
        }
    }

    /// On Apple's systems a chunk read from a file is released with the pool, not with its last use.
    private static func pooled(_ work: () throws -> Bool) throws -> Bool {
        #if canImport(ObjectiveC)
        return try autoreleasepool { try work() }
        #else
        return try work()
        #endif
    }

    private struct Stop: Error {}

    /// Reads `entry` chunk by chunk; `onChunk` returns false to stop early. A damaged entry (a failed checksum
    /// included) throws `ImportError.damagedEntry`.
    static func read(_ entry: Entry, onChunk: (Data) throws -> Bool) throws {
        var passed: Error?
        do {
            try entry.open { chunk in
                do {
                    guard try onChunk(chunk) else { throw Stop() }
                } catch { passed = error; throw error }
            }
        } catch {
            if passed is Stop { return }
            if let passed { throw passed }
            throw ImportError.damagedEntry(entry.name)
        }
    }

    /// The whole of a small file, nil when it is larger than `limit`.
    static func data(_ entry: Entry, limit: Int) throws -> Data? {
        guard entry.size <= limit else { return nil }
        var data = Data()
        var tooLarge = false
        try read(entry) { chunk in
            data.append(chunk)
            tooLarge = data.count > limit
            return !tooLarge
        }
        return tooLarge ? nil : data
    }
}
