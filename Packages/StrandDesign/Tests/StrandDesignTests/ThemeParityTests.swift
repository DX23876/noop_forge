import XCTest
@testable import StrandDesign

/// Both phones draw a theme with the same values. `Tools/gen_themes.py` writes the list of every resolved value of every
/// bundled theme, and of one theme that writes every key there is, into `ThemeFixtures/resolved`. This test builds the
/// same list from the iPhone's types by reflection, Android's `ThemeParityTest` from its own. A property added on one
/// phone only, or a default that differs, is in one list and not in the other.
final class ThemeParityTests: XCTestCase {
    private static var fixtures: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<4 { url.deleteLastPathComponent() }
        return url.appendingPathComponent("StrandCore/Tests/ThemeFixtures")
    }

    private func expected(_ id: String) throws -> [String: String] {
        let data = try Data(contentsOf: Self.fixtures.appendingPathComponent("resolved/\(id).json"))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String]).mapValues(Self.plain)
    }

    func testEveryBundledThemeResolvesToTheSharedValues() throws {
        for theme in ThemeCatalog.all { check(theme, try expected(theme.id)) }
    }

    func testAThemeWithEveryKeyResolvesToTheSharedValues() throws {
        let file = try Data(contentsOf: Self.fixtures.appendingPathComponent("complete/complete.json"))
        let values = try expected("complete")
        XCTAssertFalse(values.values.contains("null"), "a key the complete theme leaves out is not tested")
        check(try JSONDecoder().decode(Theme.self, from: file), values)
    }

    private func check(_ theme: Theme, _ expected: [String: String]) {
        let own = Self.resolved(theme)
        for path in Set(own.keys).union(expected.keys).sorted() where own[path] != expected[path] {
            XCTFail("\(theme.id) \(path): iPhone \(own[path] ?? "has no such value"), shared list \(expected[path] ?? "has no such value")")
        }
    }

    /// Every stored property of `Theme`, the groups with a default as `ResolvedTheme` draws them.
    private static func resolved(_ theme: Theme) -> [String: String] {
        let r = ResolvedTheme(theme)
        let drawn: [String: Any] = [
            "washes": r.resolvedWashes, "scene": r.resolvedScene, "chrome": r.resolvedChrome, "tabBar": r.resolvedTabBar,
            "controls": r.controls, "sectionLabel": r.sectionLabel, "typography": r.typography, "charts": r.charts,
            "sleepStages": r.sleepStages, "rating": r.rating, "header": r.header, "night": r.night, "pulse": r.pulse, "burn": r.burn, "age": r.age, "intake": r.intake, "trail": r.trail,
            "background": theme.background ?? ThemeDefaults.background, "scriptFallbacks": theme.scriptFallbacks ?? [:],
        ]
        var out: [String: String] = [:]
        for child in Mirror(reflecting: theme).children {
            let name = child.label ?? ""
            flatten(drawn[name] ?? child.value, name, &out)
        }
        return out
    }

    private static func flatten(_ value: Any, _ path: String, _ out: inout [String: String]) {
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            if let some = mirror.children.first { flatten(some.value, path, &out) } else { out[path] = "null" }
            return
        }
        switch value {
        case let v as ThemeColorPair: out[path] = plain("\(v.light) \(v.dark)")
        case let v as String: out[path] = plain(v)
        case let v as Bool: out[path] = v ? "true" : "false"
        case let v as Int: out[path] = "\(v)"
        case let v as Double: out[path] = v == v.rounded() ? "\(Int(v))" : "\(v)"
        case let v as [String: String]: for (key, text) in v { out["\(path).\(key)"] = plain(text) }
        default:
            if let raw = (value as? any RawRepresentable)?.rawValue as? String {
                out[path] = plain(raw)
            } else if mirror.displayStyle == .collection {
                for (i, child) in mirror.children.enumerated() { flatten(child.value, "\(path)[\(i)]", &out) }
            } else {
                for child in mirror.children { flatten(child.value, "\(path).\(child.label ?? "")", &out) }
            }
        }
    }

    /// Names as both languages can spell them: `filledPill` and `FILLED_PILL` are one.
    private static func plain(_ text: String) -> String {
        text.lowercased().filter { $0.isLetter || $0.isNumber || "#.- ".contains($0) }
    }
}
