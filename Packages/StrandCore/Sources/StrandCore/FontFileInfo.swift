import Foundation

/// What a font file the wearer imports says about itself, read from its own tables (theme engine plan, decision 9).
///
/// The import dialog on both platforms shows the family name, the weights, whether the font is variable, the scripts
/// it covers and the characters it lacks, before the file is kept. This reader is pure and platform-neutral: it reads
/// the sfnt table directory of a TrueType (`glyf`) or CFF OpenType (`OTTO`) file and the `name`, `cmap`, `OS/2`,
/// `head`, `post`, `fvar` and `GSUB` tables, nothing else. The file is untrusted: every offset and length is checked
/// against the bytes with overflow-safe arithmetic, nothing is allocated from a count the file claims, and a file
/// that does not hold together is refused with a `FontFileError` instead of read in part.
///
/// The script coverage uses exactly the sample characters that produced the bundled fonts' `manifest.json`
/// (`Packages/StrandDesign/Sources/StrandDesign/Resources/Fonts/Bundled`), so an imported font and a bundled one are
/// judged alike; `FontFileInfoTests` holds the reader to that manifest.
public struct FontFileInfo: Equatable, Sendable, Codable {

    /// How the glyphs are drawn: quadratic TrueType outlines or CFF (PostScript) ones.
    public enum Outlines: String, Equatable, Sendable, Codable { case trueType, cff }

    /// One design axis of a variable font (`fvar`), such as `wght` or `wdth`.
    public struct Axis: Equatable, Sendable, Codable {
        public let tag: String
        public let minValue: Double
        public let defaultValue: Double
        public let maxValue: Double
    }

    /// The sample characters of one script that the font does not map, as code points.
    public struct MissingCharacters: Equatable, Sendable, Codable {
        public let script: FontScript
        public let codePoints: [UInt32]
        /// The missing characters as text, for a warning.
        public var characters: String {
            String(String.UnicodeScalarView(codePoints.compactMap(Unicode.Scalar.init)))
        }
    }

    public let outlines: Outlines
    /// Typographic family (name ID 16), else the family (name ID 1).
    public let familyName: String
    /// Typographic subfamily (name ID 17), else the subfamily (name ID 2), such as "Bold Italic".
    public let styleName: String?
    /// The PostScript name (name ID 6), which font registration on both platforms keys on.
    public let postScriptName: String?
    /// The weight range: the `fvar` `wght` axis, else `OS/2` `usWeightClass` for both ends (400 without `OS/2`).
    public let weightMin: Int
    public let weightMax: Int
    /// `OS/2` fsSelection ITALIC or `head` macStyle italic.
    public let italic: Bool
    /// The font carries an `fvar` table with at least one axis.
    public let variable: Bool
    public let axes: [Axis]
    /// `post` isFixedPitch: every glyph has the same advance (a monospaced face).
    public let fixedPitch: Bool
    /// The `GSUB` table offers the `tnum` feature (figures of equal width).
    public let tabularFigures: Bool
    /// The scripts whose every sample character the font maps, in `FontScript` order.
    public let scripts: [FontScript]
    /// The characters German and Polish text needs beyond A to Z: ä ö ü ß ł ą ę ż.
    public let hasGermanPolishGlyphs: Bool
    /// For every script not fully covered, the sample characters that are missing.
    public let missing: [MissingCharacters]

    /// Larger files are refused before they are read. The largest bundled family is under 2 MB; a full CJK font
    /// is around 20 MB.
    public static let maxFileBytes = 48 * 1024 * 1024

    /// Reads a font file from disk, refusing one over `maxFileBytes` before loading it.
    public static func read(contentsOf url: URL) throws -> FontFileInfo {
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.intValue
        if let size, size > maxFileBytes { throw FontFileError.tooLarge(bytes: size, limit: maxFileBytes) }
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { throw FontFileError.unreadable }
        return try read(data)
    }

    /// Reads a font from its bytes.
    public static func read(_ data: Data) throws -> FontFileInfo {
        if data.count > maxFileBytes { throw FontFileError.tooLarge(bytes: data.count, limit: maxFileBytes) }
        let bytes = [UInt8](data)
        return try FontFileParser(bytes: bytes, length: bytes.count).info()
    }

    /// Reads the first `length` bytes of `bytes` without copying them; the fuzz tests cut one font at every length.
    static func read(bytes: [UInt8], length: Int) throws -> FontFileInfo {
        let length = max(0, min(length, bytes.count))
        if length > maxFileBytes { throw FontFileError.tooLarge(bytes: length, limit: maxFileBytes) }
        return try FontFileParser(bytes: bytes, length: length).info()
    }
}

/// The scripts the theme font picker reports, with the manifest's identifiers as raw values.
public enum FontScript: String, CaseIterable, Equatable, Sendable, Codable {
    case latin
    case latinExtended = "latin-ext"
    case cyrillic
    case greek
    case vietnamese

    /// The characters a font must map to count as covering the script. The same sets the bundled manifest was
    /// computed with: A to Z and a to z; the Polish letters of Latin Extended-A; U+0410 to U+044F; U+03B1 to U+03C9
    /// with U+0391 and U+03A9; and a Vietnamese sample.
    public var sampleCodePoints: [UInt32] {
        switch self {
        case .latin: return Array(0x41...0x5A) + Array(0x61...0x7A)
        case .latinExtended: return [0x141, 0x142, 0x105, 0x119, 0x17C, 0x107, 0x144, 0x15B, 0x17A]
        case .cyrillic: return Array(0x410...0x44F)
        case .greek: return Array(0x3B1...0x3C9) + [0x391, 0x3A9]
        case .vietnamese: return [0x1EA1, 0x1EA3, 0x1EC7, 0x1B0, 0x1A1, 0x1EF9]
        }
    }

    /// ä ö ü ß ł ą ę ż, the manifest's `hasGermanPolishGlyphs`.
    public static let germanPolishCodePoints: [UInt32] = [0xE4, 0xF6, 0xFC, 0xDF, 0x142, 0x105, 0x119, 0x17C]
}

/// Why a font file was refused.
public enum FontFileError: Error, Equatable, Sendable {
    /// Over `FontFileInfo.maxFileBytes`.
    case tooLarge(bytes: Int, limit: Int)
    /// A TrueType or OpenType collection (`.ttc`, `.otc`); one face per file is accepted.
    case collection
    /// A web font (WOFF or WOFF2); the app takes the desktop `.ttf` or `.otf`.
    case woff
    case woff2
    /// Not a TrueType or OpenType font at all.
    case notAFont
    /// The file ends before its table directory or one of its tables does.
    case truncated
    /// A table contradicts itself (an offset or a count out of its bounds); `table` names it.
    case malformed(table: String)
    /// A table every usable font carries is missing.
    case missingTable(String)
    /// The `name` table holds no readable family name.
    case noFamilyName
    /// The file could not be read from disk.
    case unreadable

    /// A stable identifier for the wire and the app's message lookup.
    public var code: String {
        switch self {
        case .tooLarge: return "tooLarge"
        case .collection: return "collection"
        case .woff: return "woff"
        case .woff2: return "woff2"
        case .notAFont: return "notAFont"
        case .truncated: return "truncated"
        case .malformed: return "malformed"
        case .missingTable: return "missingTable"
        case .noFamilyName: return "noFamilyName"
        case .unreadable: return "unreadable"
        }
    }
}

// MARK: - Bounded reading

/// A window onto the font's bytes. Every read is checked against the window; nothing is copied.
private struct Window {
    let bytes: [UInt8]
    let start: Int
    let count: Int
    let table: String

    /// `count` bytes at `offset` lie inside the window (overflow-safe).
    func contains(_ offset: Int, _ length: Int) -> Bool {
        guard offset >= 0, length >= 0 else { return false }
        let (end, overflow) = offset.addingReportingOverflow(length)
        return !overflow && end <= count
    }

    func u8(_ at: Int) throws -> UInt8 {
        guard contains(at, 1) else { throw FontFileError.malformed(table: table) }
        return bytes[start + at]
    }

    func u16(_ at: Int) throws -> UInt16 {
        guard contains(at, 2) else { throw FontFileError.malformed(table: table) }
        return UInt16(bytes[start + at]) << 8 | UInt16(bytes[start + at + 1])
    }

    func u32(_ at: Int) throws -> UInt32 {
        guard contains(at, 4) else { throw FontFileError.malformed(table: table) }
        let i = start + at
        return UInt32(bytes[i]) << 24 | UInt32(bytes[i + 1]) << 16 | UInt32(bytes[i + 2]) << 8 | UInt32(bytes[i + 3])
    }

    /// A 32-bit offset, length or count from the file as an `Int`; it does not fit on a 32-bit target
    /// (watch, older Android) above `Int32.max`, and no font file is that large.
    func offset32(_ at: Int) throws -> Int {
        guard let value = Int(exactly: try u32(at)) else { throw FontFileError.malformed(table: table) }
        return value
    }

    func i32(_ at: Int) throws -> Int32 { Int32(bitPattern: try u32(at)) }

    func tag(_ at: Int) throws -> String {
        let v = try u32(at)
        let scalars = [v >> 24, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF].map { b -> Character in
            (0x20...0x7E).contains(b) ? Character(Unicode.Scalar(UInt8(b))) : "?"
        }
        return String(scalars)
    }

    /// The sub-window of `length` bytes at `offset`.
    func window(_ offset: Int, _ length: Int, table: String? = nil) throws -> Window {
        guard contains(offset, length) else { throw FontFileError.malformed(table: table ?? self.table) }
        return Window(bytes: bytes, start: start + offset, count: length, table: table ?? self.table)
    }

    /// From `offset` to the end of the window.
    func tail(_ offset: Int) throws -> Window {
        guard offset >= 0, offset <= count else { throw FontFileError.malformed(table: table) }
        return Window(bytes: bytes, start: start + offset, count: count - offset, table: table)
    }
}

/// `a * b`, or nil on overflow.
private func product(_ a: Int, _ b: Int) -> Int? {
    let (p, overflow) = a.multipliedReportingOverflow(by: b)
    return overflow ? nil : p
}

// MARK: - Parser

private struct FontFileParser {
    let file: Window
    private var tables: [String: Window] = [:]

    init(bytes: [UInt8], length: Int) {
        file = Window(bytes: bytes, start: 0, count: max(0, min(length, bytes.count)), table: "file")
    }

    func info() throws -> FontFileInfo {
        var parser = self
        let outlines = try parser.readDirectory()
        return try parser.describe(outlines)
    }

    private mutating func readDirectory() throws -> FontFileInfo.Outlines {
        guard file.count >= 4 else { throw file.count == 0 ? FontFileError.notAFont : FontFileError.truncated }
        let magic = try file.u32(0)
        let outlines: FontFileInfo.Outlines
        switch magic {
        case 0x0001_0000, 0x7472_7565: outlines = .trueType   // 1.0, 'true'
        case 0x4F54_544F: outlines = .cff                     // 'OTTO'
        case 0x7474_6366: throw FontFileError.collection      // 'ttcf'
        case 0x774F_4646: throw FontFileError.woff            // 'wOFF'
        case 0x774F_4632: throw FontFileError.woff2           // 'wOF2'
        default: throw FontFileError.notAFont
        }
        guard file.count >= 12 else { throw FontFileError.truncated }
        let numTables = Int(try file.u16(4))
        guard numTables > 0 else { throw FontFileError.malformed(table: "directory") }
        // At most 65535 records of 16 bytes: the check below bounds the loop by the file, not by the claim.
        guard file.contains(12, numTables * 16) else { throw FontFileError.truncated }
        for i in 0..<numTables {
            let record = 12 + i * 16
            let tag = try file.tag(record)
            let offset = try file.offset32(record + 8)
            let length = try file.offset32(record + 12)
            guard file.contains(offset, length) else { throw FontFileError.truncated }
            if tables[tag] == nil { tables[tag] = try file.window(offset, length, table: tag) }
        }
        for required in ["cmap", "name", "head"] where tables[required] == nil {
            throw FontFileError.missingTable(required)
        }
        switch outlines {
        case .trueType where tables["glyf"] == nil || tables["loca"] == nil:
            throw FontFileError.missingTable("glyf")
        case .cff where tables["CFF "] == nil && tables["CFF2"] == nil:
            throw FontFileError.missingTable("CFF ")
        default: break
        }
        return outlines
    }

    private func describe(_ outlines: FontFileInfo.Outlines) throws -> FontFileInfo {
        // Required tables, so the force-free lookups below cannot miss.
        guard let nameTable = tables["name"], let cmapTable = tables["cmap"], let head = tables["head"] else {
            throw FontFileError.missingTable("name")
        }
        guard try head.u32(12) == 0x5F0F_3CF5 else { throw FontFileError.malformed(table: "head") }
        let macStyle = try head.u16(44)

        let names = try NameTable(nameTable)
        guard let family = names.best(16) ?? names.best(1) else { throw FontFileError.noFamilyName }
        let style = names.best(17) ?? names.best(2)
        let postScript = names.best(6)

        var weightClass = 400
        var fsSelection: UInt16 = 0
        if let os2 = tables["OS/2"] {
            weightClass = Int(try os2.u16(4))
            fsSelection = try os2.u16(62)
        }
        let axes = try tables["fvar"].map(Self.axes) ?? []
        var weightMin = weightClass, weightMax = weightClass
        if let wght = axes.first(where: { $0.tag == "wght" }) {
            weightMin = Int(wght.minValue)
            weightMax = Int(wght.maxValue)
        }
        let fixedPitch = try tables["post"].map { try $0.u32(12) != 0 } ?? false
        let tnum = try tables["GSUB"].map(Self.hasTabularFigures) ?? false

        let cmap = try CharacterMap(cmapTable)
        var scripts: [FontScript] = [], missing: [FontFileInfo.MissingCharacters] = []
        for script in FontScript.allCases {
            let lacking = try script.sampleCodePoints.filter { try !cmap.maps($0) }
            if lacking.isEmpty { scripts.append(script) } else { missing.append(.init(script: script, codePoints: lacking)) }
        }
        let germanPolish = try FontScript.germanPolishCodePoints.allSatisfy { try cmap.maps($0) }

        return FontFileInfo(
            outlines: outlines, familyName: family, styleName: style, postScriptName: postScript,
            weightMin: weightMin, weightMax: weightMax,
            italic: fsSelection & 0x1 != 0 || macStyle & 0x2 != 0,
            variable: !axes.isEmpty, axes: axes, fixedPitch: fixedPitch, tabularFigures: tnum,
            scripts: scripts, hasGermanPolishGlyphs: germanPolish, missing: missing)
    }

    /// The `fvar` axis records. Fixed 16.16 values become doubles.
    private static func axes(_ fvar: Window) throws -> [FontFileInfo.Axis] {
        let axesOffset = Int(try fvar.u16(4))
        let axisCount = Int(try fvar.u16(8))
        let axisSize = Int(try fvar.u16(10))
        guard axisSize >= 20, let span = product(axisCount, axisSize), fvar.contains(axesOffset, span) else {
            throw FontFileError.malformed(table: "fvar")
        }
        return try (0..<axisCount).map { i in
            let at = axesOffset + i * axisSize
            return .init(tag: try fvar.tag(at),
                         minValue: Double(try fvar.i32(at + 4)) / 65536,
                         defaultValue: Double(try fvar.i32(at + 8)) / 65536,
                         maxValue: Double(try fvar.i32(at + 12)) / 65536)
        }
    }

    /// Whether the `GSUB` feature list names `tnum`.
    private static func hasTabularFigures(_ gsub: Window) throws -> Bool {
        let featureListOffset = Int(try gsub.u16(6))
        guard featureListOffset != 0 else { return false }
        let list = try gsub.tail(featureListOffset)
        let count = Int(try list.u16(0))
        guard list.contains(2, count * 6) else { throw FontFileError.malformed(table: "GSUB") }
        for i in 0..<count {
            if try list.u32(2 + i * 6) == 0x746E_756D { return true }   // 'tnum'
        }
        return false
    }
}

// MARK: - name

private struct NameTable {
    private struct Record { let platform: UInt16; let encoding: UInt16; let language: UInt16; let id: UInt16; let text: String }
    private var records: [Record] = []

    init(_ table: Window) throws {
        let count = Int(try table.u16(2))
        let storageOffset = Int(try table.u16(4))
        guard table.contains(6, count * 12) else { throw FontFileError.malformed(table: "name") }
        let storage = try table.tail(storageOffset)
        for i in 0..<count {
            let at = 6 + i * 12
            let platform = try table.u16(at), encoding = try table.u16(at + 2), language = try table.u16(at + 4)
            let id = try table.u16(at + 6)
            // Only the names this reader reports are decoded.
            guard [1, 2, 6, 16, 17].contains(id) else { continue }
            let length = Int(try table.u16(at + 8)), offset = Int(try table.u16(at + 10))
            let raw = try storage.window(offset, length)
            guard let text = Self.decode(raw, platform: platform, encoding: encoding) else { continue }
            let trimmed = text.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{0}")))
            if !trimmed.isEmpty {
                records.append(Record(platform: platform, encoding: encoding, language: language, id: id, text: trimmed))
            }
        }
    }

    /// The name with this ID in the most portable record: Windows Unicode English (US), any Unicode-platform record,
    /// another Windows English record, any Windows record, Mac Roman English, then whatever else decoded.
    func best(_ id: UInt16) -> String? {
        let candidates = records.filter { $0.id == id }
        func rank(_ r: Record) -> Int {
            switch (r.platform, r.encoding) {
            case (3, 1), (3, 10):
                if r.language == 0x0409 { return 0 }
                return r.language & 0x3FF == 0x09 ? 2 : 3
            case (0, _): return 1
            case (1, 0): return r.language == 0 ? 4 : 5
            default: return 6
            }
        }
        return candidates.min { rank($0) < rank($1) }?.text
    }

    private static func decode(_ raw: Window, platform: UInt16, encoding: UInt16) -> String? {
        switch (platform, encoding) {
        case (0, _), (3, 0), (3, 1), (3, 10):
            var units: [UInt16] = []
            units.reserveCapacity(raw.count / 2)
            var i = 0
            while i + 1 < raw.count {
                units.append(UInt16(raw.bytes[raw.start + i]) << 8 | UInt16(raw.bytes[raw.start + i + 1]))
                i += 2
            }
            return String(decoding: units, as: UTF16.self)
        case (1, 0):
            var scalars = String.UnicodeScalarView()
            for i in 0..<raw.count {
                let b = raw.bytes[raw.start + i]
                let value = b < 0x80 ? UInt32(b) : UInt32(macRomanHigh[Int(b) - 0x80])
                if let scalar = Unicode.Scalar(value) { scalars.append(scalar) }
            }
            return String(scalars)
        default:
            return nil
        }
    }

    /// Mac OS Roman, 0x80 to 0xFF.
    private static let macRomanHigh: [UInt16] = [
        0x00C4, 0x00C5, 0x00C7, 0x00C9, 0x00D1, 0x00D6, 0x00DC, 0x00E1, 0x00E0, 0x00E2, 0x00E4, 0x00E3, 0x00E5, 0x00E7, 0x00E9, 0x00E8,
        0x00EA, 0x00EB, 0x00ED, 0x00EC, 0x00EE, 0x00EF, 0x00F1, 0x00F3, 0x00F2, 0x00F4, 0x00F6, 0x00F5, 0x00FA, 0x00F9, 0x00FB, 0x00FC,
        0x2020, 0x00B0, 0x00A2, 0x00A3, 0x00A7, 0x2022, 0x00B6, 0x00DF, 0x00AE, 0x00A9, 0x2122, 0x00B4, 0x00A8, 0x2260, 0x00C6, 0x00D8,
        0x221E, 0x00B1, 0x2264, 0x2265, 0x00A5, 0x00B5, 0x2202, 0x2211, 0x220F, 0x03C0, 0x222B, 0x00AA, 0x00BA, 0x03A9, 0x00E6, 0x00F8,
        0x00BF, 0x00A1, 0x00AC, 0x221A, 0x0192, 0x2248, 0x2206, 0x00AB, 0x00BB, 0x2026, 0x00A0, 0x00C0, 0x00C3, 0x00D5, 0x0152, 0x0153,
        0x2013, 0x2014, 0x201C, 0x201D, 0x2018, 0x2019, 0x00F7, 0x25CA, 0x00FF, 0x0178, 0x2044, 0x20AC, 0x2039, 0x203A, 0xFB01, 0xFB02,
        0x2021, 0x00B7, 0x201A, 0x201E, 0x2030, 0x00C2, 0x00CA, 0x00C1, 0x00CB, 0x00C8, 0x00CD, 0x00CE, 0x00CF, 0x00CC, 0x00D3, 0x00D4,
        0xF8FF, 0x00D2, 0x00DA, 0x00DB, 0x00D9, 0x0131, 0x02C6, 0x02DC, 0x00AF, 0x02D8, 0x02D9, 0x02DA, 0x00B8, 0x02DD, 0x02DB, 0x02C7,
    ]
}

// MARK: - cmap

/// The best Unicode subtable of `cmap` (format 4 or 12), queried per code point without building the whole map.
private struct CharacterMap {
    private enum Subtable { case format4(Window, segCount: Int), format12(Window, groups: Int), none }
    private let subtable: Subtable

    /// The preference order fontTools' `getBestCmap` uses, which the bundled manifest was computed with.
    private static let preference: [(UInt16, UInt16)] = [(3, 10), (0, 6), (0, 4), (3, 1), (0, 3), (0, 2), (0, 1), (0, 0)]

    init(_ cmap: Window) throws {
        let count = Int(try cmap.u16(2))
        guard cmap.contains(4, count * 8) else { throw FontFileError.malformed(table: "cmap") }
        var found: [String: Int] = [:]   // "platform/encoding" → first subtable offset
        for i in 0..<count {
            let at = 4 + i * 8
            let key = "\(try cmap.u16(at))/\(try cmap.u16(at + 2))"
            if found[key] == nil { found[key] = try cmap.offset32(at + 4) }
        }
        var chosen = Subtable.none
        for (platform, encoding) in Self.preference {
            guard let offset = found["\(platform)/\(encoding)"] else { continue }
            let sub = try cmap.tail(offset)
            switch try sub.u16(0) {
            case 4:
                let segCountX2 = Int(try sub.u16(6))
                guard segCountX2 % 2 == 0, segCountX2 > 0, sub.contains(14, segCountX2 * 4 + 2) else {
                    throw FontFileError.malformed(table: "cmap")
                }
                chosen = .format4(sub, segCount: segCountX2 / 2)
            case 12:
                let groups = try sub.offset32(12)
                guard let span = product(groups, 12), sub.contains(16, span) else {
                    throw FontFileError.malformed(table: "cmap")
                }
                chosen = .format12(sub, groups: groups)
            default:
                continue
            }
            break
        }
        subtable = chosen
    }

    /// Whether `c` maps to a glyph other than .notdef.
    func maps(_ c: UInt32) throws -> Bool {
        switch subtable {
        case .none:
            return false
        case let .format4(t, segCount):
            guard c <= 0xFFFF else { return false }
            let endCodes = 14, startCodes = 16 + segCount * 2
            let deltas = startCodes + segCount * 2, rangeOffsets = deltas + segCount * 2
            // The first segment whose end code is at or above c (end codes ascend in a well-formed table).
            var lo = 0, hi = segCount
            while lo < hi {
                let mid = (lo + hi) / 2
                if UInt32(try t.u16(endCodes + mid * 2)) < c { lo = mid + 1 } else { hi = mid }
            }
            guard lo < segCount else { return false }
            let start = UInt32(try t.u16(startCodes + lo * 2))
            guard start <= c else { return false }
            let delta = UInt32(try t.u16(deltas + lo * 2))
            let rangeOffsetAt = rangeOffsets + lo * 2
            let rangeOffset = Int(try t.u16(rangeOffsetAt))
            if rangeOffset == 0 { return (c &+ delta) & 0xFFFF != 0 }
            let glyphAt = rangeOffsetAt + rangeOffset + Int(c - start) * 2
            // A glyph index outside the subtable is a broken entry; it maps nothing.
            guard t.contains(glyphAt, 2) else { return false }
            let glyph = UInt32(try t.u16(glyphAt))
            return glyph != 0 && (glyph &+ delta) & 0xFFFF != 0
        case let .format12(t, groups):
            var lo = 0, hi = groups
            while lo < hi {
                let mid = (lo + hi) / 2
                if try t.u32(16 + mid * 12 + 4) < c { lo = mid + 1 } else { hi = mid }
            }
            guard lo < groups else { return false }
            let at = 16 + lo * 12
            let start = try t.u32(at), startGlyph = try t.u32(at + 8)
            guard start <= c else { return false }
            return startGlyph &+ (c - start) != 0
        }
    }
}
