import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

/// An XML file as the parser can take it: valid UTF-8. On Android and Linux `XMLParser` ends the whole app at a name
/// or an attribute that holds a byte which is no text (FoundationXML unwraps it by force); Apple's refuses the file.
enum XMLText {
    static func parser(_ data: Data) -> XMLParser { XMLParser(data: readable(data)) }

    /// The bytes themselves when they are valid; otherwise the text in its declared encoding, or with the broken places
    /// marked, without the declaration, which would no longer be true.
    static func readable(_ data: Data) -> Data {
        let bytes = BOM.stripUTF8(data)
        let text: String
        if let bigEndian = twoByte(bytes) {
            let units = stride(from: 0, to: bytes.count - 1, by: 2).map { i -> UInt16 in
                let a = UInt16(bytes[bytes.startIndex + i]), b = UInt16(bytes[bytes.startIndex + i + 1])
                return bigEndian ? a << 8 | b : b << 8 | a
            }
            text = BOM.stripString(String(decoding: units, as: UTF16.self))
        } else if String(data: bytes, encoding: .utf8) != nil {
            return bytes
        } else {
            text = declared(bytes).flatMap { String(data: bytes, encoding: $0) } ?? String(decoding: bytes, as: UTF8.self)
        }
        guard text.hasPrefix("<?xml"), let end = text.range(of: "?>") else { return Data(text.utf8) }
        return Data(text[end.upperBound...].utf8)
    }

    /// Whether the text comes in two-byte units, and then which byte is first: by its mark or by the empty half of `<`.
    private static func twoByte(_ bytes: Data) -> Bool? {
        switch Array(bytes.prefix(2)) {
        case [0xFE, 0xFF], [0x00, 0x3C]: return true
        case [0xFF, 0xFE], [0x3C, 0x00]: return false
        default: return nil
        }
    }

    private static func declared(_ bytes: Data) -> String.Encoding? {
        let head = String(decoding: bytes.prefix(200), as: UTF8.self).lowercased()
        guard head.hasPrefix("<?xml"), let start = head.range(of: "encoding=") else { return nil }
        let name = head[start.upperBound...].dropFirst().prefix { $0 != "\"" && $0 != "'" }
        return ["iso-8859-1": .isoLatin1, "latin1": .isoLatin1, "iso-8859-15": .isoLatin1, "iso-8859-2": .isoLatin2,
                "windows-1250": .windowsCP1250, "windows-1251": .windowsCP1251, "windows-1252": .windowsCP1252,
                "windows-1253": .windowsCP1253, "windows-1254": .windowsCP1254, "shift_jis": .shiftJIS, "euc-jp": .japaneseEUC][String(name)]
    }
}
