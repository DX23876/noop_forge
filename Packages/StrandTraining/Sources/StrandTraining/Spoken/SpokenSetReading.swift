import Foundation

extension SpokenSet {
    /// One sentence on its way to a `Proposal`.
    struct Reading {
        enum Item {
            case number(Double)
            case word(SpokenSetWord)
            case other(String)
            case mark(Character)
        }

        let text: String
        let context: Context
        var items: [(item: Item, start: Int, end: Int)] = []

        private var load: (amount: Double, unit: WeightUnit)?
        private var change: (amount: Double, unit: WeightUnit, relative: Bool)?
        private var reps: Int?, left: Int?, right: Int?, seconds: Int?, metres: Double?
        private var rpe: Double?, rir: Double?
        private var bare: [Double] = []
        /// "One less": repetitions counted from the last set.
        private var repsChange: Int?
        /// The weight was named as where it went ("up to 85").
        private var isTarget = false
        private var comparesLast = false
        var likely = false
        /// Reads past words nobody knows, for a set that is whole without them. What comes of it is always asked.
        var tolerant = false
        /// Leaves out stretches that say nothing of a set (`dropChatter`). What comes of it is always asked.
        var chatty = false
        private var secondsFromLast = false
        /// What a plan in the same sentence named, for "wanted 8 at 85, got 6".
        var aimed: Aimed?
        /// Something was left out without a word that turns away from it: only a set that is whole by itself is certain.
        var mustBeWhole = false
        /// The exercise counts each side by itself; elsewhere "2 left" are two that were left over.
        private var oneSided = false

        init(text: String, context: Context) {
            self.text = text; self.context = context
        }

        func refuse(_ why: Refusal) -> Refused { Refused(why: why) }

        /// Longer than anybody describes one set; looking for a name in it would take long.
        private static let maxCharacters = 300

        mutating func proposal() throws -> Proposal {
            guard text.count <= Self.maxCharacters else { throw refuse(.notASet) }
            let pieces = SpokenText.pieces(text, language: context.language, phrases: SpokenSetWord.phrases(context.language), gymHundreds: true)
            guard !pieces.isEmpty else { throw refuse(.empty) }
            for (index, piece) in pieces.enumerated() {
                switch piece.kind {
                case .number(let value, let weak, _):
                    if weak {
                        var afterReserve = false
                        if index > 0, case .tag(.reserveBefore) = pieces[index - 1].kind { afterReserve = true }
                        if afterReserve, index + 1 == pieces.count { items.append((.number(value), piece.start, piece.end)); continue }
                        // "eine Wiederholung", "un minuto": an article is a one only before a unit.
                        guard index + 1 < pieces.count, case .tag(let next) = pieces[index + 1].kind,
                              [.reps, .seconds, .minutes, .kg, .lb, .metres, .reserve, .less, .more, .shortOf, .thanLast].contains(next) || afterReserve else { continue }
                    }
                    items.append((.number(value), piece.start, piece.end))
                case .tag(let tag): items.append((.word(tag), piece.start, piece.end))
                case .word(let word): items.append((.other(word), piece.start, piece.end))
                case .mark(let mark): items.append((.mark(mark), piece.start, piece.end))
                case .half: throw refuse(.unclearNumber)
                }
            }
            if items.contains(where: { if case .mark("?") = $0.item { return true } else { return false } }) { throw refuse(.notASet) }
            // Chinese puts a space where others put a comma.
            if context.language.hasPrefix("zh") {
                let characters = Array(text)
                for index in items.indices.dropFirst().reversed() where characters[items[index - 1].end..<items[index].start].contains(where: \.isWhitespace) {
                    guard SpokenText.isHan(characters[items[index].start]), SpokenText.isHan(characters[items[index - 1].end - 1]) else { continue }
                    if case .mark = items[index].item { continue }
                    if case .mark = items[index - 1].item { continue }
                    items.insert((.mark(","), items[index - 1].end, items[index].start), at: index)
                }
            }
            if chatty, !dropChatter() { throw refuse(.unknownWords) }
            try settle()
            func has(_ word: SpokenSetWord) -> Bool { items.contains { if case .word(word) = $0.item { return true } else { return false } } }
            func hasMark(_ mark: Character) -> Bool { items.contains { if case .mark(mark) = $0.item { return true } else { return false } } }

            let named = try takeExercise()
            if hasMark("?") || has(.stop) { throw refuse(.notASet) }
            if has(.or) { throw refuse(.unclearNumber) }
            if has(.about) { likely = true }
            items = items.filter { if case .word(.about) = $0.item { return false } else { return true } }
            if has(.sets) { throw refuse(.severalSets) }
            if has(.unclearPound) {
                guard context.unit == .lb else { throw refuse(.unclearUnit) }
                items = items.map { if case .word(.unclearPound) = $0.item { return (.word(.lb), $0.start, $0.end) } else { return $0 } }
            }
            if hasMark("/") || hasMark("%") || hasMark("-") { throw refuse(.unclearNumber) }
            if items.contains(where: { if case .other = $0.item { return true } else { return false } }) {
                guard tolerant else { throw refuse(.unknownWords) }
                items = items.filter { if case .other = $0.item { return false } else { return true } }
                likely = true
            }
            // "No" corrects before a pause or "it was"; anywhere else it is a refusal.
            var corrects = has(.last)
            for (index, entry) in items.enumerated() {
                guard case .word(.no) = entry.item else { continue }
                guard index + 1 < items.count else { throw refuse(.notASet) }
                switch items[index + 1].item {
                case .mark(","), .word(.was), .word(.last), .number: corrects = true
                case .word(.filler): corrects = has(.was)
                default: throw refuse(.notASet)
                }
                if !corrects { throw refuse(.notASet) }
            }
            let subject = named == nil ? context.currentExerciseId : named?.one?.id
            oneSided = subject.flatMap { id in context.exercises.first { $0.id == id } }?.isUnilateral ?? false
            comparesLast = has(.thanLast) || has(.extra) || has(.plus) || has(.less)
            try readNumbers()
            // "It was 7" corrects; "that was 85 kilos for 5" reports the set just done.
            if has(.was), !has(.same), !((load != nil || change != nil) && (reps != nil || bare.count == 1)) { corrects = true }
            return try build(named: named, corrects: corrects, same: has(.same), sameWeight: has(.sameWeight),
                             more: has(.more), bodyweight: has(.bodyweight), warmup: has(.warmup))
        }

        /// The numbers of a plan; nil when they make none.
        func asPlan() -> Aimed? {
            var plan = self
            guard (try? plan.readNumbers()) != nil else { return nil }
            var out = Aimed(load: plan.load, reps: plan.reps)
            if plan.bare.count == 1, let value = plan.bare.first, value == value.rounded() {
                if out.reps == nil, value <= 30 { out.reps = Int(value) } else if out.load == nil, out.reps != nil { out.load = (value, context.unit) }
            }
            return out.load == nil && out.reps == nil ? nil : out
        }

        // MARK: - Numbers

        private func word(_ index: Int) -> SpokenSetWord? {
            guard items.indices.contains(index), case .word(let word) = items[index].item else { return nil }
            return word
        }

        private func number(_ index: Int) -> Double? {
            guard items.indices.contains(index), case .number(let value) = items[index].item else { return nil }
            return value
        }

        private func mark(_ index: Int, _ mark: Character) -> Bool {
            guard items.indices.contains(index), case .mark(mark) = items[index].item else { return false }
            return true
        }

        private func whole(_ value: Double) throws -> Int {
            guard value == value.rounded(), value >= 0, value < 100_000 else { throw refuse(.unclearNumber) }
            return Int(value)
        }

        private mutating func readNumbers() throws {
            // Words that say nothing about a number are taken out, so neighbours are neighbours.
            items = items.filter { if case .word(.filler) = $0.item { return false } else { return true } }
            func has(_ word: SpokenSetWord) -> Bool { items.contains { if case .word(word) = $0.item { return true } else { return false } } }
            let repeated = has(.same) || has(.sameWeight) || has(.thanLast), bothSides = has(.left) && has(.right)
            var used = Set<Int>()
            var i = 0
            while i < items.count {
                if word(i) == .aMinute, number(i - 1) == nil { try putSeconds(60); i += 1; continue }
                if word(i) == .single, number(i - 1) == nil || word(i - 1) != .reps { try putReps(1); i += 1; continue }
                guard let value = number(i), !used.contains(i) else { i += 1; continue }
                used.insert(i)
                let next = word(i + 1), before = word(i - 1)
                // "8 to 10": a range is not a set.
                if before == .target, let first = number(i - 2), bare.last == first { throw refuse(.unclearNumber) }
                // "1:30".
                if mark(i + 1, ":"), let rest = number(i + 2) {
                    used.insert(i + 2)
                    try putSeconds(try whole(value) * 60 + whole(rest)); i += 3; continue
                }
                if before == .rpe || (next == .rpe && number(i + 2) == nil) { try putEffort(value, rpe: true); i += 1; continue }
                // "In reserve another three".
                let behind = before == .more ? word(i - 2) : before
                if behind == .reserve || (before == .more && behind == .reserveBefore), next == nil || next == .reps, number(i + 1) == nil, i + (next == .reps ? 2 : 1) >= items.count { try putEffort(value, rpe: false); i += 1; continue }
                if before == .rir || next == .rir || next == .reserve || before == .reserveBefore
                    || (next == .reps && word(i + 2) == .reserve) || (next == .more && word(i + 2) == .reserve) {
                    try putEffort(value, rpe: false); i += 1; continue
                }
                switch next {
                case .kg?, .lb?:
                    let unit: WeightUnit = next == .kg ? .kg : .lb
                    let after = word(i + 2)
                    // "5 kilos less and ten": the word is spent, the ten is not "less ten".
                    if [.more, .less, .offBar].contains(after), before != .more, before != .less { items[i + 2].item = .mark(",") }
                    if before == .target { isTarget = true; try putLoad(value, unit) }
                    else if before == .plus || before == .more || mark(i - 1, "+") { try putChange(value, unit, relative: before == .more) }
                    else if before == .less { try putChange(-value, unit, relative: true) }
                    else if after == .more { try putChange(value, unit, relative: true) }
                    else if after == .less || after == .offBar { try putChange(-value, unit, relative: true) }
                    else { try putLoad(value, unit) }
                case .reps?:
                    if before == .left { try putSide(left: true, value) } else if before == .right { try putSide(left: false, value) }
                    else if before == .less || word(i + 2) == .less {
                        try putRepsChange(-value)
                        if before != .less, !repeated { likely = true }
                    }
                    else if before == .extra || (repeated && (before == .plus || word(i + 2) == .more || (before == .more && has(.thanLast)))) { try putRepsChange(value) }
                    else {
                        // "8 à 10 répétitions" is a range, "80 à 10 répétitions" a set.
                        if before == .onto, let first = number(i - 2), bare.last == first, first < 2 * value || first < 20 { throw refuse(.unclearNumber) }
                        try putReps(value)
                    }
                case .seconds? where [.more, .less, .plus].contains(word(i + 2) ?? .filler) || [.more, .less, .plus, .extra].contains(before ?? .filler):
                    // "Ten seconds more than before".
                    guard let last = context.lastSet?.durationS else { throw refuse(.noLastSet) }
                    if !has(.thanLast), !has(.same) { likely = true }
                    secondsFromLast = true
                    try putSeconds(last + whole(value) * (word(i + 2) == .less || before == .less ? -1 : 1))
                case .seconds?: try putSeconds(try whole(value))
                case .minutes?, .aMinute?:
                    var total = value * 60
                    if let rest = number(i + 2), rest < 60, word(i + 3) == nil || word(i + 3) == .seconds { total += rest; used.insert(i + 2) }
                    try putSeconds(try whole(total))
                case .metres?:
                    guard metres == nil else { throw refuse(.unclearNumber) }
                    metres = value
                case .left? where !oneSided && !bothSides:
                    // "80 for 8 with 2 left": two were left over.
                    guard reps != nil || !bare.isEmpty else { throw refuse(.unclearNumber) }
                    likely = true
                    try putEffort(value, rpe: false)
                case .left?:
                    if !bothSides, reps != nil { likely = true }
                    try putSide(left: true, value)
                case .right?: try putSide(left: false, value)
                case .times? where number(i + 2) != nil && word(i + 3) != .kg && word(i + 3) != .lb,
                     nil where mark(i + 1, "x") && number(i + 2) != nil && word(i + 3) != .kg && word(i + 3) != .lb:
                    // "80 x 8", "8 mal 80".
                    let second = number(i + 2)!, tail = word(i + 3)
                    // "8 mal, 2 im Tank": the second number is about something else.
                    if tail == .reserve || tail == .rir || ([.more, .reps].contains(tail) && word(i + 4) == .reserve) || (tail == .rpe && number(i + 4) == nil) {
                        guard next == .times else { throw refuse(.unclearNumber) }
                        try putReps(value)
                        i += 1
                        continue
                    }
                    // "3 x 30 sec", "3 x 40 reps", "5 x 5" are several sets.
                    if [.seconds, .minutes, .aMinute, .metres].contains(tail) || (tail == .reps && value <= 12) || (value <= 12 && second <= 12) { throw refuse(.severalSets) }
                    used.insert(i + 2)
                    if before == .kg || before == .lb { throw refuse(.unclearNumber) }
                    if value >= second { try putLoad(value, context.unit); try putReps(second) }
                    else if second >= 30, value <= 20 { try putReps(value); try putLoad(second, context.unit) }
                    else { throw refuse(.unclearNumber) }
                // "7 times 85 each": too heavy to be several sets.
                case .times? where word(i + 2) == .before && number(i + 3) != nil:
                    guard let each = number(i + 3), each >= 30, value <= 20, word(i + 4) != .reps else { throw refuse(.severalSets) }
                    used.insert(i + 3)
                    try putReps(value); try putLoad(each, word(i + 4) == .lb ? .lb : word(i + 4) == .kg ? .kg : context.unit)
                case .times?: try putReps(value)
                case .more? where word(i + 2) == .kg || word(i + 2) == .lb: try putChange(value, word(i + 2) == .kg ? .kg : .lb, relative: true)
                case .offBar?: try putChange(-value, context.unit, relative: true)
                case .less? where word(i + 2) == .kg || word(i + 2) == .lb: try putChange(-value, word(i + 2) == .kg ? .kg : .lb, relative: true)
                case .less?: try putRepsChange(-value)
                case .more? where repeated && value <= 5: try putRepsChange(value)
                case .more?:
                    try putReps(value)
                default:
                    if before == .left { try putSide(left: true, value) }
                    else if before == .right { try putSide(left: false, value) }
                    else if value != value.rounded() { try putLoad(value, context.unit) }
                    else if before == .times || before == .before || mark(i - 1, "x") { try putReps(value) }
                    else if before == .target {
                        // "Went up to 85" is a weight, "got to 8" are repetitions.
                        let last = (context.lastSet?.weightKg ?? 0) / context.unit.kilograms
                        if reps != nil || value > 30 || value >= last * 0.4 { isTarget = true; try putLoad(value, context.unit) }
                        else { bare.append(value); likely = true }
                    }
                    else if before == .with || before == .onto {
                        if let first = number(i - 2), bare.last == first, load == nil { bare.removeLast(); try putPair(first, value, onto: before == .onto) }
                        else if before == .onto, load != nil, reps == nil { try putReps(value) }
                        else { try putLoad(value, context.unit) }
                    }
                    else if before == .plus || mark(i - 1, "+") { try putChange(value, context.unit, relative: false) }
                    else if before == .less, repeated, value <= 2 { try putRepsChange(-value); likely = true }
                    else if before == .less { try putChange(-value, context.unit, relative: true) }
                    else if before == .extra || (before == .more && has(.thanLast)) { try putRepsChange(value) }
                    else if before == .more { try putReps(value) }
                    else { bare.append(value) }
                }
                i += 1
            }
        }

        /// "8 at 80", "100 auf 5": which of two numbers is the weight.
        private mutating func putPair(_ first: Double, _ second: Double, onto: Bool) throws {
            if second >= first {
                guard first <= 30 else { throw refuse(.unclearNumber) }
                try putReps(first); try putLoad(second, context.unit)
            } else if onto || first >= 30 {
                likely = likely || !(onto && first >= 2 * second)
                try putLoad(first, context.unit); try putReps(second)
            } else {
                likely = true
                try putReps(first); try putLoad(second, context.unit)
            }
        }

        private mutating func putRepsChange(_ value: Double) throws {
            guard repsChange == nil, reps == nil, value == value.rounded(), abs(value) <= 50 else { throw refuse(.unclearNumber) }
            repsChange = Int(value)
        }

        private mutating func putReps(_ value: Double) throws {
            let count = try whole(value)
            guard reps == nil else { throw refuse(.unclearNumber) }
            reps = count
        }

        private mutating func putSide(left side: Bool, _ value: Double) throws {
            let count = try whole(value)
            if side { guard left == nil else { throw refuse(.unclearNumber) }; left = count }
            else { guard right == nil else { throw refuse(.unclearNumber) }; right = count }
        }

        private mutating func putSeconds(_ value: Int) throws {
            guard seconds == nil else { throw refuse(.unclearNumber) }
            seconds = value
        }

        private mutating func putLoad(_ value: Double, _ unit: WeightUnit) throws {
            guard load == nil, change == nil else { throw refuse(.unclearNumber) }
            load = (value, unit)
        }

        private mutating func putChange(_ value: Double, _ unit: WeightUnit, relative: Bool) throws {
            guard load == nil, change == nil else { throw refuse(.unclearNumber) }
            change = (value, unit, relative)
        }

        private mutating func putEffort(_ value: Double, rpe isRPE: Bool) throws {
            guard rpe == nil, rir == nil else { throw refuse(.unclearNumber) }
            if isRPE { rpe = value } else { rir = value }
        }

        // MARK: - The exercise

        private struct Named { var one: Exercise?; var choices: [Exercise] }

        /// Finds an exercise's name among the words and takes it out. Words that fit none stay and refuse the sentence.
        private mutating func takeExercise() throws -> Named? {
            func isOther(_ index: Int) -> Bool { if case .other = items[index].item { return true } else { return false } }
            func isName(_ index: Int) -> Bool {
                switch items[index].item {
                case .other: return true
                case .word(let word):
                    return [.with, .onto, .filler, .name, .before, .left, .right, .bodyweight, .added, .more, .less, .was, .plus].contains(word)
                default: return false
                }
            }
            guard let first = items.indices.first(where: isOther), let last = items.indices.last(where: isOther) else { return nil }
            // A letter that was left over is no name.
            if first == last, case .other(let word) = items[first].item, word.count < 2, !word.contains(where: SpokenText.isHan) { return nil }
            // The name is one stretch without a number in it; a name part ("one arm") before it belongs to it.
            guard (first...last).allSatisfy(isName) else { return nil }
            var start = first
            while start > 0, case .word(.name) = items[start - 1].item { start -= 1 }
            let characters = Array(text)
            let said = String(characters[items[start].start..<items[last].end])
            let core = items[start...last].compactMap { entry -> String? in
                if case .word(let word) = entry.item, word != .name { return nil }
                return String(characters[entry.start..<entry.end])
            }.joined(separator: context.language.hasPrefix("zh") ? "" : " ")
            var before = start
            // "bodyweight squat", "weighted": one word more in front may belong to the name.
            while before > 0, case .word(.bodyweight) = items[before - 1].item { before -= 1 }
            let wide = before < start ? String(characters[items[before].start..<items[last].end]) : said
            // Words that are fillers elsewhere can belong to a name ("peso muerto", "soulevé de terre"): the widest
            // stretch that is a whole name wins.
            var low = first, high = last
            while low > 0, isName(low - 1) { low -= 1 }
            while high + 1 < items.count, isName(high + 1) { high += 1 }
            let directory = Self.directory(context)
            for from in low...first {
                for to in stride(from: high, through: last, by: -1) {
                    let query = String(characters[items[from].start..<items[to].end])
                    guard let one = Self.exact(query, in: directory, context: context) else { continue }
                    items.removeSubrange(from...to)
                    return Named(one: one, choices: [])
                }
            }
            for (query, from) in [(wide, before), (said, start), (core, start)] {
                guard let found = Self.find(query, context: context) else { continue }
                if found.typo { likely = true }
                items.replaceSubrange(from...last, with: [])
                return Named(one: found.exercises.count == 1 ? found.exercises[0] : nil,
                             choices: found.exercises.count == 1 ? [] : found.exercises)
            }
            return nil
        }

        private static func title(_ exercise: TrainingExercise, _ context: Context) -> Exercise {
            Exercise(id: exercise.id, title: ExerciseTitles.title(exercise, languageTag: context.language))
        }

        /// Every whole name and the exercises that carry it, folded once per sentence.
        private static func directory(_ context: Context) -> [String: [TrainingExercise]] {
            var out: [String: [TrainingExercise]] = [:]
            for exercise in context.exercises { for name in Set(names(exercise, context)) { out[name, default: []].append(exercise) } }
            return out
        }

        private static func names(_ exercise: TrainingExercise, _ context: Context) -> [String] {
            ([exercise.title, ExerciseTitles.title(exercise, languageTag: context.language)] + exercise.aliases).map(SpokenText.foldPhrase)
        }

        /// The exercise whose whole name was said: the open one, then one the wearer trains, then the app's own.
        private static func exact(_ query: String, in directory: [String: [TrainingExercise]], context: Context) -> Exercise? {
            let phrase = SpokenText.foldPhrase(query)
            guard let hits = directory[phrase] else {
                // Spoken forms no title carries. Only when the exercise is in the wearer's list.
                return SpokenExerciseNames.id(phrase, language: context.language)
                    .flatMap { id in context.exercises.first { $0.id == id } }.map { title($0, context) }
            }
            return (hits.first { $0.id == context.currentExerciseId } ?? hits.first { context.recentExerciseIds.contains($0.id) }
                ?? hits.first { $0.source == .noop } ?? hits.first).map { title($0, context) }
        }

        /// The exercises a part of a name can mean, best first.
        static func find(_ query: String, context: Context) -> (exercises: [Exercise], typo: Bool)? {
            let wanted = SpokenText.foldPhrase(query)
            guard !wanted.isEmpty else { return nil }
            let current = context.exercises.first { $0.id == context.currentExerciseId }
            var hits: [TrainingExercise], typo = false
            if query.contains(where: SpokenText.isHan) {
                let compact = wanted.replacingOccurrences(of: " ", with: "")
                hits = context.exercises.filter { names($0, context).contains { $0.replacingOccurrences(of: " ", with: "").contains(compact) } }
                    .sorted { ($0.title.count, $0.id) < ($1.title.count, $1.id) }
            } else {
                hits = ExerciseSearch.ranked(query, in: context.exercises, recent: context.recentExerciseIds, limit: 12, languageTag: context.language)
                typo = !hits.isEmpty && !hits.contains {
                    ExerciseSearch.meetsEveryWord(query, names: [$0.title, ExerciseTitles.title($0, languageTag: context.language)] + $0.aliases,
                                                  extra: $0.equipmentIds.flatMap(ExerciseSearch.words))
                }
            }
            guard !hits.isEmpty else { return nil }
            // The open exercise is meant when the name fits it.
            if let current, hits.contains(where: { $0.id == current.id }) { return ([title(current, context)], typo) }
            let trained = hits.filter { context.recentExerciseIds.contains($0.id) }
            if trained.count == 1 { return ([title(trained[0], context)], true) }
            return (hits.prefix(6).map { title($0, context) }, typo)
        }

        // MARK: - The proposal

        private mutating func build(named: Named?, corrects: Bool, same: Bool, sameWeight givenSameWeight: Bool, more: Bool, bodyweight: Bool,
                                    warmup: Bool) throws -> Proposal {
            let exerciseId = named == nil ? context.currentExerciseId : named?.one?.id
            let exercise = exerciseId.flatMap { id in context.exercises.first { $0.id == id } }
            let inputs = exercise.map { TrainingSetColumns.inputs(mode: $0.mode, semantics: $0.loadSemantics, unilateral: $0.isUnilateral) }
            let takesWeight = inputs?.contains(.weight) ?? true
            // The last set only speaks for the exercise it was done on.
            let last = context.lastSet.flatMap { set in named?.one == nil && named != nil ? nil : (context.lastSetExerciseId == exerciseId ? set : nil) }
            if corrects || same || givenSameWeight, last == nil { throw refuse(.noLastSet) }

            // "Wanted 8 at 85, got 6": six at 85.
            if let aimed, !corrects, !same, !givenSameWeight, change == nil, !bodyweight {
                if reps == nil, left == nil, seconds == nil, bare.count == 1, let value = bare.first, value == value.rounded(), load != nil || aimed.load != nil || value <= 30,
                   value <= Double(max(2 * (aimed.reps ?? 15), 5)) { reps = Int(value); bare = []; likely = likely || load == nil }
                if load == nil, bare.isEmpty, reps != nil, takesWeight, let plan = aimed.load { load = plan; likely = true }
            }
            // "Ten more" may be a new set of ten, ten on top of the last, or kilos.
            if more, load == nil, change == nil, !givenSameWeight, !same, !bodyweight, takesWeight { likely = true }
            // Between unknown words only a set that says itself what is weight and what is count.
            if tolerant {
                let whole = corrects ? bare.count + (load != nil ? 1 : 0) + (reps != nil ? 1 : 0) == 1
                    : chatty && load != nil && bare.isEmpty || bare.count <= (reps != nil || load != nil || bodyweight || givenSameWeight ? 1 : 0) && (load != nil || change != nil || bodyweight || givenSameWeight || !takesWeight || (bare.first ?? 0) >= 20)
                        && (reps != nil || left != nil || seconds != nil || repsChange != nil || !bare.isEmpty)
                guard whole else { throw refuse(.unknownWords) }
            }
            if mustBeWhole {
                let known = bare.count + (load != nil || change != nil || bodyweight || givenSameWeight || !takesWeight ? 1 : 0) + (reps != nil || left != nil || seconds != nil ? 1 : 0)
                if known < 2 { likely = true }
            }
            // "Two more than last time" without a word about the weight.
            let sameWeight = givenSameWeight || (repsChange != nil && load == nil && change == nil && !bodyweight && !same)
            if sameWeight != givenSameWeight { likely = true }

            // Bare numbers: what is still open takes them, and only when that leaves no choice.
            let loadKnown = load != nil || change != nil || bodyweight || sameWeight
            if repsChange != nil {
                // "One less" counts from the last set, at a weight that was named or is the same.
                guard bare.isEmpty, reps == nil, left == nil, right == nil, last?.reps != nil, same || loadKnown else { throw refuse(last == nil ? .noLastSet : .unclearNumber) }
            }
            switch bare.count {
            case 0: break
            case 1:
                let value = bare[0]
                if corrects {
                    if reps == nil, value == value.rounded(), value < 100_000, value <= 50 || loadKnown || !takesWeight { reps = Int(value); likely = likely || value > 30 }
                    else if !loadKnown, takesWeight { load = (value, context.unit); likely = true }
                    else { throw refuse(.unclearNumber) }
                } else if reps != nil || left != nil || seconds != nil {
                    guard !loadKnown, takesWeight else { throw refuse(.unclearNumber) }
                    load = (value, context.unit)
                } else if loadKnown || !takesWeight || same {
                    guard inputs?.contains(.reps) ?? true else { throw refuse(.unclearNumber) }
                    // "Again 85" after 80 kg x 8 are not 85 repetitions.
                    if takesWeight, same || sameWeight, let done = last?.reps, let kg = last?.weightKg, value > Double(max(2 * done, done + 8)) {
                        let before = kg / context.unit.kilograms
                        guard same, !loadKnown, value >= before * 0.5, value <= before * 1.6 else { throw refuse(.unclearNumber) }
                        load = (value, context.unit); likely = true
                    } else { reps = try whole(value) }
                } else if rir != nil || rpe != nil, value == value.rounded(), value <= 30 {
                    // "Eleven in a row, two in reserve" and no weight yet.
                    reps = Int(value); likely = true
                } else { throw refuse(.unclearNumber) }
            case 2:
                guard !loadKnown, reps == nil, left == nil, seconds == nil, takesWeight else { throw refuse(.unclearNumber) }
                likely = true
                if bare[0] != bare[0].rounded() || bare[1] == bare[1].rounded() { load = (bare[0], context.unit); reps = try whole(bare[1]) }
                else { reps = try whole(bare[0]); load = (bare[1], context.unit) }
            default: throw refuse(.unclearNumber)
            }

            // Effort alone rates the set just done.
            // Words for a hanging weight without one said nothing ("負重" alone).
            let nothingElse = load == nil && change == nil && reps == nil && repsChange == nil && left == nil && right == nil && seconds == nil
                && metres == nil && !same && !sameWeight && !bodyweight && !warmup
            var kind: Kind = corrects ? .correctsLast : .newSet
            if nothingElse {
                guard rpe != nil || rir != nil else { throw refuse(named == nil ? .notASet : .unclearNumber) }
                if last != nil { kind = .correctsLast }
            }

            var weight: Weight?
            if let load { weight = Weight(kg: load.amount * load.unit.kilograms, amount: load.amount, unit: load.unit, origin: .said) }
            if let change {
                let bodyweightExercise = exercise.map { [.bodyweightReps, .weightedBodyweight, .repetitions].contains($0.mode) } ?? false
                if bodyweightExercise, !change.relative || last?.weightKg == nil, change.amount > 0 {
                    // "Pull-ups plus 10 kilos" is the weight that hangs from the belt.
                    weight = Weight(kg: change.amount * change.unit.kilograms, amount: change.amount, unit: change.unit, origin: .said)
                } else {
                    guard let before = last?.weightKg else { throw refuse(.noLastSet) }
                    let said = abs(change.amount) * change.unit.kilograms, share = before > 0 ? said / before : 1
                    // "Lighter, 70 kilos" after 80 names the weight itself. Nobody changes a weight by half of it without meaning to
                    // be asked.
                    if share >= 0.5 { likely = true }
                    if change.amount < 0 ? (0.5..<1).contains(share) : (0.9...1.6).contains(share) && (change.relative || before >= 40) {
                        weight = Weight(kg: said, amount: abs(change.amount), unit: change.unit, origin: .said)
                    } else {
                        let kg = before + change.amount * change.unit.kilograms
                        weight = Weight(kg: kg, amount: Self.rounded(kg / change.unit.kilograms), unit: change.unit, origin: .lastSetChanged)
                    }
                }
            }
            if isTarget, let weight, let before = last?.weightKg, before > 0, !(0.5...1.6).contains(weight.kg / before) { likely = true }
            // "80,8" was perhaps "80, 8": nobody loads 80.8 kg.
            if let load, load.amount != load.amount.rounded(), (load.amount * 4) != (load.amount * 4).rounded(), load.unit == .kg || load.amount * 2 != (load.amount * 2).rounded() { likely = true }
            var count = reps.map { Count(value: $0, origin: .said) }
            if let repsChange, let done = last?.reps { count = Count(value: done + repsChange, origin: .lastSetChanged) }
            var leftCount = left.map { Count(value: $0, origin: .said) }, rightCount = right.map { Count(value: $0, origin: .said) }
            var time = seconds.map { Count(value: $0, origin: secondsFromLast ? .lastSetChanged : .said) }
            var distance = metres
            if kind == .newSet, let last, same || sameWeight || (more && change == nil && weight == nil && !bodyweight) {
                if weight == nil, !bodyweight, let kg = last.weightKg {
                    weight = Weight(kg: kg, amount: Self.rounded(kg / context.unit.kilograms), unit: context.unit, origin: .lastSet)
                }
                if same {
                    if count == nil, left == nil, let value = last.reps { count = Count(value: value, origin: .lastSet) }
                    if leftCount == nil, reps == nil, let value = last.leftReps { leftCount = Count(value: value, origin: .lastSet) }
                    if rightCount == nil, reps == nil, let value = last.rightReps { rightCount = Count(value: value, origin: .lastSet) }
                    if time == nil, let value = last.durationS { time = Count(value: value, origin: .lastSet) }
                    if distance == nil { distance = last.distanceM }
                }
            }

            // "Than the last set" was said, and nothing came out as a difference.
            if comparesLast, repsChange == nil, change == nil, !secondsFromLast { likely = true }

            // Limits no set goes beyond; a misheard number falls here.
            if let weight, !(weight.kg > 0 && weight.kg <= 700) { throw refuse(.outOfRange) }
            for value in [count, leftCount, rightCount].compactMap({ $0?.value }) where !(1...1000).contains(value) { throw refuse(.outOfRange) }
            if let time, !(1...21_600).contains(time.value) { throw refuse(.outOfRange) }
            if let distance, !(distance > 0 && distance <= 100_000) { throw refuse(.outOfRange) }
            var effort: TrainingEffortRating?
            if let value = rpe ?? rir {
                effort = TrainingEffortRating(scale: rpe != nil ? .rpe : .rir, value: value)
                if effort == nil { throw refuse(.outOfRange) }
            }

            var missing: [Field] = [], extra: [Field] = []
            if exercise == nil { missing.append(.exercise) }
            if let inputs, kind == .newSet {
                let optionalWeight = exercise.map { [.weightedBodyweight, .assistedBodyweight].contains($0.mode) } ?? false
                if inputs.contains(.weight), weight == nil, !bodyweight, !optionalWeight { missing.append(.weight) }
                if inputs.contains(.reps), count == nil { missing.append(.reps) }
                // One number for a one-sided exercise counts for both sides, as the logger's own field does.
                if inputs.contains(.left), leftCount == nil, count == nil { missing.append(.left) }
                if inputs.contains(.right), rightCount == nil, count == nil { missing.append(.right) }
                if inputs.contains(.seconds), time == nil, inputs != [.distance, .seconds] || distance == nil { missing.append(.seconds) }
                if inputs.contains(.distance), distance == nil, inputs != [.distance, .seconds] || time == nil { missing.append(.distance) }
                if count != nil, !inputs.contains(.reps), !inputs.contains(.left) { extra.append(.reps) }
                if time?.origin == .said, !inputs.contains(.seconds) { extra.append(.seconds) }
                if distance != nil, !inputs.contains(.distance) { extra.append(.distance) }
                if left != nil, !inputs.contains(.left) { extra.append(.left) }
                if right != nil, !inputs.contains(.right) { extra.append(.right) }
                if weight != nil, !takesWeight { extra.append(.weight) }
            } else if exercise == nil, count == nil, leftCount == nil, time == nil, distance == nil { missing.append(.reps) }

            return Proposal(kind: kind, exercise: exercise.map { Self.title($0, context) }, exerciseWasNamed: named != nil,
                            exerciseChoices: named?.choices ?? [], weight: weight, bodyweightOnly: bodyweight && weight == nil,
                            reps: count, leftReps: leftCount, rightReps: rightCount, seconds: time, metres: distance, effort: effort,
                            warmup: warmup, missing: missing, notRecorded: extra, certainty: likely ? .likely : .clear, heard: text)
        }

        private static func rounded(_ value: Double) -> Double { (value * 100).rounded() / 100 }
    }
}
