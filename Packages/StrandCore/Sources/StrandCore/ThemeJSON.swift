import Foundation

/// A JSON value as a theme file holds it, read by a strict parser of its own and written in one canonical spelling.
///
/// The theme import reads files the wearer picked, so the input is untrusted: the parser takes bytes only up to a
/// bound the caller checked, refuses nesting deeper than `maxDepth`, invalid UTF-8, lone surrogates, control
/// characters in strings, numbers that are not finite and anything after the value, and it never traps. It keeps an
/// object's keys in file order with repeats, so the validator can name a key written twice. Its own parser (not
/// `JSONSerialization`) keeps a boolean apart from a number and an integer apart from `6.0` on every platform.
///
/// `canonicalText` writes a value exactly as Python's `json.dumps(value, ensure_ascii=False, indent=2,
/// sort_keys=True)` does, plus one final newline, so `Tools/gen_themes.py` and this core spell a theme file byte for
/// byte alike (`ThemeDocumentTests` holds the two to `Tests/ThemeFixtures`).
enum ThemeJSON: Equatable, Sendable {
    case null
    case bool(Bool)
    /// A number; `integer` when the file spelled it without a fraction or an exponent.
    case number(Double, integer: Bool = false)
    case string(String)
    case array([ThemeJSON])
    /// Keys in file order, repeats kept.
    case object([(String, ThemeJSON)])

    static func == (lhs: ThemeJSON, rhs: ThemeJSON) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): return true
        case let (.bool(a), .bool(b)): return a == b
        case let (.number(a, _), .number(b, _)): return a == b
        case let (.string(a), .string(b)): return a == b
        case let (.array(a), .array(b)): return a == b
        case let (.object(a), .object(b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default: return false
        }
    }

    // MARK: Parsing

    enum ParseError: Error, Equatable {
        case invalid
        case tooDeep
    }

    static func parse(_ data: Data, maxDepth: Int) throws -> ThemeJSON {
        var parser = Parser(bytes: [UInt8](data), maxDepth: maxDepth)
        // A UTF-8 byte order mark is allowed in front of the value, as text editors write one.
        if parser.bytes.starts(with: [0xEF, 0xBB, 0xBF]) { parser.index = 3 }
        parser.skipSpace()
        let value = try parser.value(depth: 0)
        parser.skipSpace()
        guard parser.index == parser.bytes.count else { throw ParseError.invalid }
        return value
    }

    private struct Parser {
        let bytes: [UInt8]
        let maxDepth: Int
        var index = 0

        init(bytes: [UInt8], maxDepth: Int) {
            self.bytes = bytes
            self.maxDepth = maxDepth
        }

        var peek: UInt8? { index < bytes.count ? bytes[index] : nil }

        mutating func skipSpace() {
            while let b = peek, b == 0x20 || b == 0x09 || b == 0x0A || b == 0x0D { index += 1 }
        }

        mutating func expect(_ literal: String) throws {
            for b in literal.utf8 {
                guard peek == b else { throw ParseError.invalid }
                index += 1
            }
        }

        mutating func value(depth: Int) throws -> ThemeJSON {
            guard let b = peek else { throw ParseError.invalid }
            switch b {
            case UInt8(ascii: "{"):
                guard depth < maxDepth else { throw ParseError.tooDeep }
                index += 1
                var members: [(String, ThemeJSON)] = []
                skipSpace()
                if peek == UInt8(ascii: "}") { index += 1; return .object(members) }
                while true {
                    skipSpace()
                    guard peek == UInt8(ascii: "\"") else { throw ParseError.invalid }
                    let key = try string()
                    skipSpace()
                    try expect(":")
                    skipSpace()
                    members.append((key, try value(depth: depth + 1)))
                    skipSpace()
                    if peek == UInt8(ascii: ",") { index += 1; continue }
                    try expect("}")
                    return .object(members)
                }
            case UInt8(ascii: "["):
                guard depth < maxDepth else { throw ParseError.tooDeep }
                index += 1
                var items: [ThemeJSON] = []
                skipSpace()
                if peek == UInt8(ascii: "]") { index += 1; return .array(items) }
                while true {
                    skipSpace()
                    items.append(try value(depth: depth + 1))
                    skipSpace()
                    if peek == UInt8(ascii: ",") { index += 1; continue }
                    try expect("]")
                    return .array(items)
                }
            case UInt8(ascii: "\""): return .string(try string())
            case UInt8(ascii: "t"): try expect("true"); return .bool(true)
            case UInt8(ascii: "f"): try expect("false"); return .bool(false)
            case UInt8(ascii: "n"): try expect("null"); return .null
            default: return try number()
            }
        }

        mutating func digits() -> Int {
            let start = index
            while let b = peek, b >= 0x30, b <= 0x39 { index += 1 }
            return index - start
        }

        mutating func number() throws -> ThemeJSON {
            let start = index
            if peek == UInt8(ascii: "-") { index += 1 }
            guard let first = peek, first >= 0x30, first <= 0x39 else { throw ParseError.invalid }
            if first == 0x30 { index += 1 } else { _ = digits() }
            var integer = true
            if peek == UInt8(ascii: ".") {
                index += 1
                integer = false
                guard digits() > 0 else { throw ParseError.invalid }
            }
            if peek == UInt8(ascii: "e") || peek == UInt8(ascii: "E") {
                index += 1
                integer = false
                if peek == UInt8(ascii: "+") || peek == UInt8(ascii: "-") { index += 1 }
                guard digits() > 0 else { throw ParseError.invalid }
            }
            let text = String(decoding: bytes[start..<index], as: UTF8.self)
            guard let value = Double(text), value.isFinite else { throw ParseError.invalid }
            return .number(value, integer: integer)
        }

        mutating func hex4() throws -> UInt32 {
            guard index + 4 <= bytes.count else { throw ParseError.invalid }
            var v: UInt32 = 0
            for _ in 0..<4 {
                let b = bytes[index]
                let d: UInt8
                switch b {
                case 0x30...0x39: d = b - 0x30
                case 0x41...0x46: d = b - 0x41 + 10
                case 0x61...0x66: d = b - 0x61 + 10
                default: throw ParseError.invalid
                }
                v = v << 4 | UInt32(d)
                index += 1
            }
            return v
        }

        mutating func string() throws -> String {
            index += 1   // the opening quote
            var out: [UInt8] = []
            while true {
                guard let b = peek else { throw ParseError.invalid }
                index += 1
                switch b {
                case UInt8(ascii: "\""):
                    guard let text = String(bytes: out, encoding: .utf8) else { throw ParseError.invalid }
                    return text
                case UInt8(ascii: "\\"):
                    guard let e = peek else { throw ParseError.invalid }
                    index += 1
                    switch e {
                    case UInt8(ascii: "\""): out.append(0x22)
                    case UInt8(ascii: "\\"): out.append(0x5C)
                    case UInt8(ascii: "/"): out.append(0x2F)
                    case UInt8(ascii: "b"): out.append(0x08)
                    case UInt8(ascii: "f"): out.append(0x0C)
                    case UInt8(ascii: "n"): out.append(0x0A)
                    case UInt8(ascii: "r"): out.append(0x0D)
                    case UInt8(ascii: "t"): out.append(0x09)
                    case UInt8(ascii: "u"):
                        var code = try hex4()
                        if (0xD800...0xDBFF).contains(code) {
                            guard peek == UInt8(ascii: "\\") else { throw ParseError.invalid }
                            index += 1
                            guard peek == UInt8(ascii: "u") else { throw ParseError.invalid }
                            index += 1
                            let low = try hex4()
                            guard (0xDC00...0xDFFF).contains(low) else { throw ParseError.invalid }
                            code = 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                        } else if (0xDC00...0xDFFF).contains(code) {
                            throw ParseError.invalid
                        }
                        guard let scalar = Unicode.Scalar(code) else { throw ParseError.invalid }
                        out.append(contentsOf: Array(String(Character(scalar)).utf8))
                    default: throw ParseError.invalid
                    }
                default:
                    guard b >= 0x20 else { throw ParseError.invalid }
                    out.append(b)
                }
            }
        }
    }

    // MARK: Writing

    /// The value in the canonical spelling, with one final newline.
    var canonicalText: String {
        var out = ""
        write(into: &out, indent: 0)
        out += "\n"
        return out
    }

    private func write(into out: inout String, indent: Int) {
        switch self {
        case .null: out += "null"
        case let .bool(b): out += b ? "true" : "false"
        case let .number(v, _): out += Self.spell(v)
        case let .string(s): Self.quote(s, into: &out)
        case let .array(items):
            guard !items.isEmpty else { out += "[]"; return }
            out += "[\n"
            for (i, item) in items.enumerated() {
                out += String(repeating: " ", count: indent + 2)
                item.write(into: &out, indent: indent + 2)
                out += i == items.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: " ", count: indent) + "]"
        case let .object(members):
            // Sorted by Unicode scalars, as Python sorts keys by code point; a repeated key keeps its last value.
            var last: [String: ThemeJSON] = [:]
            for (k, v) in members { last[k] = v }
            let keys = last.keys.sorted { $0.unicodeScalars.lexicographicallyPrecedes($1.unicodeScalars) }
            guard !keys.isEmpty else { out += "{}"; return }
            out += "{\n"
            for (i, key) in keys.enumerated() {
                out += String(repeating: " ", count: indent + 2)
                Self.quote(key, into: &out)
                out += ": "
                last[key]?.write(into: &out, indent: indent + 2)
                out += i == keys.count - 1 ? "\n" : ",\n"
            }
            out += String(repeating: " ", count: indent) + "}"
        }
    }

    /// A whole number without a point (as the generator turns whole floats into ints), any other in its shortest
    /// round-trip spelling, which Swift and Python share.
    static func spell(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 { return String(Int64(v)) }
        return "\(v)"
    }

    private static func quote(_ s: String, into out: inout String) {
        out += "\""
        for scalar in s.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    let hex = String(scalar.value, radix: 16)
                    out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
    }
}
