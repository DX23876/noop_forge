import XCTest
@testable import StrandCore

/// The font file reader behind the theme font import (theme engine plan, decision 9): held to the bundled fonts'
/// manifest, refusing what it cannot read, and never crashing on bytes it is handed.
final class FontFileInfoTests: XCTestCase {

    // MARK: - Oracle: the bundled fonts against manifest.json

    private static var bundledDirectory: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }   // FontFileInfoTests.swift, StrandCoreTests, Tests, StrandCore
        return url.appendingPathComponent("StrandDesign/Sources/StrandDesign/Resources/Fonts/Bundled")
    }

    private func manifestFamilies() throws -> [[String: Any]] {
        let url = Self.bundledDirectory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: url) else {
            throw XCTSkip("The bundled fonts are not beside the package in this checkout")
        }
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        return try XCTUnwrap(object["families"] as? [[String: Any]])
    }

    func testEveryBundledFontReadsAsItsManifestSays() throws {
        let families = try manifestFamilies()
        XCTAssertGreaterThan(families.count, 0)
        for family in families {
            let name = try XCTUnwrap(family["family"] as? String)
            let directory = try XCTUnwrap(family["directory"] as? String)
            let files = try XCTUnwrap(family["files"] as? [String])
            let infos = try files.map { file -> FontFileInfo in
                let url = Self.bundledDirectory.appendingPathComponent(directory).appendingPathComponent(file)
                do { return try FontFileInfo.read(contentsOf: url) } catch {
                    XCTFail("\(name)/\(file): \(error)"); throw error
                }
            }
            // The manifest describes the family: weights over all files, a script covered when every sample
            // character is mapped by at least one file, tnum when any file offers it.
            let variable = infos.contains { $0.axes.contains { $0.tag == "wght" } }
            XCTAssertEqual(variable, family["variable"] as? Bool, "\(name): variable")
            XCTAssertEqual(infos.map(\.weightMin).min(), family["weightMin"] as? Int, "\(name): weightMin")
            XCTAssertEqual(infos.map(\.weightMax).max(), family["weightMax"] as? Int, "\(name): weightMax")
            XCTAssertEqual(infos.contains(where: \.tabularFigures), family["tabularFigures"] as? Bool, "\(name): tnum")
            let scripts = FontScript.allCases.filter { script in
                let lackingEverywhere = infos.map { info in
                    Set(info.missing.first { $0.script == script }?.codePoints ?? [])
                }.reduce(Set(script.sampleCodePoints)) { $0.intersection($1) }
                return lackingEverywhere.isEmpty
            }
            XCTAssertEqual(scripts.map(\.rawValue), family["scripts"] as? [String], "\(name): scripts")
            if files.count == 1 {
                XCTAssertEqual(infos[0].hasGermanPolishGlyphs, family["hasGermanPolishGlyphs"] as? Bool, "\(name): de/pl")
            }
            for info in infos {
                XCTAssertEqual(info.familyName, name, "\(name): family name")
                XCTAssertEqual(info.outlines, .trueType)
            }
        }
    }

    func testAStaticFamilyReadsItsStyleAndWeight() throws {
        let url = Self.bundledDirectory.appendingPathComponent("DMMono/DMMono-Medium.ttf")
        guard FileManager.default.fileExists(atPath: url.path) else { throw XCTSkip("bundled fonts absent") }
        let info = try FontFileInfo.read(contentsOf: url)
        XCTAssertEqual(info.familyName, "DM Mono")
        XCTAssertEqual(info.styleName, "Medium")
        XCTAssertEqual(info.weightMin, 500)
        XCTAssertEqual(info.weightMax, 500)
        XCTAssertFalse(info.variable)
        XCTAssertTrue(info.fixedPitch)
        XCTAssertNotNil(info.postScriptName)
    }

    // MARK: - Synthetic fonts

    func testACFFFontWithFormat12AndMacRomanNamesReads() throws {
        let font = SyntheticFont(outlines: .cff, macRomanFamily: [0x43, 0x61, 0x66, 0x8E], // "Café"
                                 ranges: [(0x41, 0x5A), (0x61, 0x7A), (0x1F600, 0x1F600)],
                                 weightClass: 700, italic: true, fixedPitch: false, tnum: true,
                                 wght: (300, 900)).bytes
        let info = try FontFileInfo.read(Data(font))
        XCTAssertEqual(info.outlines, .cff)
        XCTAssertEqual(info.familyName, "Café")
        XCTAssertEqual(info.styleName, "Bold Italic")
        XCTAssertEqual(info.weightMin, 300)
        XCTAssertEqual(info.weightMax, 900)
        XCTAssertTrue(info.italic)
        XCTAssertTrue(info.variable)
        XCTAssertTrue(info.tabularFigures)
        XCTAssertEqual(info.scripts, [.latin])
        XCTAssertFalse(info.hasGermanPolishGlyphs)
        let cyrillic = try XCTUnwrap(info.missing.first { $0.script == .cyrillic })
        XCTAssertEqual(cyrillic.codePoints.count, 64)
        XCTAssertEqual(info.missing.first { $0.script == .latinExtended }?.characters, "Łłąężćńśź")
    }

    func testTheWindowsEnglishNameWinsOverTheMacRomanOne() throws {
        let font = SyntheticFont(outlines: .trueType, macRomanFamily: [0x4D, 0x61, 0x63], windowsFamily: "Windows Name",
                                 ranges: [(0x20, 0x7E)], weightClass: 400, italic: false, fixedPitch: true, tnum: false,
                                 wght: nil).bytes
        let info = try FontFileInfo.read(Data(font))
        XCTAssertEqual(info.familyName, "Windows Name")
        XCTAssertEqual(info.weightMin, 400)
        XCTAssertFalse(info.variable)
        XCTAssertTrue(info.fixedPitch)
        XCTAssertFalse(info.tabularFigures)
    }

    // MARK: - Refusals

    func testCollectionsWebFontsAndGarbageAreRefusedByType() {
        func error(_ bytes: [UInt8]) -> FontFileError? {
            do { _ = try FontFileInfo.read(Data(bytes)); return nil } catch { return error as? FontFileError }
        }
        XCTAssertEqual(error(Array("ttcf".utf8) + [UInt8](repeating: 0, count: 40)), .collection)
        XCTAssertEqual(error(Array("wOFF".utf8) + [UInt8](repeating: 0, count: 40)), .woff)
        XCTAssertEqual(error(Array("wOF2".utf8) + [UInt8](repeating: 0, count: 40)), .woff2)
        XCTAssertEqual(error(Array("%PDF-1.7".utf8)), .notAFont)
        XCTAssertEqual(error([]), .notAFont)
        XCTAssertEqual(error([0, 1, 0, 0, 0]), .truncated)
        XCTAssertEqual(error([0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), .malformed(table: "directory"))
    }

    func testAFileOverTheLimitIsRefusedBeforeItIsRead() throws {
        let big = Data(count: FontFileInfo.maxFileBytes + 1)
        XCTAssertThrowsError(try FontFileInfo.read(big)) {
            XCTAssertEqual($0 as? FontFileError, .tooLarge(bytes: FontFileInfo.maxFileBytes + 1, limit: FontFileInfo.maxFileBytes))
        }
        XCTAssertThrowsError(try FontFileInfo.read(contentsOf: URL(fileURLWithPath: "/nonexistent/font.ttf"))) {
            XCTAssertEqual($0 as? FontFileError, .unreadable)
        }
    }

    func testCountsThatClaimMoreThanTheTableHoldAreMalformed() throws {
        var font = SyntheticFont(outlines: .trueType, macRomanFamily: [0x41], ranges: [(0x41, 0x5A)],
                                 weightClass: 400, italic: false, fixedPitch: false, tnum: false, wght: nil)
        font.groupCountOverride = 0xFFFF_FFFF
        XCTAssertThrowsError(try FontFileInfo.read(Data(font.bytes))) {
            XCTAssertEqual($0 as? FontFileError, .malformed(table: "cmap"))
        }
    }

    func testAFontWithoutANameTableIsMissingIt() throws {
        var font = SyntheticFont(outlines: .trueType, macRomanFamily: [0x41], ranges: [(0x41, 0x5A)],
                                 weightClass: 400, italic: false, fixedPitch: false, tnum: false, wght: nil)
        font.dropName = true
        XCTAssertThrowsError(try FontFileInfo.read(Data(font.bytes))) {
            XCTAssertEqual($0 as? FontFileError, .missingTable("name"))
        }
    }

    // MARK: - Fuzz: untrusted bytes never crash

    private func smallFont() throws -> [UInt8] {
        let url = Self.bundledDirectory.appendingPathComponent("DMMono/DMMono-Regular.ttf")
        if let data = try? Data(contentsOf: url) { return [UInt8](data) }
        return SyntheticFont(outlines: .trueType, macRomanFamily: [0x41], ranges: [(0x41, 0x5A), (0x400, 0x4FF)],
                             weightClass: 400, italic: false, fixedPitch: false, tnum: true, wght: (100, 900)).bytes
    }

    func testEveryTruncationOfAFontIsRefusedOrReadWithoutCrashing() throws {
        let font = try smallFont()
        let whole = try FontFileInfo.read(bytes: font, length: font.count)
        var read = 0
        for length in 0..<font.count {
            if (try? FontFileInfo.read(bytes: font, length: length)) != nil { read += 1 }
        }
        // Tables end close to the file's end; a cut through any of them is refused.
        XCTAssertLessThan(read, 8)
        XCTAssertFalse(whole.familyName.isEmpty)
    }

    func testRandomByteFlipsNeverCrash() throws {
        let original = try smallFont()
        var rng = SplitMix64(seed: 0xF0_47_F1_1E)
        // Flips concentrated in the directory and the first tables' headers, where offsets and counts live, and a
        // share anywhere in the file.
        for round in 0..<3000 {
            var bytes = original
            let flips = 1 + Int(rng.next() % 6)
            for _ in 0..<flips {
                let reach = round % 3 == 0 ? bytes.count : min(bytes.count, 2048)
                let at = Int(rng.next() % UInt64(reach))
                bytes[at] = UInt8(truncatingIfNeeded: rng.next())
            }
            _ = try? FontFileInfo.read(bytes: bytes, length: bytes.count)
        }
        // Every flip of every directory byte to 0xFF, where the largest claims come from.
        for at in 0..<min(original.count, 12 + 16 * 32) {
            var bytes = original
            bytes[at] = 0xFF
            _ = try? FontFileInfo.read(bytes: bytes, length: bytes.count)
        }
    }

    func testRandomTablesInsideAValidDirectoryNeverCrash() throws {
        var rng = SplitMix64(seed: 42)
        for _ in 0..<500 {
            var font = SyntheticFont(outlines: .trueType, macRomanFamily: [0x41], ranges: [(0x41, 0x5A)],
                                     weightClass: 400, italic: false, fixedPitch: false, tnum: true, wght: (100, 900))
            font.scramble = { table in
                var t = table
                for _ in 0..<4 where !t.isEmpty { t[Int(rng.next() % UInt64(t.count))] = UInt8(truncatingIfNeeded: rng.next()) }
                return t
            }
            _ = try? FontFileInfo.read(Data(font.bytes))
        }
    }
}

// MARK: - Helpers

private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// A minimal sfnt built from parts: enough tables for the reader, with a format 12 `cmap`.
private struct SyntheticFont {
    var outlines: FontFileInfo.Outlines
    var macRomanFamily: [UInt8]
    var windowsFamily: String? = nil
    var ranges: [(UInt32, UInt32)]
    var weightClass: UInt16
    var italic: Bool
    var fixedPitch: Bool
    var tnum: Bool
    var wght: (Double, Double)?
    var groupCountOverride: UInt32? = nil
    var dropName = false
    var scramble: (([UInt8]) -> [UInt8])? = nil

    init(outlines: FontFileInfo.Outlines, macRomanFamily: [UInt8], windowsFamily: String? = nil,
         ranges: [(UInt32, UInt32)], weightClass: UInt16, italic: Bool, fixedPitch: Bool, tnum: Bool,
         wght: (Double, Double)?) {
        self.outlines = outlines; self.macRomanFamily = macRomanFamily; self.windowsFamily = windowsFamily
        self.ranges = ranges; self.weightClass = weightClass; self.italic = italic; self.fixedPitch = fixedPitch
        self.tnum = tnum; self.wght = wght
    }

    private static func u16(_ v: UInt16) -> [UInt8] { [UInt8(v >> 8), UInt8(v & 0xFF)] }
    private static func u32(_ v: UInt32) -> [UInt8] { [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)] }
    private static func fixed(_ v: Double) -> [UInt8] { u32(UInt32(bitPattern: Int32(v * 65536))) }

    private var cmap: [UInt8] {
        var sub = Self.u16(12) + Self.u16(0)
        let groups = ranges.count
        sub += Self.u32(UInt32(16 + groups * 12)) + Self.u32(0) + Self.u32(groupCountOverride ?? UInt32(groups))
        var glyph: UInt32 = 1
        for (start, end) in ranges {
            sub += Self.u32(start) + Self.u32(end) + Self.u32(glyph)
            glyph += end - start + 1
        }
        return Self.u16(0) + Self.u16(1) + Self.u16(3) + Self.u16(10) + Self.u32(12) + sub
    }

    private var name: [UInt8] {
        var strings: [(platform: UInt16, encoding: UInt16, language: UInt16, id: UInt16, bytes: [UInt8])] = [
            (1, 0, 0, 1, macRomanFamily),
            (3, 1, 0x0409, 2, Array("Bold Italic".utf16).flatMap { Self.u16($0) }),
        ]
        if let windowsFamily { strings.append((3, 1, 0x0409, 1, Array(windowsFamily.utf16).flatMap { Self.u16($0) })) }
        var records: [UInt8] = [], storage: [UInt8] = []
        for s in strings {
            records += Self.u16(s.platform) + Self.u16(s.encoding) + Self.u16(s.language) + Self.u16(s.id)
            records += Self.u16(UInt16(s.bytes.count)) + Self.u16(UInt16(storage.count))
            storage += s.bytes
        }
        return Self.u16(0) + Self.u16(UInt16(strings.count)) + Self.u16(UInt16(6 + records.count)) + records + storage
    }

    private var head: [UInt8] {
        var t = [UInt8](repeating: 0, count: 54)
        t.replaceSubrange(12..<16, with: Self.u32(0x5F0F_3CF5))
        t.replaceSubrange(44..<46, with: Self.u16(italic ? 0x2 : 0))
        return t
    }

    private var os2: [UInt8] {
        var t = [UInt8](repeating: 0, count: 96)
        t.replaceSubrange(4..<6, with: Self.u16(weightClass))
        t.replaceSubrange(62..<64, with: Self.u16(italic ? 0x1 : 0x40))
        return t
    }

    private var post: [UInt8] {
        var t = [UInt8](repeating: 0, count: 32)
        t.replaceSubrange(0..<4, with: Self.u32(0x0003_0000))
        t.replaceSubrange(12..<16, with: Self.u32(fixedPitch ? 1 : 0))
        return t
    }

    private var gsub: [UInt8] {
        // Header (10 bytes), then a feature list with two records: 'liga' and, when asked, 'tnum'.
        let tags: [UInt32] = tnum ? [0x6C69_6761, 0x746E_756D] : [0x6C69_6761]
        var list = Self.u16(UInt16(tags.count))
        for tag in tags { list += Self.u32(tag) + Self.u16(0) }
        var out: [UInt8] = []
        for value: UInt16 in [1, 0, 0, 10, 0] { out += Self.u16(value) }
        return out + list
    }

    private var fvar: [UInt8]? {
        guard let wght else { return nil }
        // Step by step: the older compiler that builds the release gives up on the long sum.
        var out: [UInt8] = []
        for value: UInt16 in [1, 0, 16, 2, 1, 20, 0, 8] { out += Self.u16(value) }
        out += Self.u32(0x7767_6874)
        out += Self.fixed(wght.0)
        out += Self.fixed(400)
        out += Self.fixed(wght.1)
        out += Self.u16(0)
        out += Self.u16(256)
        return out
    }

    var bytes: [UInt8] {
        var tables: [(String, [UInt8])] = [("cmap", cmap), ("head", head), ("OS/2", os2), ("post", post), ("GSUB", gsub)]
        if !dropName { tables.append(("name", name)) }
        if let fvar { tables.append(("fvar", fvar)) }
        switch outlines {
        case .trueType: tables += [("glyf", [0, 0, 0, 0]), ("loca", [0, 0, 0, 0])]
        case .cff: tables.append(("CFF ", [1, 0, 4, 1]))
        }
        if let scramble { tables = tables.map { ($0.0, scramble($0.1)) } }
        tables.sort { $0.0 < $1.0 }
        let magic: UInt32 = outlines == .cff ? 0x4F54_544F : 0x0001_0000
        var out = Self.u32(magic) + Self.u16(UInt16(tables.count)) + Self.u16(0) + Self.u16(0) + Self.u16(0)
        var offset = 12 + tables.count * 16
        var body: [UInt8] = []
        for (tag, data) in tables {
            out += Array(tag.utf8) + Self.u32(0) + Self.u32(UInt32(offset)) + Self.u32(UInt32(data.count))
            var padded = data
            while padded.count % 4 != 0 { padded.append(0) }
            body += padded
            offset += padded.count
        }
        return out + body
    }
}
