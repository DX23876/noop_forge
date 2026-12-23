import Foundation
import StrandCore

/// The theme font import for Android: the core's reader (`FontFileInfo` in StrandCore) over a file the app copied
/// into its own folder, so both platforms show the same name, weights, scripts and missing characters.
enum CoreFontInspect {
    /// A refused file: `error` is `FontFileError.code`, or `badArgs` when no path was given.
    struct Failure: Encodable, Equatable { let error: String; let table: String? }

    static func inspect(path: String) -> String {
        do {
            return CoreRead.json(try FontFileInfo.read(contentsOf: URL(fileURLWithPath: path)))
        } catch let error as FontFileError {
            if case let .malformed(table) = error { return CoreRead.json(Failure(error: error.code, table: table)) }
            if case let .missingTable(table) = error { return CoreRead.json(Failure(error: error.code, table: table)) }
            return CoreRead.json(Failure(error: error.code, table: nil))
        } catch {
            return CoreRead.json(Failure(error: FontFileError.unreadable.code, table: nil))
        }
    }

    static func run(_ op: String, _ args: [String: Any]) -> String? {
        switch op {
        case "theme.font.inspect":
            guard let path = args["path"] as? String, !path.isEmpty else {
                return CoreRead.json(Failure(error: "badArgs", table: nil))
            }
            return inspect(path: path)
        default: return nil
        }
    }
}
