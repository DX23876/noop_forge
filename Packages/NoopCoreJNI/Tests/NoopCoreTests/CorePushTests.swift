import Foundation
import StrandPush
import WhoopStore
import XCTest
@testable import NoopCore

/// The push operations Android's worker calls (`CorePush`), driven as the Kotlin loop drives them: the GET, then
/// `push.start`, then `push.next` / POST / `push.deliver` until `finished`. The token never reaches the core.
final class CorePushTests: XCTestCase {
    private let url = "https://receiver.example/push"
    private let source = "3a3486dd-5030-4e17-a00d-a781399890f9"

    private func object(_ json: String?) -> [String: Any] {
        (json.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] }) ?? [:]
    }

    private func call(_ op: String, _ args: [String: Any], store: WhoopStore? = nil) async -> [String: Any] {
        object(await CorePush.run(op, args, store: store))
    }

    private func capabilities(_ version: String, _ streams: [String]) -> String {
        let doc = #"{"type":"capabilities","protocolVersion":"\#(version)","receiverStateId":"\#(UUID().uuidString.lowercased())","streams":[\#(streams.map { "\"\($0)\"" }.joined(separator: ","))]}"#
        return Data(doc.utf8).base64EncodedString()
    }

    /// Acknowledges a batch body exactly, as a receiver would.
    private func ack(_ base64: String) -> String {
        let body = Data(base64Encoded: base64)!
        let header = try! JSONSerialization.jsonObject(with: body.split(separator: 0x0A)[0]) as! [String: Any]
        let ack: [String: Any] = ["protocolVersion": header["protocolVersion"]!, "batchId": header["batchId"]!,
                                  "stream": header["stream"]!, "deviceId": header["deviceId"]!,
                                  "endCursor": header["endCursor"]!, "acceptedRows": header["recordCount"]!,
                                  "status": "accepted"]
        return try! JSONSerialization.data(withJSONObject: ack).base64EncodedString()
    }

    func testValidateAnswersTheProblemOrTheNormalisedUrl() async {
        let ok = await call("push.validate", ["url": " HTTPS://Example.COM:443/push "])
        XCTAssertEqual(ok["valid"] as? Bool, true)
        XCTAssertEqual(ok["url"] as? String, "https://example.com/push")
        let bad = await call("push.validate", ["url": "http://example.com/push"])
        XCTAssertEqual(bad["problem"] as? String, "HTTP_REQUIRES_LOCAL_ADDRESS")
        let tailnet = await call("push.validate", ["url": "http://100.101.1.2:8080/push"])
        XCTAssertEqual(tailnet["cleartext"] as? Bool, true)
    }

    func testTheCapabilityRequestCarriesNoToken() async {
        let request = await call("push.capabilitiesRequest", ["url": url])
        let headers = request["headers"] as? [String: String] ?? [:]
        XCTAssertNil(headers["Authorization"])
        XCTAssertEqual(headers["NOOP-Push-Accept-Version"], "1.1,1.0")
    }

    func testAFailedCapabilityAnswerSettlesWithoutTheDatabase() async {
        let start = await call("push.start", ["url": url, "sourceId": source, "failure": "DNS_LOOKUP"])
        let settled = start["settled"] as? [String: Any]
        XCTAssertEqual(settled?["state"] as? String, "retry")
        XCTAssertEqual((settled?["failure"] as? [String: Any])?["code"] as? String, "DNS_LOOKUP")
        let auth = await call("push.start", ["url": url, "sourceId": source, "status": 401, "body": ""])
        XCTAssertEqual((auth["settled"] as? [String: Any])?["state"] as? String, "terminal")
    }

    func testTheCapabilityAnswerIsReadWithoutADatabase() async {
        let ok = await call("push.capabilities", ["status": 200, "body": capabilities("1.0", ["hrSample"])])
        XCTAssertEqual(ok["ok"] as? Bool, true)
        XCTAssertEqual(ok["streams"] as? [String], ["hrSample"])
        XCTAssertEqual(ok["offered"] as? Int, 12)
        let bad = await call("push.capabilities", ["status": 503, "body": ""])
        XCTAssertEqual((bad["failure"] as? [String: Any])?["retryable"] as? Bool, true)
        XCTAssertEqual((bad["failure"] as? [String: Any])?["code"] as? String, "HTTP_SERVER")
    }

    func testAWholeRunSendsTheFoodLogAndSettlesComplete() async throws {
        let store = try await WhoopStore.inMemory()
        let entry = FoodLogEntry(id: "e1", loggedAt: 1_797_420_600, day: "2026-12-16", foodId: nil, name: "Rice",
                                 grams: 150, per100g: nil, totals: ["energy_kcal": 195], origin: .quick,
                                 createdAt: 1_797_420_600, updatedAt: 1_797_420_600)
        _ = try await store.saveFoodLogEntries([entry])
        let start = await call("push.start", ["url": url, "sourceId": source, "status": 200,
                                              "body": capabilities("1.1", ["food"]), "today": "2026-12-16",
                                              "timeZone": "Europe/Berlin", "maxDevices": 1], store: store)
        let session = try XCTUnwrap(start["session"] as? String)
        XCTAssertEqual(start["protocolVersion"] as? String, "1.1")
        XCTAssertEqual(start["offered"] as? Int, 13)
        var streams: [String] = []
        for _ in 0..<10 {
            let next = await call("push.next", ["session": session])
            if let finished = next["finished"] as? [String: Any] {
                XCTAssertEqual((finished["outcome"] as? [String: Any])?["state"] as? String, "complete")
                XCTAssertEqual(finished["acceptedRecords"] as? Int, 1)
                break
            }
            let batch = try XCTUnwrap(next["batch"] as? [String: Any])
            streams.append(batch["stream"] as? String ?? "")
            XCTAssertNil((batch["headers"] as? [String: String])?["Authorization"])
            _ = await call("push.deliver", ["session": session, "status": 200, "body": ack(batch["body"] as! String)])
        }
        XCTAssertEqual(streams, ["food"])
        let gone = await call("push.next", ["session": session])
        XCTAssertEqual(gone["error"] as? String, "session")
    }

    func testTheInboxRoundHandsOverAndReturnsTheAcknowledgement() async {
        let request = await call("push.inboxRequest", ["url": url])
        XCTAssertEqual(request["url"] as? String, "https://receiver.example/push/inbox")
        XCTAssertEqual(request["ackUrl"] as? String, "https://receiver.example/push/inbox/ack")
        let body = #"{"type":"inbox","protocolVersion":"1.1","items":[{"id":"core-test-\#(UUID().uuidString)","kind":"foodBlock","text":"x"},{"id":"other","kind":"note","text":"y"}]}"#
        _ = FoodBlockInbox.shared.takeQueued()
        let report = await call("push.inboxProcess", ["url": url, "status": 200, "body": Data(body.utf8).base64EncodedString()])
        XCTAssertEqual(report["outcome"] as? String, "received")
        XCTAssertEqual(report["handedOver"] as? Int, 1)
        XCTAssertNotNil(report["ack"] as? String)
        let taken = await call("push.inboxTake", [:])
        XCTAssertEqual(taken["texts"] as? [String], ["x"])
    }

    func testLegacyProgressIsAdoptedOnce() async {
        CorePush.store.set(nil, forKey: PushLegacyProgress.adoptedKey)
        let first = await call("push.adoptLegacy", ["entries": ["append.hrSample.abc.row": 12, "append.hrSample.abc.key": "k",
                                                               "known_devices": ["ns:strap"], "enabled": true]])
        XCTAssertEqual(first["adopted"] as? Int, 3)
        let again = await call("push.adoptLegacy", ["entries": ["append.hrSample.abc.row": 13]])
        XCTAssertEqual(again["adopted"] as? Int, 0)
        for key in CorePush.store.keys(withPrefix: "") where key.hasPrefix("append.hrSample.abc") || key == "known_devices" {
            CorePush.store.set(nil, forKey: key)
        }
        CorePush.store.set(nil, forKey: PushLegacyProgress.adoptedKey)
    }
}
