import Foundation
import ZIPFoundation

/// The store's file as it lies there, with its write-ahead log, as one ZIP for the wearer to put somewhere safe. For
/// a store that does not open: nothing is read, checked or changed, so it is no backup and says so by its name.
public enum StoreFileCopy {
    /// The name to offer, with the day in it.
    public static func fileName(now: Date = Date()) -> String {
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd"
        return "Forge-data-file-\(format.string(from: now)).zip"
    }

    /// Writes the ZIP to `dest`, replacing one that is there. Leaves nothing behind when it fails.
    public static func write(storeAt path: String, to dest: URL) throws {
        let files = FileManager.default
        try? files.removeItem(at: dest)
        do {
            let archive = try Archive(url: dest, accessMode: .create)
            for suffix in ["", "-wal"] where files.fileExists(atPath: path + suffix) {
                let file = URL(fileURLWithPath: path + suffix)
                let size = try files.attributesOfItem(atPath: file.path)[.size] as? NSNumber
                if !suffix.isEmpty, (size?.int64Value ?? 0) == 0 { continue }
                try archive.addEntry(with: file.lastPathComponent, fileURL: file, compressionMethod: .deflate)
            }
        } catch {
            try? files.removeItem(at: dest)
            throw error
        }
    }
}
