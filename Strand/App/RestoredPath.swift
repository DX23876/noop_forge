import SwiftUI

/// A stored navigation path read back as the routes it was made of.
///
/// `NavigationPath(codable)` keeps its pages undecoded, and such a path is not equal to one that holds the same routes.
/// A `NavigationStack` bound to it is therefore set again on the next update of the shell, which closes every page that
/// a closure link had opened on top: after a restart, Deep Timeline fell back to All metrics as soon as data arrived.
enum RestoredPath {
    /// The pages of `codable` from the root up, as values of `types`. The path ends before the first page that is of
    /// another type or no longer decodes (a route renamed since).
    static func path(_ codable: NavigationPath.CodableRepresentation, of types: [any (Hashable & Codable).Type]) -> NavigationPath {
        // The stored form is a flat list, the top page first: type name, its JSON, type name, its JSON, ...
        guard let data = try? JSONEncoder().encode(codable), let parts = try? JSONDecoder().decode([String].self, from: data),
              parts.count.isMultiple(of: 2) else { return NavigationPath(codable) }
        var path = NavigationPath()
        func append<T: Hashable & Codable>(_ type: T.Type, _ json: String) -> Bool {
            guard let route = try? JSONDecoder().decode(type, from: Data(json.utf8)) else { return false }
            path.append(route)
            return true
        }
        for i in stride(from: parts.count - 2, through: 0, by: -2) {
            guard let type = types.first(where: { String(reflecting: $0) == parts[i] }), append(type, parts[i + 1]) else { break }
        }
        return path
    }
}
