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
        var entries: [QuickLine.Entry]
        var leftover: [String]
        /// Foods to choose from, for the entry at this place.
        var foods: [Food]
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

    static func run(_ op: String, _ args: [String: Any], store: WhoopStore?) async -> String? {
        let language = args["language"] as? String ?? CoreLocalization.language ?? "en"
        // Arguments that were no JSON arrive empty; that is not the same as a wearer who said nothing.
        if ["input.set", "input.line", "input.lab"].contains(op), args["text"] as? String == nil, op != "input.set" || args["alternatives"] as? [String] == nil {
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
                                          foods: found.foods.sorted { $0.key < $1.key }.map { .init(entry: $0.key, items: $0.value) }))
        case "input.lab":
            // {text}
            let answer = LabReport.read(args["text"] as? String ?? "", language: language)
            let keys = Set(answer.findings.map(\.markerKey) + answer.unassigned.compactMap(\.markerKey))
            return CoreRead.json(LabWire(
                findings: answer.findings, unassigned: answer.unassigned, dates: answer.dates, suggestedDay: answer.suggestedDay, language: answer.language,
                textTooLarge: answer.textTooLarge, severalPeople: answer.severalPeople,
                names: Dictionary(uniqueKeysWithValues: keys.compactMap { key in
                    MarkerCatalog.definition(for: key).map { (key, .init(name: $0.displayName.localizedCatalogValue, decimals: $0.decimals)) }
                })))
        default: return nil
        }
    }
}
