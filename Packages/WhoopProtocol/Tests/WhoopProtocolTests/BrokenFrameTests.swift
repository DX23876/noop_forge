import XCTest
@testable import WhoopProtocol

/// A frame whose checksums hold can still say nonsense: other firmware, a wrong clock, a cut record. Every decoder answers.
final class BrokenFrameTests: XCTestCase {
    private let rounds = ProcessInfo.processInfo.environment["BROKEN_TEXT_ROUNDS"].flatMap(Int.init) ?? 2_000
    private var state: UInt64 = 0x9E37_79B9_7F4A_7C15

    private func next(_ below: Int) -> Int {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Int((z ^ (z >> 31)) % UInt64(max(1, below)))
    }

    private func payload(from real: [UInt8]) -> [UInt8] {
        var out = real
        for _ in 0...next(12) where !out.isEmpty {
            let at = next(out.count)
            switch next(6) {
            case 0: if next(4) == 0 { out.removeSubrange(at...) }
            case 1: out.replaceSubrange(at..<min(out.count, at + 4), with: [0xFF, 0xFF, 0xFF, 0xFF])
            case 2: out.replaceSubrange(at..<min(out.count, at + 4), with: [0, 0, 0, 0x80])
            case 3: out.append(contentsOf: (0..<next(40)).map { _ in UInt8(next(256)) })
            default: out[at] = UInt8(next(256))
            }
        }
        return out
    }

    /// The same payload in the 5.0/MG envelope, both checksums right.
    private func puffin(_ payload: [UInt8]) -> [UInt8] {
        let n = payload.count + 4
        var out: [UInt8] = [0xAA, 1, UInt8(n & 0xFF), UInt8(n >> 8), 0, 1]
        let head = crc16Modbus(out, 0, 6), tail = crc32(payload)
        out += [UInt8(head & 0xFF), UInt8(head >> 8)] + payload
        return out + (0..<4).map { UInt8((tail >> (8 * UInt32($0))) & 0xFF) }
    }

    private static func bytes(_ hex: String) -> [UInt8] {
        let all = Array(hex.utf8)
        return stride(from: 0, to: all.count - 1, by: 2).compactMap { UInt8(String(decoding: all[$0...($0 + 1)], as: UTF8.self), radix: 16) }
    }

    /// Every frame of the committed samples, envelope removed.
    private func samples() throws -> [[UInt8]] {
        var out: [[UInt8]] = []
        func collect(_ value: Any) {
            if let list = value as? [Any] { list.forEach(collect) }
            if let map = value as? [String: Any] {
                for key in map.keys.sorted() {
                    if let hex = map[key] as? String, hex.hasPrefix("aa"), hex.count > 24 {
                        let raw = Self.bytes(hex)
                        out.append(Array(raw[(verifyFrame(raw, family: .whoop5).ok ? 8 : 4)..<(raw.count - 4)]))
                    } else { collect(map[key]!) }
                }
            }
        }
        for name in ["frames", "historical_frames", "frame_integrity_oracle", "decoder_oracle", "r20_optical_oracle", "whoop5_rr_oracle"] {
            guard let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources") ?? Bundle.module.url(forResource: name, withExtension: "json") else { continue }
            collect(try JSONSerialization.jsonObject(with: Data(contentsOf: url)))
        }
        return out
    }

    func testAnyFrameWithRightChecksumsGetsAnAnswer() throws {
        let samples = try samples()
        XCTAssertGreaterThan(samples.count, 20)
        var last: [DeviceFamily: [ParsedFrame]] = [:]
        for i in 0..<rounds {
            let body = payload(from: samples[next(samples.count)])
            guard body.count >= 3, body.count < 60_000 else { continue }
            let family: DeviceFamily = i % 2 == 0 ? .whoop4 : .whoop5
            let frame = family == .whoop4 ? frameFromPayload(Array(body[3...]), type: body[0], seq: body[1], cmd: body[2]) : puffin(body)
            let parsed = parseFrame(frame, family: family, collectFields: i % 5 == 0)
            last[family, default: []].append(parsed)
            if last[family]!.count >= 25 {
                let clock = [0, 1_790_000_000, Int(UInt32.max)][next(3)]
                _ = extractStreams(last[family]!, deviceClockRef: clock, wallClockRef: 1_790_000_000, family: family)
                _ = extractHistoricalStreams(last[family]!, deviceClockRef: clock, wallClockRef: 1_790_000_000, family: family)
                last[family] = []
            }
            _ = frameInspectionLine(index: i, family: family, parsed: parsed)
            _ = Whoop5RawOptical.decode(frame); _ = Whoop5RawImu.decode(frame)
            _ = HelloLockState.decode(payload: body); _ = BatteryPackInfo.decode(frame: frame); _ = BatteryPackInfo.decodeExtended(frame: frame)
            _ = BatteryPackInfo.decodeEventFrame(frame); _ = BatteryPackInfo.decodeEventPayload(body)
            _ = Whoop5Ecg.parseR17(inner: body, allowStored: true); _ = Whoop5Ecg.parseR16(inner: body)
            _ = Whoop5Ecg.decodeRaw(payload: body, bytesPerSample: next(5))
        }
    }

    func testAnyStreamOfBytesIsCutIntoFrames() throws {
        let samples = try samples()
        for family in [DeviceFamily.whoop4, .whoop5] {
            let reader = Reassembler(family: family)
            for _ in 0..<rounds {
                let body = payload(from: samples[next(samples.count)])
                guard body.count >= 3, body.count < 60_000 else { continue }
                var bytes = family == .whoop4 ? frameFromPayload(Array(body[3...]), type: body[0], seq: body[1], cmd: body[2]) : puffin(body)
                if next(3) == 0 { bytes = payload(from: bytes) }
                var at = 0
                while at < bytes.count { let end = min(bytes.count, at + 1 + next(244)); _ = reader.feed(Array(bytes[at..<end])); at = end }
            }
        }
    }

    func testAnySensorValueGetsAnAnswer() {
        let ids = ["2A37", "2A53", "2A5B", "2A63", "2ACC", "2ACD", "2ACE", "2AD1", "2AD2", "2AD3", "2AD4", "2AD5", "2AD6", "2AD8", "2AD9", "2ADA"]
        for i in 0..<rounds {
            let data = (0..<next(30)).map { _ in next(4) == 0 ? 0xFF : UInt8(next(256)) }
            _ = FTMSDecode.decode(uuid16: ids[i % ids.count], data); _ = StandardBattery.parse(data)
            _ = FitnessSensorDecode.decode(uuid16: ids[i % ids.count], data)
        }
    }
}
