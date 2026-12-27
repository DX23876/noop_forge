import Crypto
import Foundation

/// SHA-256 of a file of any size, read piece by piece.
///
/// On Apple platforms `FileHandle.read` hands out autoreleased memory. A task has no pool that empties between two
/// pieces, so a plain loop keeps every piece until the task ends: hashing the copy for a daily backup held the whole
/// database, and an iPhone ends an app at about 3.2 GB (2026-12-27, a store of 2.9 GB, at every launch). Every hash of
/// a file goes through here; `Tools/test_file_reads_drain.py` watches for a new loop.
public enum FileHash {
    public static let pieceBytes = 1 << 20

    /// 64 lowercase hex digits. `eachPiece` runs before a piece is counted in, for a caller that can be cancelled.
    public static func sha256Hex(of url: URL, eachPiece: () throws -> Void = {}) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while try draining({
            guard let piece = try handle.read(upToCount: pieceBytes), !piece.isEmpty else { return false }
            try eachPiece()
            hasher.update(data: piece)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func draining(_ body: () throws -> Bool) rethrows -> Bool {
        #if canImport(ObjectiveC)
        return try autoreleasepool(invoking: body)
        #else
        return try body()
        #endif
    }
}
