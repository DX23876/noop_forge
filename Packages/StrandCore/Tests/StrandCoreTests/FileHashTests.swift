import XCTest
@testable import StrandCore

final class FileHashTests: XCTestCase {
    private func file(bytes: Int) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("filehash-\(UUID().uuidString)")
        XCTAssertTrue(FileManager.default.createFile(atPath: url.path, contents: nil))
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(bytes))
        try handle.close()
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    func testKnownDigests() throws {
        XCTAssertEqual(try FileHash.sha256Hex(of: file(bytes: 0)),
                       "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        let abc = try file(bytes: 0)
        try Data("abc".utf8).write(to: abc)
        XCTAssertEqual(try FileHash.sha256Hex(of: abc), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testStopsWhenTheCallerIsCancelled() throws {
        XCTAssertThrowsError(try FileHash.sha256Hex(of: file(bytes: 10)) { throw CancellationError() })
    }

    #if canImport(Darwin)
    /// A task has no pool of its own: the plain loop held all 512 MB here, which ended the app on a phone at every backup.
    func testHashingInATaskKeepsNothing() async throws {
        let url = try file(bytes: 512 << 20)
        let grown = try await Task.detached {
            let before = Self.footprint()
            var most = 0
            _ = try FileHash.sha256Hex(of: url) { most = max(most, Self.footprint() - before) }
            return most
        }.value
        XCTAssertLessThan(grown, 100 << 20)
    }

    private static func footprint() -> Int {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Int(info.phys_footprint)
    }
    #endif
}
