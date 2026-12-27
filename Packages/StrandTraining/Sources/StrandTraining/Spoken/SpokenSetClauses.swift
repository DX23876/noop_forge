import Foundation

/// What stands in a sentence besides the set: a plan, somebody else's set, last week's, a rest, a number the speaker
/// took back. It is taken out before the numbers are read, so what remains is one plain set or a refusal.
///
/// Only a number that is certainly not the set's goes. Where the sentence leaves a choice it is refused, and where the
/// listener has to infer ("planned 85 for 8, got 6": six at 85) the answer carries a doubt.
extension SpokenSet.Reading {
    typealias Entry = (item: Item, start: Int, end: Int)

    /// The numbers of a plan the set was measured against.
    struct Aimed { var load: (amount: Double, unit: SpokenSet.WeightUnit)?; var reps: Int? }

    // MARK: - Looking around

    private func tag(_ index: Int) -> SpokenSetWord? {
        guard items.indices.contains(index), case .word(let word) = items[index].item else { return nil }
        return word
    }

    private func value(_ index: Int) -> Double? {
        guard items.indices.contains(index), case .number(let value) = items[index].item else { return nil }
        return value
    }

    private func isComma(_ index: Int) -> Bool {
        guard items.indices.contains(index), case .mark(",") = items[index].item else { return false }
        return true
    }

    /// A number with its unit, and the items they take.
    private struct Amount {
        var value: Double, unit: SpokenSetWord?, from: Int, to: Int      // `to` is behind the last item
        /// Whether both can be the same thing said twice.
        func isLike(_ other: Amount) -> Bool {
            if let unit, let second = other.unit, unit != second { return false }
            guard value > 0, other.value > 0 else { return false }
            return (0.5...2).contains(value / other.value) || abs(value - other.value) <= 2
        }
    }

    private func amount(at index: Int) -> Amount? {
        guard let value = value(index) else { return nil }
        if let unit = tag(index + 1), [.kg, .lb, .reps, .seconds, .metres].contains(unit) { return Amount(value: value, unit: unit, from: index, to: index + 2) }
        return Amount(value: value, unit: nil, from: index, to: index + 1)
    }

    /// The amount that ends right before an item, over commas and small words.
    private func amount(before index: Int, over: [SpokenSetWord] = [.filler, .but, .result, .was]) -> Amount? {
        var at = index - 1
        while at >= 0, isComma(at) || tag(at).map(over.contains) ?? false { at -= 1 }
        if value(at) != nil { return amount(at: at) }
        guard at >= 1, value(at - 1) != nil, let found = amount(at: at - 1), found.to == at + 1 else { return nil }
        return found
    }

    /// The amount that starts right behind an item, over commas and small words.
    private func amount(after index: Int, over: [SpokenSetWord] = [.filler, .but, .result, .was, .before, .onto, .hesitate, .rather, .with, .after]) -> Amount? {
        var at = index + 1
        while isComma(at) || tag(at).map(over.contains) ?? false { at += 1 }
        return amount(at: at)
    }

    private mutating func put(_ value: Double, _ unit: SpokenSetWord?, at range: Range<Int>) {
        let start = items[range.lowerBound].start, end = items[range.upperBound - 1].end
        var new: [Entry] = [(.number(value), start, end)]
        if let unit { new.append((.word(unit), start, end)) }
        items.replaceSubrange(range, with: new)
    }

    // MARK: - The steps

    mutating func settle() throws {
        joinTimes()
        try joinWords()
        if items.indices.filter({ tag($0) == .nthSet }).count > 1 { throw refuse(.severalSets) }
        dropComparisons()
        dropTheLastOnes()
        dropRests()
        try dropFailed()
        try takeBack()
        try dropStarts()
        try keepOwnSet()
        try loadBar()
        // What is left of these words says nothing by itself.
        items = items.compactMap { entry in
            guard case .word(let word) = entry.item else { return entry }
            switch word {
            case .nthSet, .me, .today, .but, .result, .hesitate, .bar, .from: return (.word(.filler), entry.start, entry.end)
            case .rather: return (.word(.last), entry.start, entry.end)
            case .after: return (.word(.before), entry.start, entry.end)
            case .not, .rest, .minutesRest, .thanEarlier, .perSide, .aim, .almost, .other, .earlier, .shortOf, .shortBefore, .halfMinute, .ordinal, .plates: return (.word(.stop), entry.start, entry.end)
            default: return entry
            }
        }
    }

    /// "80 for 8, the coach was watching": a stretch without a number, without anybody's set and without a word that takes
    /// something back, behind or before a set. Whoever wrote it is asked all the same.
    mutating func dropChatter() -> Bool {
        var clauses: [[Entry]] = [[]]
        for entry in items { if case .mark(",") = entry.item { clauses.append([]) } else { clauses[clauses.count - 1].append(entry) } }
        func isChatter(_ clause: [Entry]) -> Bool {
            var ofTheLast = false
            for entry in clause {
                switch entry.item {
                case .number, .mark: return false
                case .other: continue
                case .word(let word):
                    switch word {
                    case .stop, .filler, .result, .me, .times, .today, .but, .was, .with, .before, .target, .not, .reps: continue
                    case .last, .ordinal: ofTheLast = true
                    // "The last one was only just", "the last one Jonas pulled up".
                    case .almost, .other: if ofTheLast { continue }; return false
                    default: return false
                    }
                }
            }
            return !clause.isEmpty
        }
        // A question or a plan of one word ("tomorrow") speaks of the whole sentence.
        func isAside(_ clause: [Entry]) -> Bool { isChatter(clause) && clause.contains { if case .other = $0.item { return true } else { return false } } }
        func has(_ clause: [Entry], _ test: (Item) -> Bool) -> Bool { clause.contains { test($0.item) } }
        func isNumber(_ item: Item) -> Bool { if case .number = item { return true } else { return false } }
        func isStop(_ item: Item) -> Bool { switch item { case .word(.stop), .word(.not): return true; default: return false } }
        let set = clauses.firstIndex { has($0, isNumber) } ?? clauses.count
        // "Please don't log this, it was only 4" in front of the numbers takes them back.
        let kept = clauses.indices.filter { !isAside(clauses[$0]) || ($0 < set && has(clauses[$0], isStop)) }.map { clauses[$0] }
        guard kept.count < clauses.count, kept.contains(where: { has($0, isNumber) }) else { return false }
        items = Array(kept.joined(separator: [(item: Item.mark(","), start: 0, end: 0)]))
        return true
    }

    /// "One minute 20", "a minute 20", "1:20" and "一分半" become seconds, so that times can be compared.
    private mutating func joinTimes() {
        var i = 0
        while i < items.count {
            if let value = value(i), tag(i + 1) == .minutesRest {
                let word = items[i + 1]
                put(value * 60, .seconds, at: i..<(i + 2))
                items.insert((.word(.rest), word.end, word.end), at: i + 2)
            } else if let value = value(i), tag(i + 1) == .halfMinute { put(value * 60 + 30, .seconds, at: i..<(i + 2)) }
            else if let value = value(i), case .mark(":")? = items.indices.contains(i + 1) ? items[i + 1].item : nil, let rest = self.value(i + 2), rest < 60,
                    value == value.rounded(), rest == rest.rounded() {
                put(value * 60 + rest, .seconds, at: i..<(i + (tag(i + 3) == .seconds || tag(i + 3) == .minutes ? 4 : 3)))
            } else if let value = value(i), tag(i + 1) == .minutes || tag(i + 1) == .aMinute {
                let and = tag(i + 2) == .filler ? 1 : 0
                if let rest = self.value(i + 2 + and), rest < 60, rest == rest.rounded(), rest >= 10 || tag(i + 3 + and) == .seconds,
                   tag(i + 3 + and) == nil || tag(i + 3 + and) == .seconds || ![.kg, .lb, .reps, .times, .minutes].contains(tag(i + 3 + and)!) {
                    put(value * 60 + rest, .seconds, at: i..<(i + 3 + and + (tag(i + 3 + and) == .seconds ? 1 : 0)))
                } else { put(value * 60, .seconds, at: i..<(i + 2)) }
            } else if tag(i) == .aMinute || (tag(i) == .minutes && i == 0) || (tag(i) == .minutes && tag(i - 1) == .no), value(i - 1) == nil {
                if let rest = value(i + 1), (10..<60).contains(rest) || (rest < 60 && tag(i + 2) == .seconds), ![.kg, .lb, .reps, .times].contains(tag(i + 2) ?? .filler) {
                    put(60 + rest, .seconds, at: i..<(i + 2 + (tag(i + 2) == .seconds ? 1 : 0)))
                } else if tag(i) == .aMinute { put(60, .seconds, at: i..<(i + 1)) }
            }
            i += 1
        }
    }

    /// Words that are a number, and units that are another one.
    private mutating func joinWords() throws {
        let mainland = context.language.hasPrefix("zh") && !SpokenText.isTraditional(context.language)
        var i = 0
        while i < items.count {
            if case .word(.secondsOf(let count)) = items[i].item { put(Double(count), .seconds, at: i..<(i + 1)) }
            else if case .word(.repsOf(let count)) = items[i].item { put(Double(count), .reps, at: i..<(i + 1)) }
            // Half a kilo by law on the mainland; elsewhere it stays unclear.
            else if let value = value(i), tag(i + 1) == .unclearPound, mainland { put(value / 2, .kg, at: i..<(i + 2)) }
            else if let value = value(i), tag(i + 1) == .tens, value <= 30 { put(value * 10, .kg, at: i..<(i + 2)) }
            // "A minute less five".
            else if let whole = amount(at: i), whole.unit == .seconds, whole.value == 60, tag(whole.to) == .less, let less = value(whole.to + 1), less < 30, tag(whole.to + 2) == nil || tag(whole.to + 2) == .filler || tag(whole.to + 2) == .seconds {
                put(60 - less, .seconds, at: i..<(whole.to + 2 + (tag(whole.to + 2) == .seconds ? 1 : 0)))
            }
            else if let value = value(i), tag(i + 1) == .pood { put(value * 16, .kg, at: i..<(i + 2)) }
            else if let value = value(i), tag(i + 1) == .plates, context.unit == .lb, value == value.rounded(), (1...6).contains(value) {
                put(45 + 90 * value, .lb, at: i..<(i + 2)); likely = true
            }
            // "One short of ten".
            else if tag(i) == .shortBefore, let less = amount(at: i + 1), let to = tag(less.to), [.shortOf, .before, .onto, .target].contains(to),
                    let of = amount(at: less.to + 1), isShort(less, of: of) { put(of.value - less.value, of.unit ?? .reps, at: i..<of.to) }
            else if let less = amount(at: i), tag(less.to) == .shortOf, let of = amount(at: less.to + 1), isShort(less, of: of) {
                put(of.value - less.value, of.unit ?? .reps, at: i..<of.to)
            }
            // "一分半差五秒": five seconds less than a minute and a half.
            else if let whole = amount(at: i), whole.unit == .seconds, tag(whole.to) == .shortBefore, let less = amount(at: whole.to + 1), less.unit == .seconds,
                    less.value < whole.value / 2 { put(whole.value - less.value, .seconds, at: i..<less.to) }
            // "少一下": one less, where "一下" alone is only a softener.
            else if tag(i) == .filler, let before = tag(i - 1), [.less, .more, .extra, .shortBefore].contains(before), written(i) == "一下" { put(1, .reps, at: i..<(i + 1)) }
            // "A minute and another twenty seconds".
            else if let first = amount(at: i), first.unit == .seconds, let more = items.indices[first.to...].first(where: { tag($0) != .filler }), [.more, .plus, .extra].contains(tag(more) ?? .filler),
                    !items.contains(where: { if case .word(.thanLast) = $0.item { return true } else { return false } }),
                    let second = amount(at: more + 1), second.unit == .seconds, second.value < 60 {
                put(first.value + second.value, .seconds, at: i..<second.to)
            }
            i += 1
        }
    }

    private func written(_ index: Int) -> String { String(Array(text)[items[index].start..<items[index].end]) }

    /// One or two repetitions short, or some seconds.
    private func isShort(_ less: Amount, of whole: Amount) -> Bool {
        if less.unit == .seconds || whole.unit == .seconds { return less.unit == whole.unit && less.value < whole.value / 2 }
        return less.value <= 3 && whole.value > less.value && whole.value <= 100 && (less.unit == nil || less.unit == .reps) && (whole.unit == nil || whole.unit == .reps)
    }

    /// "12, one more than last week": the difference to another day.
    private mutating func dropComparisons() {
        guard let at = items.indices.first(where: { tag($0) == .thanEarlier }) else { return }
        func isStep(_ index: Int) -> Bool { tag(index).map { [.more, .less, .extra, .plus, .same, .reps].contains($0) } ?? false }
        var from = at, to = at + 1
        while isStep(to) { to += 1 }
        if to > at + 1, let step = amount(at: to) { to = step.to } else {
            while isStep(from - 1) { from -= 1 }
            if from < at, let step = amount(at: from - 1) ?? amount(at: from - 2), step.to >= from, step.value <= 20 { from = step.from }
        }
        items.replaceSubrange(from..<to, with: [(.mark(","), items[from].start, items[to - 1].end)])
    }

    /// "80 for 8, the last two were ugly", "a minute twenty, the last ten seconds I was shaking": a part of the set.
    private mutating func dropTheLastOnes() {
        guard let at = items.indices.dropFirst(2).first(where: { tag($0) == .last && isComma($0 - 1) && value($0 + 1) != nil }), let part = amount(at: at + 1), part.unit == nil || part.unit == .reps || part.unit == .seconds else { return }
        let to = items.indices[part.to...].first(where: isComma) ?? items.count
        guard !(part.to..<to).contains(where: { value($0) != nil }), (part.to..<to).contains(where: { tag($0) != .filler }),
              (0..<at).compactMap({ amount(at: $0) }).contains(where: { ($0.unit == part.unit || $0.unit == nil || part.unit == nil) && $0.value > part.value && $0.unit != .kg && $0.unit != .lb }) else { return }
        items.removeSubrange((at - 1)..<to)
        likely = true
    }

    /// "80 for 5, the sixth did not go", "5, the fifth with help, so 4": what became of the next one changes nothing, and
    /// of the last one only what is said about it.
    private mutating func dropFailed() throws {
        guard let at = items.indices.first(where: { if case .ordinal? = tag($0) { return true } else { return false } }), case .ordinal(let nth)? = tag(at) else { return }
        var from = at, to = at + 1
        while from > 0, !isComma(from - 1), value(from - 1) == nil, tag(from - 1).map({ [.filler, .but, .with, .hesitate, .almost].contains($0) }) ?? isOther(from - 1) { from -= 1 }
        while to < items.count, !isComma(to), value(to) == nil, tag(to) != .result { to += 1 }
        // "Same weight, almost got the eighth but it's seven": said before the count.
        if !(0..<from).contains(where: { amount(at: $0).map { $0.unit == nil || $0.unit == .reps } ?? false }), let said = amount(after: to - 1), said.unit == nil || said.unit == .reps, said.value == Double(nth - 1) {
            items.removeSubrange(from..<to)
            return
        }
        guard from > 0 else { throw refuse(.unclearNumber) }
        let done = (0..<from).reversed().compactMap { amount(at: $0) }.first { $0.unit == nil || $0.unit == .reps }
        guard let done, done.value == Double(nth) || done.value == Double(nth - 1) else { throw refuse(.unclearNumber) }
        var next = to
        while isComma(next) || tag(next) == .result || tag(next) == .filler || tag(next) == .was { next += 1 }
        if let said = amount(at: next), said.unit == nil || said.unit == .reps, (0..<next).contains(where: { $0 >= to && tag($0) == .result }) {
            guard said.value == Double(nth - 1) else { throw refuse(.unclearNumber) }
            items.removeSubrange(from..<said.to)
            put(said.value, .reps, at: done.from..<done.to)
        } else {
            // "Four, and the fourth was shaking": it probably counts.
            if done.value != Double(nth - 1) { likely = true }
            items.removeSubrange(from..<to)
        }
    }

    private func isOther(_ index: Int) -> Bool {
        if items.indices.contains(index), case .other = items[index].item { return true } else { return false }
    }

    /// "After 3 minutes of rest", "2 Minuten Pause", "recupero due minuti".
    private mutating func dropRests() {
        var i = 0
        while i < items.count {
            guard tag(i) == .rest else { i += 1; continue }
            var from = i, to = i + 1
            if let time = amount(before: i, over: [.filler]), time.unit == .seconds, !(time.to..<i).contains(where: isComma) { from = time.from }
            else if let time = amount(after: i, over: [.filler, .with, .before, .onto, .after, .was]), time.unit == .seconds { to = time.to }
            while from > 0, tag(from - 1) == .after || tag(from - 1) == .filler || tag(from - 1) == .with { from -= 1 }
            while tag(to) == .after || tag(to) == .rest { to += 1 }
            // A pause between the words, so what stood around it does not become neighbours.
            items.replaceSubrange(from..<to, with: from == 0 ? [] : [(.mark(","), items[from].start, items[to - 1].end)])
            i = from
        }
    }

    /// "85, not 75", "80 no, 77.5", "8, sorry, 9": the number that was taken back goes.
    private mutating func takeBack() throws {
        let sharesNo = ["es", "pt", "pl"].contains(SpokenText.code(context.language))
        var i = 0
        while i < items.count {
            switch tag(i) {
            case .not?:
                guard let denied = amount(after: i, over: [.filler, .was, .before, .onto, .with]) else { throw refuse(.notASet) }
                let before = amount(before: i), after = amount(after: denied.to - 1)
                guard before?.isLike(denied) ?? false || (after?.isLike(denied) ?? false) else { throw refuse(.unclearNumber) }
                items.replaceSubrange(i..<denied.to, with: [(.mark(","), items[i].start, items[denied.to - 1].end)])
                i = 0
            case .no? where i > 0, .rather? where i > 0, .hesitate? where i > 0:
                guard var said = amount(before: i, over: [.filler, .hesitate, .rather, .no]) else { i += 1; continue }
                var to = i
                while tag(to + 1) == .no || tag(to + 1) == .hesitate || tag(to + 1) == .rather || (isComma(to + 1) && tag(to + 2).map { [.no, .hesitate, .rather].contains($0) } ?? false) { to += 1 }
                guard let instead = amount(after: to) else { i = to + 1; continue }
                // "80, no 75" in a language with one word for no and not.
                let isNo = (i...to).allSatisfy { tag($0) == .no || isComma($0) }
                if isNo, sharesNo, !isComma(to + 1) {
                    guard isComma(i - 1), said.isLike(instead) else { throw refuse(.unclearNumber) }
                    items.removeSubrange(i..<instead.to)
                    i = 0
                    continue
                }
                // "90 for 5, no sorry, 95 for 5": the whole set said again.
                let first = (0..<i).compactMap { amount(at: $0) }, second = items.indices[(to + 1)...].compactMap { amount(at: $0) }
                if first.count == 2, second.count == 2, first[0].isLike(second[0]), first[1].isLike(second[1]) {
                    items.removeSubrange(first[0].from...to)
                    i = 0
                    continue
                }
                if !said.isLike(instead) {
                    // "80 for 8, no, 85": the one before it was meant, if only one can be.
                    let others = (0..<said.from).compactMap { amount(at: $0) }.filter { $0.isLike(instead) }
                    guard others.count == 1, instead.unit == nil || others[0].unit == instead.unit else { i = to + 1; continue }
                    let unit = instead.unit
                    items.removeSubrange(i..<instead.to)
                    said = others[0]
                    put(instead.value, said.unit ?? unit, at: said.from..<said.to)
                    likely = true
                    i = 0
                    continue
                }
                put(instead.value, instead.unit ?? said.unit, at: said.from..<instead.to)
                i = 0
            default: i += 1
            }
        }
    }

    /// "From 80 to 85": only where it went counts.
    private mutating func dropStarts() throws {
        var i = 0
        while i < items.count {
            if tag(i) == .from, let start = amount(at: i + 1), let to = tag(start.to), [.target, .onto, .before].contains(to), let end = amount(at: start.to + 1),
               start.isLike(end) {
                // "Da 8 a 10 ripetizioni" is a range.
                if end.value <= 30, end.unit == nil || end.unit == .reps, !items.indices.contains(where: { value($0) != nil && ($0 < i || $0 >= end.to) }) { throw refuse(.unclearNumber) }
                items.replaceSubrange(i...start.to, with: [(.word(.target), items[i].start, items[start.to].end)])
            }
            i += 1
        }
    }

    // MARK: - Whose set, and which

    private enum Subject { case own, plan, someone, earlier }

    private mutating func keepOwnSet() throws {
        func subject(_ index: Int) -> Subject? {
            switch tag(index) { case .aim?, .almost?: return .plan; case .other?: return .someone; case .earlier?: return .earlier; default: return nil }
        }
        guard items.indices.contains(where: { subject($0) != nil }) else { return }
        // Where the sentence breaks: at a comma and at the words that turn to something else.
        var clauses: [Range<Int>] = [], start = 0
        func numbers(_ range: Range<Int>) -> Bool { range.contains { value($0) != nil } }
        func subject(in range: Range<Int>) -> Subject? { range.compactMap { subject($0) }.first }
        func isOwn(_ index: Int, against: Subject?) -> Bool {
            switch tag(index) {
            case .me?: return against == .someone || against == .plan
            case .today?: return against == .earlier || against == .plan
            case .but?: return true
            case .result?: return against == .plan
            default: return false
            }
        }
        for i in items.indices where i > start {
            let current = start..<i
            // "80 for 8 last week, today 75": with no number behind it, the day speaks of the whole stretch.
            let more = items.indices[i...].prefix { !isComma($0) }.contains { value($0) != nil }
            let cuts = isComma(i) || (isOwn(i, against: subject(in: current)) && numbers(current)) || (subject(i) != nil && subject(in: current) == nil && numbers(current) && more)
            if cuts { clauses.append(current); start = i }
        }
        clauses.append(start..<items.count)

        var kept: [Range<Int>] = [], dropped: [(Range<Int>, Subject)] = [], running: Subject?, turned = false
        for clause in clauses {
            if let new = subject(in: clause) {
                running = new
                guard numbers(clause) else {
                    // "100 for 5, my mate did": it speaks of what stands before it. "My mate counted, 80 for 8" of nothing at all.
                    throw refuse(.notASet)
                }
                dropped.append((clause, new))
            } else if let current = running, !clause.contains(where: { isOwn($0, against: current) }), !isFull(clause, instead: current, of: dropped.last?.0) {
                dropped.append((clause, current))
            } else {
                if running != nil { turned = true }
                running = nil
                kept.append(clause)
            }
        }
        guard kept.contains(where: numbers) else { throw refuse(.notASet) }
        // "Eight, but my mate lifted the last three": whose they were is not said.
        if !turned, let theirs = dropped.last(where: { $0.1 == .someone })?.0, kept.last.map({ $0.upperBound <= theirs.lowerBound }) ?? false {
            let most = theirs.compactMap { value($0) }.max() ?? 0
            if kept.flatMap({ $0 }).contains(where: { value($0).map { $0 >= most } ?? false }) { likely = true }
        }
        let own = kept.flatMap { Array(items[$0]) }
        // "Not", "can't" or a question in what was dropped is only harmless where the sentence clearly turns.
        if !turned, dropped.contains(where: { $0.0.contains { tag($0) == .stop } }) { throw refuse(.notASet) }
        if let plan = dropped.last(where: { $0.1 == .plan })?.0 { aimed = numbersOnly(plan) }
        let correctsLast = dropped.contains { $0.0.contains { tag($0) == .last || tag($0) == .rather } }
        items = own
        if correctsLast, let first = items.first { items.insert((.word(.last), first.start, first.start), at: 0) }
        // A set that says weight and count before the rest begins needs nothing from it.
        if !turned { mustBeWhole = true }
    }

    /// "Almost a minute, 52 seconds": the number that follows what nearly was.
    private func isFull(_ clause: Range<Int>, instead subject: Subject, of before: Range<Int>?) -> Bool {
        guard subject == .plan, let before, before.contains(where: { tag($0) == .almost }), let unit = clause.compactMap({ amount(at: $0) }).first, unit.unit == .seconds,
              let nearly = before.compactMap({ amount(at: $0) }).first, nearly.unit == .seconds else { return false }
        return unit.value < nearly.value
    }

    /// What a plan named, read like a set of its own.
    private func numbersOnly(_ range: Range<Int>) -> Aimed? {
        var plan = Self(text: text, context: context)
        plan.items = items[range].filter {
            switch $0.item {
            case .number: return true
            case .word(let word): return [.kg, .lb, .reps, .times, .before, .with, .onto, .seconds].contains(word)
            case .mark("x"): return true
            default: return false
            }
        }
        return plan.asPlan()
    }

    // MARK: - The bar

    /// "20 kilo bar and 30 a side" is 80, "2.5 more on each side" five more.
    private mutating func loadBar() throws {
        guard let side = items.indices.first(where: { tag($0) == .perSide }) else {
            // "85 on the bar" is a weight, "12 with the bar" a count.
            if let bar = items.indices.first(where: { tag($0) == .bar }), let load = amount(before: bar, over: [.filler, .with]), load.unit == nil, load.value >= 25 {
                put(load.value, context.unit == .kg ? .kg : .lb, at: load.from..<load.to)
            }
            return
        }
        guard let plate = amount(before: side, over: [.filler, .more, .plus]) ?? amount(after: side, over: [.filler, .more, .plus, .with, .extra]), plate.unit == nil || plate.unit == .kg || plate.unit == .lb,
              (0.5...150).contains(plate.value) else { throw refuse(.unclearNumber) }
        let around = min(plate.from, side)..<max(plate.to, side + 1)
        let near = max(0, around.lowerBound - 1)..<min(items.count, around.upperBound + 1)
        if let word = near.compactMap({ tag($0) }).first(where: { [.plus, .more, .less, .extra].contains($0) }) {
            items.replaceSubrange(around, with: [(.word(word == .less ? .less : .more), items[around.lowerBound].start, items[around.lowerBound].end), (.number(plate.value * 2), items[plate.from].start, items[plate.from].end),
                                                 (.word(plate.unit ?? (context.unit == .kg ? .kg : .lb)), items[plate.from].start, items[plate.from].end)])
            // The word that said "more" stands in the replaced part or right beside it; beside it, it goes.
            for index in [around.lowerBound + 3, around.lowerBound - 1] where tag(index).map({ [.plus, .more, .less, .extra].contains($0) }) ?? false { items.remove(at: index) }
            return
        }
        guard let bar = items.indices.first(where: { tag($0) == .bar }), let own = amount(before: bar, over: [.filler]) ?? amount(after: bar, over: [.filler, .was, .with]),
              own.from != plate.from, own.unit == nil || own.unit == .kg || own.unit == .lb, own.unit == nil || plate.unit == nil || own.unit == plate.unit,
              (5...30).contains(own.value) || (context.unit == .lb && (15...60).contains(own.value)) else { throw refuse(.unclearNumber) }
        let unit = own.unit ?? plate.unit ?? (context.unit == .kg ? .kg : .lb)
        let total = own.value + 2 * plate.value
        for range in [around, min(own.from, bar)..<max(own.to, bar + 1)].sorted(by: { $0.lowerBound > $1.lowerBound }) {
            items.replaceSubrange(range, with: [(.mark(","), items[range.lowerBound].start, items[range.upperBound - 1].end)])
        }
        items.insert((.number(total), 0, 0), at: 0)
        items.insert((.word(unit), 0, 0), at: 1)
    }
}
