import Foundation
import StrandCore
import StrandImport
import StrandTraining
import WhoopStore

/// The bridge to the three readers of what the wearer says, types or photographs: a spoken set (`SpokenSet`), one line for
/// anything (`QuickLine`) and a lab report (`LabReport`). Every answer is a proposal; none of these operations stores
/// anything. The store is only read, for exercise names and foods.
enum CoreInput {
    struct SetWire: Encodable {
        /// Best first. Empty: not understood, `refusal` says why.
        var proposals: [SpokenSet.Proposal]
        var refusal: SpokenSet.Refusal?
    }
    struct LineWire: Encodable {
        struct Food: Encodable { var entry: Int; var items: [FoodItem] }
        struct Line: Encodable { var entry: Int; var line: FoodPhrase.Line }
        var entries: [QuickLine.Entry]
        var leftover: [String]
        /// Foods to choose from, for the entry at this place.
        var foods: [Food]
        /// The same foods weighed for what was said (`FoodPhrase`), ready for the cart.
        var lines: [Line] = []
    }
    struct LabWire: Encodable {
        struct Name: Encodable { var name: String; var decimals: Int }
        var findings: [LabReport.Finding]
        var unassigned: [LabReport.Unassigned]
        var dates: [LabReport.SheetDate]
        var suggestedDay: String?
        var language: String?
        var textTooLarge: Bool
        var severalPeople: Bool
        /// Shown name and decimals of every marker in the answer.
        var names: [String: Name]
    }

    private static func failed(_ what: String) -> String? { CoreRead.json(["error": what]) }

    /// The recognised words of the caller; nil when one of them has no text or no place, since a lost word could be a value.
    private static func words(_ given: Any) -> [[LabScanWord]]? {
        guard let readings = given as? [[[String: Any]]], !readings.isEmpty else { return nil }
        var out: [[LabScanWord]] = []
        for reading in readings {
            var words: [LabScanWord] = []
            for word in reading {
                func number(_ key: String) -> Double? { (word[key] as? NSNumber)?.doubleValue }
                guard let text = word["text"] as? String, let x = number("x"), let y = number("y"), let width = number("width"), let height = number("height") else { return nil }
                words.append(LabScanWord(text: text, x: x, y: y, width: width, height: height, confidence: number("confidence"), page: number("page").flatMap { Int(exactly: $0) } ?? 0))
            }
            out.append(words)
        }
        return out
    }

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore?) async -> String? {
        let language = args["language"] as? String ?? CoreLocalization.language ?? "en"
        // Arguments that were no JSON arrive empty; that is not the same as a wearer who said nothing.
        if ["input.set", "input.line", "input.lab"].contains(op), args["text"] as? String == nil, op != "input.set" || args["alternatives"] as? [String] == nil, op != "input.lab" || args["readings"] == nil || args["readings"] is NSNull {
            return failed("no text in the request")
        }
        switch op {
        case "input.set":
            // {alternatives: [text], unit: "kg"|"lb", exerciseId?, lastSet?: NativeWorkoutSet, lastSetExerciseId?, recent?: [id]}
            // An own exercise that could not be read, or a last set nobody understood, must not look like "there is none".
            var library: [TrainingExercise] = []
            do { library = try await store?.trainingExercises() ?? [] } catch { return failed("exercises: \(error)") }
            var lastSet: NativeWorkoutSet?
            if let given = args["lastSet"], !(given is NSNull) {
                lastSet = CoreMath.decode(NativeWorkoutSet.self, given)
                if lastSet == nil { return failed("lastSet could not be read") }
            }
            if library.isEmpty { library = TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises }
            let context = SpokenSet.Context(
                language: language, unit: (args["unit"] as? String).flatMap(SpokenSet.WeightUnit.init(rawValue:)) ?? .kg, exercises: library,
                currentExerciseId: args["exerciseId"] as? String, lastSet: lastSet,
                lastSetExerciseId: args["lastSetExerciseId"] as? String, recentExerciseIds: Set(args["recent"] as? [String] ?? []))
            let answers = SpokenSet.read(alternatives: args["alternatives"] as? [String] ?? [args["text"] as? String ?? ""], context: context)
            var refusal: SpokenSet.Refusal?
            if case .notUnderstood(let why)? = answers.first { refusal = why }
            return CoreRead.json(SetWire(proposals: answers.compactMap(\.proposal), refusal: refusal))
        case "input.line":
            // {text, now?: unix seconds, timeZone?: name, pounds?: bool}
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = (args["timeZone"] as? String).flatMap(TimeZone.init(identifier:)) ?? .current
            let now = (args["now"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
            let answer = QuickLine.read(args["text"] as? String ?? "", language: language, now: now, calendar: calendar, pounds: args["pounds"] as? Bool ?? false)
            guard let store else { return CoreRead.json(LineWire(entries: answer.entries, leftover: answer.leftover, foods: [])) }
            let found = await QuickLineFood.resolve(answer, store: store, now: now, calendar: calendar)
            return CoreRead.json(LineWire(entries: found.answer.entries, leftover: found.answer.leftover,
                                          foods: found.foods.sorted { $0.key < $1.key }.map { .init(entry: $0.key, items: $0.value) },
                                          lines: found.lines.sorted { $0.key < $1.key }.map { .init(entry: $0.key, line: $0.value) }))
        case "input.lab":
            // {text} for a text layer or typed lines, {readings: [[{text, x, y, width, height, confidence?, page?}]]} for a picture:
            // the words of the same pages, recognised twice.
            let answer: LabReport.Answer
            if let given = args["readings"], !(given is NSNull) {
                guard let readings = words(given) else { return failed("readings could not be read") }
                answer = LabReport.read(scans: readings, language: language)
            } else { answer = LabReport.read(args["text"] as? String ?? "", language: language) }
            let keys = Set(answer.findings.map(\.markerKey) + answer.unassigned.compactMap(\.markerKey))
            return CoreRead.json(LabWire(
                findings: answer.findings, unassigned: answer.unassigned, dates: answer.dates, suggestedDay: answer.suggestedDay, language: answer.language,
                textTooLarge: answer.textTooLarge, severalPeople: answer.severalPeople,
                names: Dictionary(uniqueKeysWithValues: keys.compactMap { key in
                    MarkerCatalog.definition(for: key).map { (key, .init(name: $0.displayName.localizedCatalogValue, decimals: $0.decimals)) }
                })))
        case "input.cards", "input.fill", "input.save", "input.undo": return await sheet(op, args, language: language, store: store)
        default: return nil
        }
    }

    // MARK: "Type anything" (`QuickLineSheet`)

    private struct FillWire: Encodable { var item: QuickLineSheet.Item?; var card: QuickLineSheet.Card?; var refusal: String? }
    private struct SavedWire: Encodable { var receipt: QuickLineSheet.Receipt?; var refusal: String? }

    private static func sheet(_ op: String, _ args: [String: Any], language: String, store: WhoopStore?) async -> String? {
        let body: UnitSystem = args["imperial"] as? Bool == true ? .imperial : .metric
        let units = QuickLineSheet.Units(body: body, distance: UnitPrefs.resolveDistance(system: body, override: args["distanceUnit"] as? String ?? ""))
        let now = (args["now"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) } ?? Date()
        if op == "input.cards" {
            // {text}
            guard let text = args["text"] as? String else { return failed("no text in the request") }
            return CoreRead.json(await QuickLineSheet.read(text, store: store, language: language, units: units, now: now))
        }
        if op == "input.undo" {
            // {receipt}
            guard let receipt = CoreMath.decode(QuickLineSheet.Receipt.self, args["receipt"]), let store else { return failed("receipt could not be read") }
            return CoreRead.json(["ok": await QuickLineSheet.undo(receipt, store: store)])
        }
        guard let item = CoreMath.decode(QuickLineSheet.Item.self, args["item"]) else { return failed("item could not be read") }
        if op == "input.fill" {
            // {item, field, value}
            switch QuickLineSheet.fill(item, field: args["field"] as? String ?? "", value: args["value"] as? String ?? "", units: units, language: language, now: now) {
            case .refused(let why): return CoreRead.json(FillWire(refusal: why))
            case .item(let next): return CoreRead.json(FillWire(item: next, card: QuickLineSheet.card(next, units: units, language: language)))
            }
        }
        // {item, token, deviceId}: one card the wearer said yes to.
        guard let store else { return CoreRead.json(["error": "noStore"]) }
        guard let token = args["token"] as? String, let deviceId = args["deviceId"] as? String else { return failed("token or deviceId is missing") }
        switch await QuickLineSheet.save(item, token: token, store: store, deviceId: deviceId, units: units, language: language, now: now) {
        case .stored(let receipt): return CoreRead.json(SavedWire(receipt: receipt))
        case .refused(let why): return CoreRead.json(SavedWire(refusal: why))
        case .failed: return CoreRead.json(["error": "write"])
        }
    }
}
