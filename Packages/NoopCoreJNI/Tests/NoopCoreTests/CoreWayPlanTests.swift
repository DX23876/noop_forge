import StrandCore
import StrandImport
import StrandTraining
import WhoopStore
import XCTest
@testable import NoopCore

/// The route planner as Android calls it: from the first tap to the list, to a file and back.
@MainActor
final class CoreWayPlanTests: XCTestCase {
    func testFromATapToTheListAndToAFile() async throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("wayplan-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = try await WhoopStore.inMemory()
        func call(_ op: String, _ args: [String: Any] = [:]) async throws -> [String: Any] {
            let base: [String: Any] = ["now": 1_790_000_000, "timeZone": "UTC", "folder": home.appendingPathComponent("maps").path]
            let out = await CoreWayPlan.run(op, base.merging(args) { $1 }, store: store, reader: StoreReader(store: store, activeDeviceId: "my-whoop", registeredWhoopIds: ["my-whoop"]))
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
        }
        var state = try await call("wayplan.edit", ["action": "family", "family": "walking"])
        XCTAssertEqual(state["isReady"] as? Bool, false); XCTAssertEqual(state["family"] as? String, "walking"); XCTAssertEqual((state["shapes"] as? [Any])?.count, 3)
        for (lat, lon) in [(50.0, 8.0), (50.02, 8.0)] {
            state = try await call("wayplan.edit", ["plan": try XCTUnwrap(state["plan"]), "action": "add", "lat": lat, "lon": lon, "metersPerSecond": 1.25])
        }
        XCTAssertEqual(try XCTUnwrap(state["meters"] as? Double), 2_224, accuracy: 3); XCTAssertEqual(state["seconds"] as? Double, 1_800)
        XCTAssertEqual((state["noteTexts"] as? [String])?.count, 1, "straight lines are called what they are"); XCTAssertNil(state["creditText"]); XCTAssertEqual(state["hasMapData"] as? Bool, false)
        let saved = try await call("wayplan.save", ["plan": try XCTUnwrap(state["plan"]), "name": "Canal"]), id = try XCTUnwrap(saved["id"] as? String)
        let own = await CoreOwnRoutes.run("routes.own", ["now": 1_790_000_000, "timeZone": "UTC"], store: store)
        let list = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(own.utf8)) as? [String: Any])
        let planned = try XCTUnwrap((list["planned"] as? [[String: Any]])?.first)
        XCTAssertEqual(planned["title"] as? String, "Canal"); XCTAssertEqual(planned["name"] as? String, "Canal"); XCTAssertEqual(planned["polyline"] as? String, state["polyline"] as? String); XCTAssertEqual(planned["canBeFollowed"] as? Bool, true)

        let file = home.appendingPathComponent("a.gpx").path
        let written = try await call("wayplan.file", ["id": id, "whole": true, "title": "Walk", "path": file]); XCTAssertEqual(written["ok"] as? Bool, true)
        let named = try await call("wayplan.file", ["id": id, "whole": true, "title": "Walk", "directory": home.path]), place = try XCTUnwrap(named["path"] as? String)
        XCTAssertTrue(place.hasPrefix(home.path) && place.hasSuffix(".gpx") && FileManager.default.fileExists(atPath: place), place)
        let again = try await call("wayplan.bring", ["file": file, "name": "a.gpx", "family": "walking"]); XCTAssertEqual(again["id"] as? String, id)
        let open = try await call("wayplan.open", ["id": id]); XCTAssertEqual(open["name"] as? String, "Canal"); XCTAssertEqual(((open["state"] as? [String: Any])?["points"] as? [Any])?.count, 2)
        let look = try await call("wayplan.look", ["way": "plan:\(id)"])
        XCTAssertNotNil(look["meters"], "\(look)"); XCTAssertNil(look["reliefM"], "heights are not known"); XCTAssertEqual((look["sections"] as? [Any])?.count, 0)
        let lost = try await call("wayplan.look", ["way": "plan:gone"]); XCTAssertEqual(lost.count, 0)
        let odd = try await call("wayplan.look", ["way": "nonsense"]); XCTAssertEqual(odd["error"] as? String, "args")
        let early = try await call("wayplan.before", ["way": "plan:\(id)", "maxHR": 190, "sex": "male"])
        XCTAssertEqual(early.count, 0, "without a pace nobody can say when it ends")
        // Marked, found and sorted.
        func shelf(_ op: String, _ args: [String: Any]) async throws -> [String: Any] {
            let out = await CoreOwnRoutes.run(op, args.merging(["now": 1_790_000_000, "timeZone": "UTC"]) { a, _ in a }, store: store)
            return try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(out.utf8)) as? [String: Any], out)
        }
        let line = try XCTUnwrap(planned["polyline"] as? String)
        var mark = try await shelf("routes.favourite", ["way": "plan:\(id)", "polyline": line]); XCTAssertEqual(mark["isFavourite"] as? Bool, false)
        mark = try await shelf("routes.favourite", ["way": "plan:\(id)", "polyline": line, "on": true]); XCTAssertEqual(mark["isFavourite"] as? Bool, true)
        let shelved = try await shelf("routes.own", [:])
        let items = try XCTUnwrap(shelved["items"])
        let found = try await shelf("routes.shelf", ["items": items, "search": "can", "order": "nearest", "lat": 50.01, "lon": 8.0])
        let row = try XCTUnwrap((found["rows"] as? [[String: Any]])?.first)
        XCTAssertEqual(row["id"] as? String, "plan:\(id)"); XCTAssertEqual(try XCTUnwrap(row["awayM"] as? Double), 1_112, accuracy: 3)
        let none = try await shelf("routes.shelf", ["items": items, "search": "river"]); XCTAssertEqual((none["rows"] as? [Any])?.count, 0); XCTAssertNotNil(none["emptyText"])
        // Both ways round, several files at once, and cut in two.
        let turned = try await call("wayplan.edit", ["plan": try XCTUnwrap(state["plan"]), "action": "reverse"])
        XCTAssertEqual(((turned["points"] as? [[String: Any]])?.first)?["lat"] as? Double, 50.02); XCTAssertEqual(turned["canSplit"] as? [Bool], [false, false])
        let all = try await call("wayplan.bringAll", ["files": [["file": file, "name": "a.gpx"], ["file": "/nowhere", "name": "b.fit"]], "family": "walking"])
        XCTAssertEqual(all["ids"] as? [String], [id]); XCTAssertEqual((all["noteTexts"] as? [String])?.count, 2)
        let long = try await call("wayplan.edit", ["plan": try XCTUnwrap(state["plan"]), "action": "add", "lat": 50.03, "lon": 8.0])
        let parts = try await call("wayplan.split", ["plan": try XCTUnwrap(long["plan"]), "index": 1, "name": "Canal"]), halves = try XCTUnwrap(parts["ids"] as? [String])
        XCTAssertEqual(halves.count, 2)
        for half in halves { _ = try await call("wayplan.delete", ["id": half]) }
        _ = try await call("wayplan.delete", ["id": id])
        let gone = try await call("wayplan.open", ["id": id]); XCTAssertEqual(gone["error"] as? String, "notFound"); XCTAssertNotNil(gone["text"])
        try Data("no".utf8).write(to: URL(fileURLWithPath: file))
        let bad = try await call("wayplan.bring", ["file": file]); XCTAssertEqual(bad["error"] as? String, "file")
        let ground = try await call("wayplan.ground", ["lat": 50, "lon": 8]); XCTAssertEqual((ground["ways"] as? [Any])?.count, 0)
        var files = try await call("wayplan.files"); XCTAssertEqual(files["hides"] as? Bool, true)
        files = try await call("wayplan.files", ["hides": false]); XCTAssertEqual(files["hides"] as? Bool, false)
        for (op, args) in [("wayplan.edit", ["action": "add"]), ("wayplan.edit", ["plan": ["x": 1]]), ("wayplan.save", [:]), ("wayplan.pace", ["family": "chess"])] as [(String, [String: Any])] {
            let r = try await call(op, args); XCTAssertEqual(r["error"] as? String, "args", op)
        }
    }

    func testAnExportedWorkoutLeavesOutThePrivatePlace() async throws {
        let store = try await WhoopStore.inMemory(), out = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).gpx")
        defer { try? FileManager.default.removeItem(at: out) }
        let lats = (0...100).map { 50 + Double($0) * 30 / 111_195 }
        let args: [String: Any] = ["format": "gpx", "path": out.path, "startTs": 1_790_000_000, "endTs": 1_790_001_000, "sport": "Running", "source": "manual", "lat": lats, "lon": lats.map { _ in 8.0 }]
        let reader = StoreReader(store: store, activeDeviceId: "strap", registeredWhoopIds: ["strap"])
        func points() throws -> Int { try XCTUnwrap(CourseFile.read(Data(contentsOf: out))).points.count }
        var answer = await CoreRouteExport.run(args, reader: reader); XCTAssertEqual(answer, #"{"ok":true}"#); XCTAssertEqual(try points(), 101)
        _ = await CoreWays.run("ways.savePlace", ["lat": 50.0, "lon": 8.0, "radiusM": 500], store: store)
        answer = await CoreRouteExport.run(args, reader: reader); XCTAssertEqual(answer, #"{"ok":true}"#); XCTAssertLessThan(try points(), 88)
        _ = await CoreWays.run("ways.savePlace", ["lat": 50.014, "lon": 8.0, "radiusM": 2_000], store: store)
        answer = await CoreRouteExport.run(args, reader: reader); XCTAssertTrue(answer.contains("privatePlaces"), answer)
    }
}
