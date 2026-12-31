import Foundation

/// Puts the strap's console text back together into whole lines before it reaches a log.
///
/// The strap cuts its console into pieces of about 50 characters wherever they end. Written piece by piece, a
/// Bluetooth address that fell on such a cut passed the log's redaction in two harmless-looking halves (seen with an MG
/// on 2026-12-31). A line that has not ended yet waits for its rest; one that never ends is cut at `limit`.
public struct ConsoleLines: Sendable {
    /// The cap of one log line, as the log always had it.
    public static let limit = 300
    private var rest = ""

    public init() {}

    /// The lines that are complete with this piece, without empty ones.
    public mutating func add(_ text: String) -> [String] {
        // By scalar: Swift reads CR LF as one character, which neither a search for CR nor one for LF finds.
        var parts = (rest + text).unicodeScalars.filter { $0 != "\r" }
            .split(separator: "\n", omittingEmptySubsequences: false).map { String(String.UnicodeScalarView($0)) }
        rest = parts.removeLast()
        if rest.count > Self.limit {
            parts.append(rest)
            rest = ""
        }
        return parts.filter { !$0.allSatisfy(\.isWhitespace) }.map { String($0.prefix(Self.limit)) }
    }
}
