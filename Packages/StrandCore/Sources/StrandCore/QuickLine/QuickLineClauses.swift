import Foundation
import StrandTraining

/// What people say around an entry: they correct themselves, compare, give a span of time or the two halves of a blood
/// pressure one by one. These steps bring such a line into the plain form the reader knows, before it is cut.
extension QuickLine.Reading {
    /// Blood pressure said in centimetres of mercury ("13/8"), as in Spain, France, Italy and Portugal.
    var saysPressureInCentimetres: Bool { ["es", "fr", "it", "pt"].contains(SpokenText.code(language)) }

    func settled(_ given: [Token], pressure: Bool) -> [Token] {
        var tokens = given
        dropDenied(&tokens)
        joinBeers(&tokens)
        if pressure { joinPressure(&tokens) }
        joinSpans(&tokens)
        dropStarts(&tokens)
        dropComparisons(&tokens)
        takeBack(&tokens)
        // What is left of these words says nothing by itself.
        for i in tokens.indices {
            switch tokens[i].item {
            case .correct, .wentTo: tokens[i].item = .filler
            case .low, .high, .compare, .until: tokens[i].item = .unknown
            default: break
            }
        }
        return tokens
    }

    private func isBreak(_ item: Item) -> Bool { switch item { case .comma, .and, .or, .but: return true; default: return false } }
    private func isSmall(_ item: Item) -> Bool { switch item { case .filler, .me, .result, .but, .comma, .wentTo: return true; default: return false } }
    private func isHead(_ item: Item) -> Bool { if case .head = item { return true } else { return false } }

    // MARK: - Said for clarity

    /// "Une pinte de bière" is one beer.
    private func joinBeers(_ tokens: inout [Token]) {
        for i in tokens.indices.reversed() where i > 0 {
            guard case .head(.beer) = tokens[i].item else { continue }
            var before = i - 1
            while before > 0, case .filler = tokens[before].item { before -= 1 }
            switch tokens[before].item { case .head(.beerLarge), .head(.beerSmall): tokens.remove(at: i); default: break }
        }
    }

    /// "Not 10 but 20 minutes", "from 7 pm, not from 6": what is denied beside what holds goes.
    private func dropDenied(_ tokens: inout [Token]) {
        for i in tokens.indices.reversed() where i + 1 < tokens.count {
            guard case .no = tokens[i].item else { continue }
            var at = i + 1
            while at < tokens.count, case .filler = tokens[at].item { at += 1 }
            guard at < tokens.count else { continue }
            if case .time(let denied) = tokens[at].item, denied.hour != nil, at + 1 == tokens.count || isBreak(tokens[at + 1].item),
               tokens[..<i].contains(where: { if case .time(let said) = $0.item { return said.hour != nil } else { return false } }) {
                tokens.removeSubrange(i...at)
                continue
            }
            guard isMeasure(tokens[at].item) else { continue }
            var next = at + 1, turns = false
            while next < tokens.count, isSmall(tokens[next].item) || { if case .but = tokens[next].item { return true } else { return false } }() { turns = true; next += 1 }
            guard turns, next < tokens.count, isMeasure(tokens[next].item), isLike(tokens[at].item, tokens[next].item) else { continue }
            tokens.removeSubrange(i..<next)
        }
    }

    // MARK: - Blood pressure

    private func joinPressure(_ tokens: inout [Token]) {
        func bare(_ index: Int) -> Double? {
            guard tokens.indices.contains(index), case .quantity(let value, nil) = tokens[index].item else { return nil }
            return value
        }
        /// The next bare number, over small words.
        func next(_ index: Int, over: (Item) -> Bool) -> Int? {
            var at = index
            while tokens.indices.contains(at), over(tokens[at].item) { at += 1 }
            return bare(at) == nil ? nil : at
        }
        func fits(_ high: Double, _ low: Double) -> Bool { (80...260).contains(high) && (40...160).contains(low) && high - low >= 15 }
        func high(_ index: Int) -> Bool { if case .high = tokens[index].item { return true } else { return false } }
        func low(_ index: Int) -> Bool { if case .low = tokens[index].item { return true } else { return false } }

        // "La minima 78, la massima 122", "高压128，低压82".
        if let top = tokens.indices.first(where: high), let bottom = tokens.indices.first(where: low),
           let a = next(top + 1, over: isSmall), let b = next(bottom + 1, over: isSmall), a != b, let first = bare(a), let second = bare(b), fits(first, second) {
            let from = min(top, bottom), to = max(a, b)
            if !tokens[from...to].contains(where: { isHead($0.item) }) {
                let start = tokens[from].start, end = tokens[to].end
                tokens.replaceSubrange(from...to, with: [Token(item: .head(.bloodPressure), start: start, end: end), Token(item: .pair(first, second), start: start, end: end)])
            }
        }
        for i in tokens.indices.reversed() where i + 1 < tokens.count {
            // "Ma tension douze sept".
            if saysPressureInCentimetres, let a = bare(i), let b = bare(i + 1), a == a.rounded(), b == b.rounded(), (9...25).contains(a), (5...15).contains(b), a > b,
               tokens[..<i].contains(where: { switch $0.item { case .head(.bloodPressure), .head(.scale("tension")): return true; default: return false } }) {
                tokens.replaceSubrange(i...(i + 1), with: [Token(item: .pair(a, b), start: tokens[i].start, end: tokens[i + 1].end)])
                continue
            }
            // "13 con 8".
            if i + 2 < tokens.count, saysPressureInCentimetres, let a = bare(i), case .with = tokens[i + 1].item, let b = bare(i + 2), (9...25).contains(a), (5...15).contains(b), a > b {
                tokens.replaceSubrange(i...(i + 2), with: [Token(item: .pair(a, b), start: tokens[i].start, end: tokens[i + 2].end)])
            }
        }
        if saysPressureInCentimetres {
            for i in tokens.indices {
                if case .pair(let a, let b) = tokens[i].item, (9...25).contains(a), (5...15).contains(b), a > b { tokens[i].item = .pair(a * 10, b * 10) }
            }
        }
        // "Blood pressure at half past seven: 118, 76".
        guard let head = tokens.indices.first(where: { if case .head(.bloodPressure) = tokens[$0].item { return true } else { return false } }),
              let a = next(head + 1, over: { item in if case .time = item { return true }; if case .comma = item { return true }; if case .but = item { return false }; return self.isSmall(item) }), a + 2 < tokens.count, case .comma = tokens[a + 1].item,
              let first = bare(a), let second = bare(a + 2), fits(first, second) else { return }
        let numbers = Token(item: .pair(first, second), start: tokens[a].start, end: tokens[a + 2].end)
        tokens.removeSubrange(a...(a + 2))
        // The comma between the word and its numbers goes too, or they would be two stretches.
        for k in ((head + 1)..<a).reversed() { if case .comma = tokens[k].item { tokens.remove(at: k) } }
        tokens.insert(numbers, at: head + 1)
    }

    /// "Tennis at one till ten past two": when it began and how long it took.
    private func joinSpans(_ tokens: inout [Token]) {
        for at in tokens.indices.reversed() {
            guard case .until(let end) = tokens[at].item else { continue }
            var from = tokens[..<at].lastIndex { isBreak($0.item) }.map { $0 + 1 } ?? 0
            // "Tennis at three, played till half past four".
            if from > 0, tokens[from..<at].allSatisfy({ isSmall($0.item) }) { from = tokens[..<(from - 1)].lastIndex { isBreak($0.item) }.map { $0 + 1 } ?? 0 }
            for k in from..<at {
                if case .time(let start) = tokens[k].item, start.hour != nil, let minutes = minutes(from: start, to: end) { tokens[at].item = .minutes(minutes); break }
            }
        }
    }

    // MARK: - Differences and starting points

    private func isLike(_ a: Item, _ b: Item) -> Bool {
        switch (a, b) {
        case (.quantity(let x, let first), .quantity(let y, let second)):
            guard x > 0, y > 0, first == nil || second == nil || first == second else { return false }
            return (0.25...4).contains(x / y) || abs(x - y) <= 3
        case (.minutes(let x), .minutes(let y)): return (0.1...10).contains(x / max(y, 1))
        case (.minutes(let x), .quantity(let y, nil)): return (0.25...4).contains(x / max(y, 1))
        case (.quantity(let x, nil), .minutes(let y)): return (0.25...4).contains(x / max(y, 1))
        case (.pair, .pair): return true
        default: return false
        }
    }

    /// The second amount in the measure of the first, where it has none of its own.
    private func filled(_ new: Item, from old: Item) -> Item {
        switch (old, new) {
        case (.quantity(_, let unit), .quantity(let value, nil)): return .quantity(value, unit)
        case (.minutes, .quantity(let value, nil)): return .minutes(value)
        default: return new
        }
    }

    /// "Waist from 92 down to 88": only where it is now counts.
    private func dropStarts(_ tokens: inout [Token]) {
        guard let at = tokens.indices.first(where: { if case .wentTo = tokens[$0].item { return true } else { return false } }), at > 0, at + 1 < tokens.count,
              isMeasure(tokens[at + 1].item), isMeasure(tokens[at - 1].item), isLike(tokens[at - 1].item, tokens[at + 1].item) else { return }
        tokens[at + 1].item = filled(tokens[at + 1].item, from: tokens[at - 1].item)
        var from = at - 1
        if from > 0, case .unknown = tokens[from - 1].item, ["from", "von", "de", "da", "z", "ze", "с", "从", "從", "由", "desde", "dos"].contains(said(tokens[from - 1])) { from -= 1 }
        tokens.removeSubrange(from...at)
    }

    func said(_ token: Token) -> String { String(Array(text)[token.start..<token.end]).lowercased() }

    /// "2 kilos less than in May" weighs nothing. A stretch of its own is handed back as a whole.
    private func dropComparisons(_ tokens: inout [Token]) {
        for at in tokens.indices {
            guard case .compare = tokens[at].item, at > 0, isMeasure(tokens[at - 1].item) else { continue }
            let from = tokens[..<at].lastIndex { isBreak($0.item) }.map { $0 + 1 } ?? 0
            let to = tokens[at...].firstIndex { isBreak($0.item) } ?? tokens.count
            if tokens[from..<(at - 1)].contains(where: { isHead($0.item) || isMeasure($0.item) }) {
                for k in (at - 1)..<to { if case .time = tokens[k].item { continue }; tokens[k].item = .unknown }
            } else { tokens[at].item = .stop }
        }
    }

    // MARK: - Corrections

    private func isSameSort(_ a: QuickWord, _ b: QuickWord) -> Bool {
        if a == b { return true }
        if isDrink(a), isDrink(b) { return true }
        if case .sport = a, case .sport = b { return true }
        return false
    }

    /// "Two coffees, sorry, three", "Kaffee, äh nee, Tee": what follows replaces what it takes back.
    private func takeBack(_ tokens: inout [Token]) {
        func isCorrect(_ index: Int) -> Bool { if tokens.indices.contains(index), case .correct = tokens[index].item { return true } else { return false } }
        // "A beer, no, two": a "no" that stands alone in front of a number.
        for i in tokens.indices where i > 0 && i + 1 < tokens.count {
            guard case .no = tokens[i].item, case .comma = tokens[i - 1].item, said(tokens[i]).count > 1 else { continue }
            var next = i + 1
            if case .comma = tokens[next].item { next += 1 }
            guard next < tokens.count, isMeasure(tokens[next].item), next + 1 == tokens.count || isBreak(tokens[next + 1].item) else { continue }
            tokens[i].item = .correct
        }
        var search = 0
        while let mark = tokens.indices.first(where: { $0 >= search && isCorrect($0) }) {
            search = mark + 1
            var from = mark, to = mark + 1
            func isLoose(_ index: Int) -> Bool {
                guard tokens.indices.contains(index) else { return false }
                switch tokens[index].item { case .comma, .filler, .me, .result, .correct, .no: return true; default: return false }
            }
            while from > 0, isLoose(from - 1) { from -= 1 }
            while isLoose(to) { to += 1 }
            guard from > 0, to < tokens.count else { continue }
            let next = tokens[to...].firstIndex { isBreak($0.item) } ?? tokens.count
            let start = tokens[..<from].lastIndex { isBreak($0.item) }.map { $0 + 1 } ?? 0
            let newHead = tokens[to..<next].first { isHead($0.item) }, oldHead = tokens[start..<from].last { isHead($0.item) }
            if let newHead {
                guard case .head(let new) = newHead.item, case .head(let old)? = oldHead?.item, isSameSort(new, old) else {
                    tokens[mark].item = .comma
                    continue
                }
                // Said again as a whole; the time said before still holds.
                let times = tokens[start..<from].filter { if case .time = $0.item { return true } else { return false } }
                for k in to..<next where isHead(tokens[k].item) { tokens[k].doubt = true }
                tokens.replaceSubrange(start..<to, with: times)
                search = start
                continue
            }
            // "A beer, no, two": the one was not said as a number.
            if case .quantity(let count, nil) = tokens[to].item, (1...20).contains(count), !tokens[start..<from].contains(where: { isMeasure($0.item) }), case .head(let word)? = oldHead?.item, isDrink(word), word != .water {
                var number = tokens[to]
                number.doubt = true
                tokens.replaceSubrange(from...to, with: [number])
                search = from
                continue
            }
            guard isMeasure(tokens[to].item), let old = tokens[start..<from].lastIndex(where: { isMeasure($0.item) }), isLike(tokens[old].item, tokens[to].item) else {
                tokens[mark].item = .comma
                continue
            }
            tokens[old].item = filled(tokens[to].item, from: tokens[old].item)
            tokens[old].doubt = tokens[to].doubt
            tokens.removeSubrange(from...to)
            search = old
        }
    }

    // MARK: - The thing a stretch leaves unsaid

    /// What the last stretch was about, for "yesterday three coffees, today one" and "my wife weighs 62, I 81.4".
    struct Topic {
        var word: QuickWord, name: String, measure: Item?, time: Said
        /// Said as something that happened to the wearer.
        var happened: Bool
    }

    func topic(_ tokens: [Token], time: Said, happened: Bool, name: (Token) -> String) -> Topic? {
        for token in tokens.reversed() {
            guard case .head(let word) = token.item else { continue }
            switch word {
            case .weigh, .site, .bodyFat, .bloodPressure, .pulse, .sport, .water, .caffeine, .caffeineLoosely, .beer, .beerLarge, .beerSmall, .wine, .spirit, .alcohol: break
            case .journal(let id) where JournalBehaviourCatalog.behaviour(id)?.captures.contains(.duration) ?? false: break
            case .slept, .night: return Topic(word: .slept, name: name(token), measure: .minutes(0), time: time, happened: happened)
            default: return nil
            }
            return Topic(word: word, name: name(token), measure: tokens.last { isMeasure($0.item) }?.item, time: time, happened: happened)
        }
        for token in tokens {
            switch token.item {
            case .quantity(let value, let unit) where (unit == .kilogram && (30...250).contains(value)) || (unit == .pound && (70...500).contains(value)):
                return Topic(word: .weigh, name: "", measure: token.item, time: time, happened: happened)
            case .pair(let high, let low) where high >= 80 && low >= 40 && high > low:
                return Topic(word: .bloodPressure, name: "", measure: token.item, time: time, happened: happened)
            default: continue
            }
        }
        return nil
    }

    /// The stretch with the topic put in, or nil when it does not speak of it.
    func completed(_ work: [Token], from topic: Topic, time: Said, turned: Bool) -> [Token]? {
        let otherDay = (time.daysAgo != nil || time.weekday != nil || time.part != nil) && (time.daysAgo ?? -1, time.weekday ?? 0, time.part) != (topic.time.daysAgo ?? -1, topic.time.weekday ?? 0, topic.time.part)
        guard turned || otherDay else { return nil }
        var out = work
        let measures = out.indices.filter { isMeasure(out[$0].item) }
        if measures.isEmpty {
            // "Two beers yesterday, none today".
            guard topic.happened, otherDay, topic.time.daysAgo != nil || topic.time.weekday != nil, isDrink(topic.word), topic.word != .water, let last = out.last,
                  out.contains(where: { if case .no = $0.item { return true } else { return false } }),
                  out.allSatisfy({ switch $0.item { case .no, .now, .filler, .time, .me, .result, .but, .eat, .with: return true; default: return false } }) else { return nil }
            out.append(Token(item: .head(topic.word), start: last.end, end: last.end))
            return out
        }
        guard out.allSatisfy({ switch $0.item { case .now, .filler, .time, .me, .result, .but, .eat, .with, .effort: return true; default: return isMeasure($0.item) } }) else { return nil }
        for k in measures {
            if let measure = topic.measure, case .quantity(_, nil) = out[k].item {
                let new = filled(out[k].item, from: measure)
                if accepts(topic.word, new) { out[k].item = new }
            }
            guard accepts(topic.word, out[k].item) else { return nil }
        }
        out.insert(Token(item: .head(topic.word), start: out[0].start, end: out[0].start), at: 0)
        return out
    }
}
