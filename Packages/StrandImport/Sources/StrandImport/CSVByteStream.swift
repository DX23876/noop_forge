import Foundation

/// A CSV reader that never holds more than one record: bytes go in chunk by chunk, records come out one by one.
/// `CSVTable` reads a file whole, which a heart-rate log of several hundred megabytes does not allow on a phone.
///
/// Quoted fields (with doubled quotes and line breaks inside), a byte-order mark, `\r\n` and the delimiters `,`, `;`
/// and tab are understood; the delimiter is the most frequent of the three in the first line. A record longer than
/// `maxRecordBytes` is dropped, so a file without line breaks cannot grow the buffer without end.
final class CSVByteStream {
    static let maxRecordBytes = 1 << 20
    static let maxFields = 4096

    /// The record being handed out: its bytes without quotes and separators, and where each field ends.
    private(set) var bytes: [UInt8] = []
    private var ends: [Int] = []
    private(set) var droppedRecords = 0

    private var delimiter: UInt8?
    private var firstLine: [UInt8] = []
    private var quoted = false
    private var quoteClosed = false
    private var overlong = false
    private let onRecord: (CSVByteStream) throws -> Void

    init(onRecord: @escaping (CSVByteStream) throws -> Void) {
        self.onRecord = onRecord
        bytes.reserveCapacity(256)
        ends.reserveCapacity(16)
    }

    var fieldCount: Int { ends.count }
    /// True when the file separates fields with `;`, the form in which a decimal comma can appear.
    var usesSemicolon: Bool { delimiter == UInt8(ascii: ";") }

    func field(_ index: Int) -> ArraySlice<UInt8> {
        guard index >= 0, index < ends.count else { return [] }
        return bytes[(index == 0 ? 0 : ends[index - 1])..<ends[index]]
    }

    func text(_ index: Int) -> String {
        String(decoding: field(index), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func number(_ index: Int) -> Double? { ByteFields.number(field(index), decimalComma: usesSemicolon) }

    func feed(_ data: Data) throws {
        try data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard delimiter == nil else { return try consume(raw) }
            // The first line decides the delimiter, so it is collected before anything is split.
            let newline = raw.firstIndex(of: 10)
            firstLine.append(contentsOf: raw[..<(newline ?? raw.count)])
            guard newline != nil || firstLine.count > Self.maxRecordBytes else { return }
            try settleDelimiter()
            if let newline { try consume(UnsafeRawBufferPointer(rebasing: raw[newline...])) }
        }
    }

    /// The last record of a file that does not end in a line break.
    func finish() throws {
        if delimiter == nil { try settleDelimiter() }
        if !bytes.isEmpty || !ends.isEmpty || overlong { try endRecord() }
    }

    private func settleDelimiter() throws {
        if firstLine.starts(with: [0xEF, 0xBB, 0xBF]) { firstLine.removeFirst(3) }
        var counts: [UInt8: Int] = [:]
        var inQuotes = false
        for byte in firstLine {
            if byte == 34 { inQuotes.toggle() }
            else if !inQuotes, byte == 44 || byte == 59 || byte == 9 { counts[byte, default: 0] += 1 }
        }
        delimiter = [44, 59, 9].max { counts[$0, default: 0] < counts[$1, default: 0] }
        let line = firstLine
        firstLine = []
        try line.withUnsafeBytes { try consume($0) }
    }

    private func consume(_ raw: UnsafeRawBufferPointer) throws {
        let separator = delimiter ?? 44
        for byte in raw {
            if quoted {
                if byte == 34 { quoted = false; quoteClosed = true } else { append(byte) }
                continue
            }
            switch byte {
            case 34:
                // A second quote right after the closing one is an escaped quote inside the field.
                if quoteClosed { append(34) }
                quoted = true
            case separator:
                if ends.count < Self.maxFields { ends.append(bytes.count) } else { overlong = true }
                quoteClosed = false
                continue
            case 10:
                try endRecord()
            case 13:
                break
            default:
                append(byte)
            }
            quoteClosed = false
        }
    }

    private func append(_ byte: UInt8) {
        if bytes.count >= Self.maxRecordBytes {
            overlong = true
            quoted = false
        } else if !overlong {
            bytes.append(byte)
        }
    }

    private func endRecord() throws {
        defer {
            bytes.removeAll(keepingCapacity: true)
            ends.removeAll(keepingCapacity: true)
            quoted = false; quoteClosed = false; overlong = false
        }
        if overlong { droppedRecords += 1; return }
        if bytes.isEmpty, ends.isEmpty { return }
        ends.append(bytes.count)
        try onRecord(self)
    }
}

/// Numbers and instants out of raw bytes, without a `String` or a `DateFormatter` per row: an export holds tens of
/// millions of them.
enum ByteFields {
    static func trimmed(_ field: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        var slice = field
        while let first = slice.first, first == 32 || first == 9 { slice.removeFirst() }
        while let last = slice.last, last == 32 || last == 9 { slice.removeLast() }
        return slice
    }

    /// A finite number, or nil for an empty field, `NaN` or text.
    static func number(_ field: ArraySlice<UInt8>, decimalComma: Bool = false) -> Double? {
        let slice = trimmed(field)
        guard !slice.isEmpty, slice.count <= 40 else { return nil }
        var mantissa = 0, digits = 0, fraction = 0
        var seenPoint = false, plain = true
        for byte in slice {
            if byte >= 48, byte <= 57 {
                digits += 1
                if digits > 15 { plain = false; break }
                mantissa = mantissa * 10 + Int(byte - 48)
                if seenPoint { fraction += 1 }
            } else if !seenPoint, byte == 46 || (decimalComma && byte == 44) {
                seenPoint = true
            } else { plain = false; break }
        }
        if plain, digits > 0 { return Double(mantissa) / powersOfTen[fraction] }
        var text = String(decoding: slice, as: UTF8.self)
        if decimalComma { text = text.replacingOccurrences(of: ",", with: ".") }
        guard let value = Double(text), value.isFinite else { return nil }
        return value
    }

    private static let powersOfTen: [Double] = (0...15).map { pow(10, Double($0)) }

    /// Unix seconds of an ISO instant: `2026-03-01T08:15:00Z`, with or without a fraction, with `T` or a space, with
    /// `Z`, `+02:00`, `+0200` or no offset at all, which means UTC (every timestamp of these files is UTC). A bare
    /// date is its midnight. nil for anything else, impossible dates included.
    static func epoch(_ field: ArraySlice<UInt8>) -> Int? {
        let b = trimmed(field)
        let start = b.startIndex
        guard b.count >= 10, b.count <= 40, b[start + 4] == 45, b[start + 7] == 45,
              let year = digits(b, start, 4), let month = digits(b, start + 5, 2), let day = digits(b, start + 8, 2),
              (1...12).contains(month), day >= 1, day <= daysInMonth(year, month) else { return nil }
        var seconds = dayNumber(year, month, day) * 86_400
        if b.count == 10 { return seconds }
        guard b.count >= 16, b[start + 10] == 84 || b[start + 10] == 32, b[start + 13] == 58,
              let hour = digits(b, start + 11, 2), let minute = digits(b, start + 14, 2),
              hour < 24, minute < 60 else { return nil }
        seconds += hour * 3600 + minute * 60
        var at = start + 16
        if at < b.endIndex, b[at] == 58 {
            guard let second = digits(b, at + 1, 2), second <= 60 else { return nil }
            seconds += min(second, 59)
            at += 3
        }
        if at < b.endIndex, b[at] == 46 {
            at += 1
            while at < b.endIndex, b[at] >= 48, b[at] <= 57 { at += 1 }
        }
        while at < b.endIndex, b[at] == 32 { at += 1 }
        if at == b.endIndex || (b[at] == 90 && at + 1 == b.endIndex) { return seconds }
        guard b[at] == 43 || b[at] == 45, let offsetHours = digits(b, at + 1, 2) else { return nil }
        let rest = at + 3
        let minutesAt = rest < b.endIndex && b[rest] == 58 ? rest + 1 : rest
        let offsetMinutes = minutesAt < b.endIndex ? digits(b, minutesAt, 2) : 0
        guard let offsetMinutes, offsetHours <= 14, offsetMinutes < 60,
              minutesAt == b.endIndex || minutesAt + 2 == b.endIndex else { return nil }
        let offset = offsetHours * 3600 + offsetMinutes * 60
        return b[at] == 43 ? seconds - offset : seconds + offset
    }

    private static func digits(_ b: ArraySlice<UInt8>, _ from: Int, _ count: Int) -> Int? {
        guard from + count <= b.endIndex else { return nil }
        var value = 0
        for index in from..<(from + count) {
            guard b[index] >= 48, b[index] <= 57 else { return nil }
            value = value * 10 + Int(b[index] - 48)
        }
        return value
    }

    private static func daysInMonth(_ year: Int, _ month: Int) -> Int {
        switch month {
        case 2: return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// Days since 1970-01-01 in the Gregorian calendar.
    private static func dayNumber(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        return era * 146_097 + yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear - 719_468
    }
}
