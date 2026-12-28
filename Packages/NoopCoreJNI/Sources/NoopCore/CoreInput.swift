import Foundation
import StrandCore
import StrandImport
import StrandTraining
import WhoopStore

/// The bridge to the three readers of what the wearer says, types or photographs: a spoken set (`SpokenSet`), one line for
/// anything (`QuickLine`) and a lab report (`LabReport`). Every answer is a proposal; none of these operations stores
/// anything until the wearer says yes to a card (`input.save`) or to the ticked values of a report (`input.reportSave`).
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
        case "input.spoken", "input.spokenFill": return await spoken(op, args, language: language, store: store)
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
        case "input.report", "input.reportDay", "input.reportValue", "input.reportSave", "input.reportUndo": return await report(op, args, language: language, store: store)
        case "input.cards", "input.fill", "input.save", "input.undo": return await sheet(op, args, language: language, store: store)
        default: return nil
        }
    }

    // MARK: A spoken set in the running workout (`SpokenSetSheet`)

    /// `input.spoken` {alternatives, entry?, chosen?} reads it at the row of `entry` into `cards`, or says why not in `refusal`;
    /// without anything heard it brings the `words` alone. `input.spokenFill` {proposal, field, typed} gives the `card` again with
    /// the typed number, or nothing when it is none. `training.spokenSave` puts it into the workout.
    private static func spoken(_ op: String, _ args: [String: Any], language: String, store: WhoopStore?) async -> String? {
        struct Wire: Encodable { var words: SpokenSetSheet.Words?; var answer: SpokenSetSheet.Answer?; var card: SpokenSetSheet.Card? }
        let heard = args["alternatives"] as? [String] ?? []
        CoreStrengthRound.mirrorSettings(args)
        if op == "input.spoken", heard.isEmpty { return CoreRead.json(Wire(words: .init())) }
        let open: WorkoutDraft?, library: [TrainingExercise]
        do { open = try await store?.workoutDraft() ?? nil; library = try await store?.trainingExercises() ?? [] } catch { return failed("store") }
        guard let open else { return failed("draft") }
        let exercises = library.isEmpty ? TrainingStarterCatalog.exercises + BundledExerciseCatalog.exercises : library
        if op == "input.spokenFill" {
            guard let proposal = CoreMath.decode(SpokenSet.Proposal.self, args["proposal"]) else { return failed("proposal could not be read") }
            return CoreRead.json(Wire(card: SpokenSetSheet.fill(proposal, field: args["field"] as? String ?? "", typed: args["typed"] as? String ?? "", draft: open, exercises: exercises)))
        }
        return CoreRead.json(Wire(answer: SpokenSetSheet.read(heard, draft: open, entry: (args["entry"] as? String).flatMap(UUID.init(uuidString:)),
                                                              chosen: args["chosen"] as? String, exercises: exercises, language: language)))
    }

    // MARK: The review of a lab report (`LabReportSheet`)

    private struct ReportSavedWire: Encodable { var receipt: LabReportSheet.Receipt?; var refusal: String? }

    private static func report(_ op: String, _ args: [String: Any], language: String, store: WhoopStore?) async -> String? {
        if op == "input.reportUndo" {
            // {receipt}
            guard let receipt = CoreMath.decode(LabReportSheet.Receipt.self, args["receipt"]), let store else { return failed("receipt could not be read") }
            return CoreRead.json(["ok": await LabReportSheet.undo(receipt, store: store)])
        }
        if op == "input.reportValue" {
            // {value, typed}: the row with the number the wearer typed, or an empty answer when it is none.
            guard let value = CoreMath.decode(LabReportSheet.Value.self, args["value"]) else { return failed("value could not be read") }
            return CoreRead.json(["value": LabReportSheet.corrected(value, typed: args["typed"] as? String ?? "")])
        }
        guard let deviceId = args["deviceId"] as? String else { return failed("deviceId is missing") }
        if op == "input.report" {
            // {text} or {readings}, or {demo: true}; pages: how many the file has. An empty request brings the words alone.
            let answer: LabReport.Answer
            if let given = args["readings"], !(given is NSNull) {
                guard let readings = words(given) else { return failed("readings could not be read") }
                answer = LabReport.read(scans: readings, language: language)
            } else { answer = LabReport.read(args["demo"] as? Bool == true ? LabReportSheet.demoText : args["text"] as? String ?? "", language: language) }
            return CoreRead.json(await LabReportSheet.read(answer, pages: (args["pages"] as? NSNumber)?.intValue ?? 0, store: store, deviceId: deviceId))
        }
        guard let sheet = CoreMath.decode(LabReportSheet.Sheet.self, args["sheet"]) else { return failed("sheet could not be read") }
        if op == "input.reportDay" {
            // {sheet, day}
            return CoreRead.json(await LabReportSheet.on(args["day"] as? String ?? "", sheet, store: store, deviceId: deviceId))
        }
        // {sheet, ticked: [id]}
        guard let store else { return CoreRead.json(["error": "noStore"]) }
        switch await LabReportSheet.save(sheet, ticked: Set(args["ticked"] as? [String] ?? []), store: store, deviceId: deviceId) {
        case .stored(let receipt): return CoreRead.json(ReportSavedWire(receipt: receipt))
        case .refused(let why): return CoreRead.json(ReportSavedWire(refusal: why))
        case .failed: return CoreRead.json(["error": "write"])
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
            // {text, at?}: `at` is the moment for whatever says no time itself (the day page's tap on an empty hour).
            guard let text = args["text"] as? String else { return failed("no text in the request") }
            var read = await QuickLineSheet.read(text, store: store, language: args["lineLanguage"] as? String ?? language, units: units, now: now)
            if let at = (args["at"] as? NSNumber)?.intValue {
                for (index, item) in read.items.enumerated() where item.guessedTime && index < read.cards.count {
                    guard case .item(let next) = QuickLineSheet.fill(item, field: QuickLineSheet.timeField, value: String(at), units: units, language: language, now: now) else { continue }
                    read.items[index] = next
                    read.cards[index] = QuickLineSheet.card(next, units: units, language: language)
                }
            }
            return CoreRead.json(read)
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
