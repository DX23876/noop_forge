import Foundation

/// A text the core decides on but does not translate: a stable id, the English source text, which is also the key in
/// the apps' catalogue, and the values for its places. The iPhone looks the key up and fills it
/// (`String.localizedCatalogValue` with the arguments), Android gets the finished text beside it from `NoopCoreJNI`,
/// which reads the same catalogue. Until a key is in the catalogue both show the English text.
///
/// The arguments encode as `{"i": 3}`, `{"d": 2.5}` or `{"s": "Mo"}`, the shape `l10n.format` already takes.
public struct CatalogPhrase: Equatable, Codable, Sendable {
    public enum Argument: Equatable, Codable, Sendable {
        case int(Int), double(Double), text(String)

        private enum Key: String, CodingKey { case i, d, s }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: Key.self)
            if let v = try c.decodeIfPresent(Int.self, forKey: .i) { self = .int(v); return }
            if let v = try c.decodeIfPresent(Double.self, forKey: .d) { self = .double(v); return }
            self = .text(try c.decode(String.self, forKey: .s))
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: Key.self)
            switch self {
            case .int(let v): try c.encode(v, forKey: .i)
            case .double(let v): try c.encode(v, forKey: .d)
            case .text(let v): try c.encode(v, forKey: .s)
            }
        }
    }

    /// Stable across releases and languages, for tests and for a screen that treats one text specially.
    public let id: String
    /// The English text with `%lld`, `%.1f` and `%@` for the values, in the order of `args`.
    public let key: String
    public let args: [Argument]

    public init(_ id: String, _ key: String, _ args: [Argument] = []) {
        self.id = id
        self.key = key
        self.args = args
    }

    /// The English text with its values, for logs, tests and a catalogue without the key.
    public var english: String {
        var out = "", rest = key[...], values = args[...]
        while let mark = rest.firstIndex(of: "%") {
            out += rest[..<mark]
            rest = rest[mark...]
            if let spec = ["%lld", "%.1f", "%@"].first(where: rest.hasPrefix), let value = values.popFirst() {
                switch value {
                case .int(let v): out += String(v)
                case .double(let v): out += String(format: "%.1f", v)
                case .text(let v): out += v
                }
                rest = rest.dropFirst(spec.count)
            } else if rest.hasPrefix("%%") {
                out += "%"
                rest = rest.dropFirst(2)
            } else {
                out += "%"
                rest = rest.dropFirst()
            }
        }
        return out + rest
    }
}
