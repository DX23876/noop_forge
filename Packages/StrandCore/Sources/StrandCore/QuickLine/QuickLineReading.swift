import Foundation
import StrandTraining

extension QuickLine {
    /// One line being read. The line is cut at commas and at "and"; within a stretch every number belongs to the thing
    /// that can hold its unit, before it ("400 mg magnesium") or behind it ("magnesium 400 mg"), whichever way the
    /// stretch began. Words that stay unused are handed back.
    struct Reading {
        let text: String, language: String
        let clock: QuickLineClock
        let pounds: Bool

        typealias Said = QuickLineClock.Said

        enum Item {
            case head(QuickWord)
            case quantity(Double, QuickWord?)
            case pair(Double, Double)
            case minutes(Double)
            case time(Said)
            case effort(Effort)
            case large, small, double, few
            case quality(Int)
            case eat(strong: Bool)
            case no, with, stop, filler, unknown, edible
            case comma, and, or
            // Taken care of by `QuickLineClauses` or where the line is cut.
            case other, me, but, result, correct, compare, low, high, wentTo, unsure
            /// "Now", which is not yesterday any more.
            case now
            /// "Till 11:30".
            case until(Said)
        }

        struct Token {
            var item: Item; var start: Int; var end: Int
            /// More than one reading was possible: what is made of it is asked.
            var doubt = false
            var used = false
        }

        /// `either`: joined by "or", so a number in front is not the only one.
        private struct Segment { var tokens: [Token]; var joined: Bool; var either = false
            /// Begins with "but", "I" or "ended up": it turns away from the stretch before.
            var turned = false
        }

        private var chinese: Bool { SpokenText.code(language) == "zh" }

        func answer() -> Answer {
            let characters = Array(text), whole = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // A question is never an entry.
            guard !whole.isEmpty else { return Answer(entries: [], leftover: []) }
            var tokens = self.tokens()
            if text.contains(where: { $0 == "?" || $0 == "？" }), !answersItself(tokens) { return Answer(entries: [], leftover: [whole]) }
            tokens.append(Token(item: .comma, start: characters.count, end: characters.count))

            var segments: [Segment] = [], current: [Token] = [], joined = false, either = false, turned = false
            func has(_ test: (Item) -> Bool) -> Bool { current.contains { test($0.item) } }
            for token in tokens {
                switch token.item {
                // "My sister ran 12 I ran 5", "wanted to run ended up walking": a turn without a comma.
                case .me where isSomeoneElse(current) && has({ isMeasure($0) || isHead($0) }), .result where has({ if case .stop = $0 { return true } else { return false } }) && has(isHead):
                    segments.append(Segment(tokens: current, joined: joined, either: either, turned: turned)); joined = false; either = false; turned = true
                    current = [token]
                case .but:
                    if !current.isEmpty { segments.append(Segment(tokens: current, joined: joined, either: either, turned: turned)); either = false }
                    joined = !segments.isEmpty; turned = true; current = []
                case .comma, .and, .or:
                    if !current.isEmpty { segments.append(Segment(tokens: current, joined: joined, either: either, turned: turned)); joined = false; either = false; turned = false }
                    if case .or = token.item { either = !segments.isEmpty }
                    if case .comma = token.item { joined = false } else if !segments.isEmpty { joined = true }
                    if case .or = token.item, let last = segments.last, last.tokens.contains(where: { if case .no = $0.item { return true } else { return false } }) {
                        current = [Token(item: .no, start: token.start, end: token.end)]
                    } else { current = [] }
                default:
                    if case .result = token.item { turned = true }
                    if case .me = token.item { turned = true }
                    if case .now = token.item { turned = true }
                    // "The day before yesterday 83.1 this morning 82.4": another day is another stretch.
                    if case .time(let said) = token.item, said.daysAgo != nil || said.weekday != nil, has(isMeasure), current.contains(where: {
                        if case .time(let old) = $0.item { return (old.daysAgo != nil || old.weekday != nil) && (old.daysAgo, old.weekday) != (said.daysAgo, said.weekday) } else { return false }
                    }) {
                        segments.append(Segment(tokens: current, joined: joined, either: either, turned: turned)); joined = false; either = false; turned = false; current = []
                    }
                    current.append(token)
                }
            }

            func slice(_ from: Int, _ to: Int) -> String {
                String(characters[max(0, from)..<min(characters.count, max(from, to))])
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;，。、；!！")))
            }

            // Questions, plans and instructions are not entries: the stretch, and what is joined to it by "and".
            var stopped = segments.map { isSomeoneElse($0.tokens) || $0.tokens.contains { if case .stop = $0.item { return true } else { return false } } }
            // "Paul ran 10k, I did 5": a name in front, and then the wearer's own.
            for index in segments.indices.dropLast() where !stopped[index] {
                func first(_ at: Int) -> Token? { segments[at].tokens.first { if case .filler = $0.item { return false } else { return true } } }
                guard let name = first(index), case .unknown = name.item, characters[name.start].isUppercase, case .me? = first(index + 1)?.item,
                      segments[index].tokens.contains(where: { if case .head(let word) = $0.item { switch word { case .sport, .weigh, .bloodPressure, .pulse: return true; default: return false } } else { return false } }) else { continue }
                stopped[index] = true
            }
            for index in segments.indices where index > 0 && stopped[index - 1] && segments[index].joined && !segments[index].turned { stopped[index] = true }

            var entries: [Entry] = [], leftover: [String] = []
            var lineTime = Said(), pending: [Token] = [], eating = false
            var chain = 0                  // where the entries of this "and" chain begin
            var openTime: [Int] = []       // entries of this "and" chain that carry no time of their own
            var lastSlept = false, topic: Topic?, planned = false
            var entryStart = 0             // where the last stretch with an entry began
            var restRun: (start: Int, end: Int)?
            func rest(_ from: Int, _ to: Int, extend: Bool) {
                if extend, let run = restRun { restRun = (run.start, to) } else { flush(); restRun = (from, to) }
            }
            func flush() {
                if let run = restRun { let words = slice(run.start, run.end); if !words.isEmpty { leftover.append(words) } }
                restRun = nil
            }

            for (index, segment) in segments.enumerated() {
                let from = (pending.first ?? segment.tokens.first)?.start ?? 0, to = segment.tokens.last?.end ?? 0
                if !segment.joined { openTime = []; chain = entries.count }
                if stopped[index] {
                    rest(from, to, extend: index > 0 && stopped[index - 1] && segment.joined); lastSlept = false
                    var time = Said()
                    for token in segment.tokens { if case .time(let said) = token.item { time = merge(time, said) } }
                    topic = self.topic(segment.tokens, time: time, happened: false) { slice($0.start, $0.end) } ?? topic
                    planned = !isSomeoneElse(segment.tokens)
                    continue
                }

                var work = pending + segment.tokens
                if segment.either { for k in pending.indices { pending[k].doubt = true; work[k].doubt = true } }
                pending = []
                foods(&work, eating: &eating, continued: segment.joined || index > 0)
                var time = Said(), hasTime = false
                for k in work.indices {
                    if case .time(let said) = work[k].item { time = merge(time, said); hasTime = true; work[k].used = true }
                }
                var heads = work.indices.filter { if case .head = work[$0].item { return true } else { return false } }

                // "Yesterday tea, now coffee".
                if !hasTime, !lineTime.isEmpty || topic != nil, segment.tokens.contains(where: { if case .now = $0.item { return true } else { return false } }) { time.daysAgo = 0; hasTime = true }
                // "On Monday 90.2 and today 89.6 on the scale": the thing is named with the second.
                if heads.isEmpty, entries.isEmpty, hasTime, index + 1 < segments.count, !stopped[index + 1], work.contains(where: { isMeasure($0.item) }) {
                    var next = Said()
                    for token in segments[index + 1].tokens { if case .time(let said) = token.item { next = merge(next, said) } }
                    if next.daysAgo != time.daysAgo || next.weekday != time.weekday, next.daysAgo != nil || next.weekday != nil, segments[index + 1].tokens.contains(where: { isMeasure($0.item) }) {
                        topic = self.topic(segments[index + 1].tokens, time: next, happened: true) { slice($0.start, $0.end) } ?? topic
                    }
                }
                // "Yesterday three coffees, today one": the thing is the one just named.
                var unsaid: Topic?
                if heads.isEmpty, let topic, let whole = completed(work, from: topic, time: time, turned: segment.turned) {
                    work = whole; unsaid = topic
                    for k in work.indices { if case .time = work[k].item { work[k].used = true } }
                    heads = work.indices.filter { if case .head = work[$0].item { return true } else { return false } }
                }

                if heads.isEmpty {
                    let left = work.filter { !$0.used && !isFiller($0.item) }
                    let denies = work.contains { isNo($0.item) }
                    // "A beer, a small one".
                    if let last = entries.indices.last, entries[last].kind == .alcohol, entries[last].missing == [.size], left.count == 1, !denies {
                        var size: String?
                        switch left[0].item { case .small: size = "beer_small"; case .large: size = "beer_large"; default: break }
                        if let size, entries[last].id == nil { entries[last].id = size; entries[last].missing = []; continue }
                    }
                    // "Two or three coffees": the number waits for what it counts.
                    if index + 1 < segments.count, segments[index + 1].either, !left.isEmpty, left.allSatisfy({ isMeasure($0.item) }) { pending = work; continue }
                    // "Slept seven hours, badly".
                    if lastSlept, left.count == 1, case .quality(let quality) = left[0].item,
                       let when = resolve(Said()) {
                        if entries.last?.kind == .nightFeel { continue }
                        entries.append(Entry(kind: .nightFeel, amount: Double(quality), when: when.when, certainty: .clear, missing: [], text: slice(from, to)))
                        continue
                    }
                    if left.isEmpty, denies, let last = entries.indices.last {
                        // "Coffee, none today" takes back what stands in front.
                        let text = slice(entryStart, to)
                        if let denied = denied(entries[last], text: text) { entries[last] = denied } else { entries.removeLast(); rest(entryStart, to, extend: false) }
                        continue
                    }
                    if left.isEmpty {
                        guard hasTime else { continue }
                        if entries.isEmpty { lineTime = merge(lineTime, time) } else {
                            // "Coffee and tea, this morning": a time by itself belongs to what stands before it.
                            for k in entries.indices where entries[k].when.precision == .notSaid && entries[k].kind != .nightFeel {
                                if let when = resolve(time) { entries[k].when = when.when; entries[k].certainty = .likely }
                            }
                        }
                        continue
                    }
                    if !denies, complete(&entries, with: left) {
                        if hasTime, let last = entries.indices.last, entries[last].when.precision == .notSaid, let when = resolve(time) { entries[last].when = when.when }
                        continue
                    }
                    if let entry = headless(left, time: time.filled(from: lineTime), text: slice(from, to)) {
                        entries.append(entry); lastSlept = false
                        continue
                    }
                    // "30 minutes, easy, bike": measures before the thing they measure.
                    if entries.isEmpty, index + 1 < segments.count, left.allSatisfy({ isMeasure($0.item) }) { pending = work; continue }
                    // "Weighed 82, or rather 80.2": a number nobody took may be about the entry in front.
                    if let last = entries.indices.last, left.contains(where: { isMeasure($0.item) }) { entries[last].certainty = .likely }
                    rest(from, to, extend: false)
                    continue
                }

                var found: [Entry] = []
                var unclear = false, deniedBehind = false
                let slept = read(&work, heads: heads, into: &found, unclear: &unclear, deniedBehind: &deniedBehind, text: { slice($0, $1) })
                if let unsaid { for k in found.indices { if found[k].name?.isEmpty ?? false { found[k].name = unsaid.name }; if found[k].text.isEmpty { found[k].text = slice(from, to) } } }
                // "Wanted to run 10 km, 6 km in 41 minutes" without a word that turns: perhaps still the plan.
                if planned, !segment.turned { for k in found.indices { found[k].certainty = .likely } }
                planned = false
                if unclear { rest(from, to, extend: false); lastSlept = false; continue }
                entryStart = from
                // "Coffee and tea not drunk" may deny both.
                if deniedBehind, segment.joined { for k in entries.indices where k >= chain { entries[k].certainty = .likely } }
                lastSlept = slept
                let said = time.filled(from: lineTime)
                if hasTime, index == 0 || entries.isEmpty, leads(work, heads[0]) { lineTime = merge(lineTime, time) }
                guard let when = resolve(said) else { rest(from, to, extend: false); continue }
                topic = self.topic(work, time: said, happened: true) { slice($0.start, $0.end) } ?? topic
                for k in found.indices {
                    if found[k].kind == .nightFeel {
                        // A night is rated for the morning it ended on; "last night" is this morning's.
                        var night = Said()
                        if said.part == nil, let days = said.daysAgo, days > 0 { night.daysAgo = days }
                        if let resolved = resolve(night) { found[k].when = resolved.when }
                        continue
                    }
                    found[k].when = when.when
                    if when.likely || work.contains(where: { if case .time = $0.item { return $0.doubt } else { return false } }) { found[k].certainty = .likely }
                }
                if hasTime, segment.joined, !leads(work, heads[0]) {
                    // "Coffee and tea this morning": said once, at the end, for both.
                    for k in openTime where entries[k].kind != .nightFeel { entries[k].when = when.when; entries[k].certainty = .likely }
                    openTime = []
                }
                // What cannot be logged is told as a whole, not once more word by word.
                let nothing = !found.isEmpty && found.allSatisfy { $0.kind == .cannotLog }
                if nothing { for k in found.indices { found[k].text = slice(from, to) } }
                // "I'm ill and have a cold" is one thing said twice.
                found.removeAll { new in
                    new.kind == .journal && new.amount == nil && entries.contains { $0.kind == .journal && $0.id == new.id && $0.answer == new.answer && $0.when.day == new.when.day }
                }
                // A word nobody knows or a number nobody took can change everything ("my dog weighed 35 kg").
                if !nothing, work.contains(where: { matters($0) }) { for k in found.indices { found[k].certainty = .likely } }
                let first = entries.count
                entries += found
                if !hasTime { openTime += Array(first..<entries.count) }
                if !nothing { leftovers(work) { rest($0, $1, extend: false) } }
            }
            // One weight, one pressure, one night: the second of the same moment contradicts the first.
            for k in entries.indices {
                let entry = entries[k]
                guard [QuickLine.Kind.weight, .bodyMeasure, .bloodPressure, .pulse, .nightFeel].contains(entry.kind) || entry.unit == "scale" else { continue }
                for other in entries.indices where other != k && entries[other].kind == entry.kind && entries[other].id == entry.id && entries[other].when == entry.when { entries[k].certainty = .likely }
            }
            if tokens.contains(where: { if case .unsure = $0.item { return true } else { return false } }) { for k in entries.indices { entries[k].certainty = .likely } }
            for token in pending where !isFiller(token.item) { rest(token.start, token.end, extend: restRun != nil) }
            flush()
            return Answer(entries: entries, leftover: leftover)
        }

        private func isBreakItem(_ item: Item) -> Bool { switch item { case .comma, .and, .or, .but: return true; default: return false } }

        /// How long from one clock time to another; "from 12:10 to 1:25" crosses noon.
        func minutes(from start: Said, to end: Said) -> Double? {
            guard let a = start.hour, let b = end.hour, start.minute < 60, end.minute < 60 else { return nil }
            var minutes = Double((b - a) * 60 + end.minute - start.minute)
            while minutes <= 0 { minutes += 720 }
            // "Afternoon one o'clock" to "two ten" with and without its part of the day.
            if minutes > 720 { minutes -= 720 }
            return minutes <= 360 ? minutes : nil
        }

        private func resolve(_ said: Said) -> (when: When, likely: Bool)? { clock.when(said) }

        private func leads(_ work: [Token], _ head: Int) -> Bool {
            for token in work[..<head] { if case .time = token.item { return true } }
            return false
        }

        private func merge(_ a: Said, _ b: Said) -> Said {
            var out = a
            if let days = b.daysAgo { out.daysAgo = days }
            if let weekday = b.weekday { out.weekday = weekday }
            if let part = b.part { out.part = part }
            if let hour = b.hour { out.hour = hour; out.minute = b.minute; out.open = b.open }
            if let minutes = b.minutesAgo { out.minutesAgo = minutes }
            return out
        }

        private func isFiller(_ item: Item) -> Bool {
            switch item { case .filler, .time, .eat, .with, .no, .me, .result, .but, .now: return true; default: return false }
        }

        private func isHead(_ item: Item) -> Bool { if case .head = item { return true } else { return false } }

        /// "My wife weighs 62", "mia madre ha la pressione alta": somebody else is what the stretch is about. "Coffee with my
        /// wife" and "my wife made me a coffee" are not.
        private func isSomeoneElse(_ tokens: [Token]) -> Bool {
            guard !tokens.contains(where: { if case .me = $0.item { return true } else { return false } }) else { return false }
            let first = tokens.first { token in switch token.item { case .filler, .time, .no: return false; default: return true } }
            if case .other? = first?.item { return tokens.count > 1 } else { return false }
        }

        /// "Alcohol yesterday? None": a question answered in the same line.
        private func answersItself(_ tokens: [Token]) -> Bool {
            guard let mark = text.firstIndex(where: { $0 == "?" || $0 == "？" }) else { return true }
            let at = text.distance(from: text.startIndex, to: mark)
            let before = tokens.filter { $0.end <= at }, after = tokens.filter { $0.start > at }
            guard !text[text.index(after: mark)...].contains(where: { $0 == "?" || $0 == "？" }), before.contains(where: { isHead($0.item) }), !after.isEmpty else { return false }
            return before.allSatisfy { switch $0.item { case .head, .time, .filler, .comma: return true; default: return false } }
                && after.allSatisfy { switch $0.item { case .no, .filler, .comma: return true; default: return false } } && after.contains { isNo($0.item) }
        }

        private func isNo(_ item: Item) -> Bool { if case .no = item { return true } else { return false } }

        /// The same thing, denied; nil where there is nothing to deny.
        private func denied(_ entry: Entry, text: String) -> Entry? {
            var out = entry
            switch entry.kind {
            case .caffeine: out.kind = .journal; out.id = "caffeine"
            case .alcohol: out.kind = .journal; out.id = "alcohol"
            case .journal where entry.answer == true: break
            default: return nil
            }
            out.name = nil; out.amount = nil; out.unit = nil; out.count = nil; out.missing = []; out.answer = false; out.certainty = .likely; out.text = text
            return out
        }

        func isMeasure(_ item: Item) -> Bool {
            switch item { case .quantity, .minutes, .effort, .pair: return true; default: return false }
        }

        // MARK: - Words to tokens

        private func tokens() -> [Token] {
            let characters = Array(text)
            let pieces = SpokenText.pieces(text, language: language, phrases: QuickWord.phrases(language), halfBefore: { isUnit($0) })
            var out: [Token] = [], i = 0
            func tag(_ index: Int) -> QuickWord? {
                guard index >= 0, index < pieces.count, case .tag(let word) = pieces[index].kind else { return nil }
                return word
            }
            func number(_ index: Int, weak: Bool = false) -> Double? {
                guard index >= 0, index < pieces.count, case .number(let value, let isWeak, _) = pieces[index].kind, weak || !isWeak else { return nil }
                return value
            }
            func mark(_ index: Int) -> Character? {
                guard index >= 0, index < pieces.count, case .mark(let mark) = pieces[index].kind else { return nil }
                return mark
            }
            func isHalf(_ index: Int) -> Bool {
                guard index >= 0, index < pieces.count, case .half = pieces[index].kind else { return false }
                return true
            }
            func add(_ item: Item, _ count: Int, doubt: Bool = false) {
                out.append(Token(item: item, start: pieces[i].start, end: pieces[i + count - 1].end, doubt: doubt))
                i += count
            }
            func written(_ index: Int) -> String { String(characters[pieces[index].start..<pieces[index].end]).lowercased() }
            func clockTime(_ value: Double, at index: Int, open: Bool) -> Said {
                var said = Said()
                let hour = value.rounded(.down)
                said.hour = Int(hour)
                let written = String(characters[pieces[index].start..<pieces[index].end])
                if value != hour {
                    // "7.30 Uhr" is written like a decimal, "halb"/"y media" really is a half.
                    let split = written.split(whereSeparator: { $0 == "." || $0 == "," })
                    if split.count == 2, let minute = Int(split[1]), split[1].count == 2 { said.minute = minute } else { said.minute = Int(((value - hour) * 60).rounded()) }
                }
                said.open = open && hour < 12 && !written.hasPrefix("0")
                return said
            }
            /// A clock time starting at a number, and how many pieces it takes.
            func clock(from index: Int, sure: Bool) -> (Said, Int)? {
                guard let value = number(index, weak: sure), (0...24).contains(value) else { return nil }
                // "à 0,95" is a value, "um 7.30" a time.
                if value != value.rounded(.down) {
                    let fraction = written(index).split(whereSeparator: { $0 == "." || $0 == "," })
                    if fraction.count == 2, written(index).contains(where: \.isNumber), fraction[1].count > 2 || (value * 100).truncatingRemainder(dividingBy: 100) >= 60 || (fraction[1].count == 1 && tag(index + 1) != .oclock) { return nil }
                }
                var said = clockTime(value, at: index, open: true), used = 1, certain = sure
                if mark(index + 1) == ":", let minute = number(index + 2), minute < 60 {
                    said.minute = Int(minute); said.open = false; used = 3; certain = true
                    if tag(index + used) == .hour, !sure { return nil }
                }
                if tag(index + used) == .oclock {
                    used += 1; certain = true
                    if chinese, tag(index + used) == .halfOf || isHalf(index + used), !isUnit(tag(index + used + 1)) { said.minute = 30; used += 1 }
                    else if let minute = number(index + used), minute < 60, minute >= 1, minute == minute.rounded(), used == 2 {
                        let after = tag(index + used + 1)
                        if after == .minute && chinese { said.minute = Int(minute); used += 2 }
                        else if !isUnit(after) { said.minute = Int(minute); used += 1 }
                    }
                } else if sure, tag(index + used) == .hour {
                    used += 1
                    if let minute = number(index + used), minute < 60, minute == minute.rounded(), !isUnit(tag(index + used + 1)) || tag(index + used + 1) == .minute {
                        said.minute = Int(minute); said.open = false; used += tag(index + used + 1) == .minute ? 2 : 1
                    }
                } else if certain, used == 1, let minute = number(index + 1), (10..<60).contains(minute), minute == minute.rounded(), !isUnit(tag(index + 2)) {
                    said.minute = Int(minute); used += 1       // "at seven thirty"
                } else if sure, used == 1, isUnit(tag(index + 1)) { return nil }
                switch tag(index + used) {
                case .quarterPast?: said.minute = 15; used += 1
                case .quarterTo?:
                    if !["de", "en", "pl"].contains(SpokenText.code(language)) { said.hour = (said.hour ?? 0) - 1; said.minute = 45; used += 1 }
                case .am?: if said.hour == 12 { said.hour = 0 }; said.open = false; used += 1; certain = true
                case .pm?: if let hour = said.hour, hour < 12 { said.hour = hour + 12 }; said.open = false; used += 1; certain = true
                default: break
                }
                return certain ? (said, used) : nil
            }

            /// "2 to 3", "2-3", "两三杯": how many pieces a range of two numbers takes.
            func range(from index: Int) -> Int? {
                guard let first = number(index), first > 0 else { return nil }
                if chinese, first < 10, index + 1 < pieces.count, pieces[index].key != "", let second = number(index + 1), second == first + 1, second < 10 { return 2 }
                guard index + 2 < pieces.count, let second = number(index + 2), second > first, second <= first * 3 + 2, tag(index + 3) != .oclock else { return nil }
                return mark(index + 1) == "-" || (mark(index + 1) == nil && Self.rangeWords.contains(written(index + 1))) ? 3 : nil
            }
            /// "1 500 ml": a space between the thousands. Doubtful where it may as well be one tablet of 500 mg.
            func spaced(from index: Int) -> (value: Double, doubt: Bool)? {
                guard let first = number(index), (1..<100).contains(first), first == first.rounded(), pieces[index].key.isEmpty, let rest = number(index + 1),
                      written(index + 1).count == 3, written(index + 1).allSatisfy(\.isNumber), pieces[index + 1].start == pieces[index].end + 1 else { return nil }
                switch tag(index + 2) {
                case .ml?, .kcal?, .metre?, .iu?, .cannot("steps")?: return (first * 1000 + rest, false)
                case .milligram?, .microgram?, .gram?: return (first * 1000 + rest, !written(index + 1).hasPrefix("0"))
                default: return nil
                }
            }
            /// Three digits behind one separator are thousands of some units and decimals of others: nobody runs 42,195 km, and
            /// nobody drinks one and a half millilitres.
            func measured(_ value: Double, at index: Int, _ unit: QuickWord) -> Double {
                let digits = written(index), parts = digits.split(whereSeparator: { $0 == "." || $0 == "," })
                guard parts.count == 2, parts[1].count == 3, digits.allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }), let whole = Double(parts[0]), let rest = Double(parts[1]) else { return value }
                switch unit {
                case .km, .mile, .kilogram, .litre: return whole + rest / 1000
                case .ml, .milligram, .iu, .kcal, .gram, .metre:
                    return digits.contains(".") && ["fr", "pl", "ru"].contains(SpokenText.code(language)) && whole > 0 ? whole * 1000 + rest : value
                default: return value
                }
            }
            /// "1:15 h", "1:02:30", and "in 22:30" behind a distance: a duration in minutes.
            func lasted(from index: Int) -> (minutes: Double, count: Int, doubt: Bool)? {
                guard mark(index + 1) == ":", let first = number(index), first == first.rounded(), let second = number(index + 2), second < 60 else { return nil }
                if mark(index + 3) == ":", let third = number(index + 4), third < 60, first < 24 { return (first * 60 + second + third / 60, 5, false) }
                if tag(index + 3) == .hour {
                    // "7:30 h" is half past seven where people write the clock like that.
                    guard first < 6 || ["de", "en", "ru"].contains(SpokenText.code(language)) else { return nil }
                    return (first * 60 + second, 4, first >= 6)
                }
                guard index > 0, Self.inWords.contains(written(index - 1)) else { return nil }
                var distance: Double?
                for token in out.reversed() {
                    if case .comma = token.item { break }
                    if case .quantity(let value, let unit) = token.item, let unit, [.km, .mile, .metre].contains(unit) {
                        distance = unit == .mile ? value * 1.609344 : unit == .metre ? value / 1000 : value; break
                    }
                }
                guard let distance, distance > 0 else { return nil }
                if (2.5...45).contains((first + second / 60) / distance) { return (first + second / 60, 3, false) }
                return (0.9...20).contains((first * 60 + second) / distance) ? (first * 60 + second, 3, false) : nil
            }
            /// A calendar day and how many pieces it takes; `daysAgo` is nil when it is ambiguous, still to come or years away.
            func date(from index: Int) -> (daysAgo: Int?, count: Int)? {
                func year(_ at: Int) -> (Int, Int)? {
                    var next = at
                    if next < pieces.count, ["de", ","].contains(written(next)) || tag(next) == .filler { next += 1 }
                    guard let value = number(next), value == value.rounded(), (1900...2100).contains(value), !isUnit(tag(next + 1)) else { return nil }
                    return (Int(value), next + 1 - at)
                }
                if let day = number(index), day == day.rounded(), (1...31).contains(day) {
                    var next = index + 1
                    // "24th of december", "24. Dezember", "24 de diciembre".
                    while next < pieces.count, next < index + 3, ["th", "st", "nd", "rd", "of", "de", ".", "er", "º"].contains(written(next)) { next += 1 }
                    if case .month(let month)? = tag(next) {
                        let end = year(next + 1)
                        return (self.clock.daysAgo(day: Int(day), month: month, year: end?.0), next + 1 + (end?.1 ?? 0) - index)
                    }
                }
                if chinese, let month = number(index), month == month.rounded(), (1...12).contains(month), index + 3 < pieces.count, written(index + 1) == "月",
                   let day = number(index + 2), day == day.rounded(), (1...31).contains(day), ["日", "号", "號"].contains(written(index + 3)) {
                    return (self.clock.daysAgo(day: Int(day), month: Int(month), year: nil), 4)
                }
                if case .month(let month)? = tag(index), SpokenText.code(language) == "en", let day = number(index + 1), day == day.rounded(), (1...31).contains(day), !isUnit(tag(index + 2)) {
                    var used = 2
                    if index + used < pieces.count, ["th", "st", "nd", "rd"].contains(written(index + used)) { used += 1 }
                    let end = year(index + used)
                    return (self.clock.daysAgo(day: Int(day), month: month, year: end?.0), used + (end?.1 ?? 0))
                }
                guard number(index) != nil, pieces[index].key.isEmpty else { return nil }
                return numeric(from: index)
            }
            /// "24.12.", "14/06/2026", "2026-06-14".
            func numeric(from index: Int) -> (daysAgo: Int?, count: Int)? {
                var at = pieces[index].start, parts: [String] = [], marks: [Character] = []
                while at < characters.count, parts.count < 3 {
                    var digits = ""
                    while at < characters.count, characters[at].isASCII, characters[at].isNumber { digits.append(characters[at]); at += 1 }
                    guard !digits.isEmpty else { break }
                    parts.append(digits)
                    guard parts.count < 3, at < characters.count, "./-".contains(characters[at]) else { break }
                    marks.append(characters[at]); at += 1
                }
                guard parts.count >= 2, let first = Int(parts[0]), let second = Int(parts[1]), marks.count == 1 || marks[0] == marks[1] else { return nil }
                let said = index > 0 && Self.dateWords.contains(written(index - 1))
                var day = first, month = second, year: Int?
                if parts.count == 3 {
                    if parts[0].count == 4, let last = Int(parts[2]) { (day, month, year) = (last, second, first) }
                    else if [2, 4].contains(parts[2].count), let last = Int(parts[2]) { year = last < 100 ? 2000 + last : last } else { return nil }
                    guard parts[0].count <= 2 || parts[0].count == 4 else { return nil }
                } else {
                    guard parts[0].count <= 2, parts[1].count <= 2 else { return nil }
                    // "14.6." needs its last point and something behind it, or a word that announces a day; else it is a decimal.
                    if marks[0] == "." { guard SpokenText.code(language) != "en", marks.count == 2 && characters[at...].contains(where: { $0.isLetter || $0.isNumber }) || (said && (marks.count == 2 || parts[1].count == 2)) else { return nil } }
                    else { guard marks == ["/"], said else { return nil } }
                }
                var unsure = false
                if SpokenText.code(language) == "en", marks[0] == "/", parts[0].count <= 2 {
                    // The day comes first in one English country and second in the other.
                    if month > 12 { swap(&day, &month) } else if day <= 12, day != month { unsure = true }
                }
                guard (1...31).contains(day), (1...12).contains(month) else { return nil }
                var count = 1
                while index + count < pieces.count, pieces[index + count].start < at { count += 1 }
                return (unsure ? nil : self.clock.daysAgo(day: day, month: month, year: year), count)
            }

            let pressure = pieces.contains { piece in
                if case .tag(let word) = piece.kind { return [.bloodPressure, .low, .high, .scale("tension")].contains(word) } else { return false }
            }
            let lasts = pieces.contains { piece in
                if case .tag(let word) = piece.kind { switch word { case .sport, .journal("sauna"), .journal("nap"): return true; default: return false } } else { return false }
            }
            /// How many pieces "times" takes with its number: "2 mal", "2 x", "deux fois".
            func times(_ index: Int) -> Int? {
                if tag(index + 1) == .piece, written(index + 1) == "x" || written(index + 1) == "х" { return 2 }
                if mark(index + 1) == "x" { return 2 }
                guard index + 1 < pieces.count, mark(index + 1) == nil else { return nil }
                return ["times", "mal", "veces", "fois", "volte", "vezes", "razy", "раза", "раз", "次"].contains(written(index + 1)) ? 2 : nil
            }
            /// "Halb elf" is half past ten.
            func halfBefore(_ index: Int) -> Said? {
                guard SpokenText.code(language) == "de", isHalf(index) || tag(index) == .halfOf, let hour = number(index + 1), (1...12).contains(hour), hour == hour.rounded(), !isUnit(tag(index + 2)) else { return nil }
                var said = Said(); said.hour = hour == 1 ? 12 : Int(hour) - 1; said.minute = 30; said.open = true
                return said
            }
            func isClock(_ word: QuickWord) -> Bool { switch word { case .clock, .halfPast, .halfTo, .quarterTo, .quarterPast, .oclock: return true; default: return false } }
            let named = pieces.contains { if case .tag(.journal) = $0.kind { return true } else { return false } }
            /// A clock time in any form: "9", "halb elf", "quarter to seven", "пол-одиннадцатого".
            func anyClock(_ index: Int) -> (Said, Int)? {
                var said = Said()
                // "Till twenty past" counts from an hour that is not said here.
                if index + 1 < pieces.count, ["past", "after", "to", "nach", "vor"].contains(written(index + 1)) { return nil }
                if let half = halfBefore(index) { return (half, 2) }
                switch tag(index) {
                case .clock(let value)?:
                    said.hour = value < 1 ? 12 : Int(value); said.minute = Int((value - value.rounded(.down)) * 60); said.open = true
                    return (said, 1)
                case .halfTo?, .halfPast?, .quarterPast?, .quarterTo?:
                    guard let hour = number(index + 1, weak: true), (1...24).contains(hour) else { return nil }
                    let before = tag(index) == .halfTo || tag(index) == .quarterTo
                    said.hour = before ? (hour == 1 ? 12 : Int(hour) - 1) : Int(hour)
                    said.minute = tag(index) == .quarterPast ? 15 : tag(index) == .quarterTo ? 45 : 30; said.open = hour < 12
                    return (said, 2)
                case .noon?: said.hour = 12; return (said, 1)
                default: return clock(from: tag(index) == .at ? index + 1 : index, sure: true).map { ($0.0, $0.1 + (tag(index) == .at ? 1 : 0)) }
                }
            }
            /// "From 12:10 to 1:25", "10:15-11:00": when it began and how long it took.
            func fromTo(_ index: Int) -> (said: Said, minutes: Double, count: Int, doubt: Bool)? {
                guard lasts else { return nil }
                let leads = Self.fromWords.contains(written(index)), first = leads ? index + 1 : index
                guard let (start, used) = leads ? anyClock(first) : clock(from: first, sure: false) else { return nil }
                let to = first + used
                guard to < pieces.count, mark(to) == "-" || Self.untilWords.contains(written(to)), let (end, more) = anyClock(to + 1), !isUnit(tag(to + 1 + more)), let minutes = minutes(from: start, to: end) else { return nil }
                return (start, minutes, to + 1 + more - index, minutes > 240)
            }

            while i < pieces.count {
                if lasts, !out.isEmpty, Self.untilOnly.contains(written(i)), let (end, used) = anyClock(i + 1) {
                    let began = out.lastIndex { isBreakItem($0.item) }.map { $0 + 1 } ?? 0
                    if out[began...].contains(where: { if case .time(let said) = $0.item { return said.hour != nil } else { return false } }) { add(.until(end), used + 1); continue }
                }
                if let span = fromTo(i) {
                    let from = pieces[i].start, to = pieces[i + span.count - 1].end
                    out.append(Token(item: .time(span.said), start: from, end: to))
                    out.append(Token(item: .minutes(span.minutes), start: from, end: to, doubt: span.doubt))
                    i += span.count
                    continue
                }
                // "Bp one thirty five over eighty eight".
                if pressure, let hundred = number(i), hundred == 1 || hundred == 2, !pieces[i].key.isEmpty, let rest = number(i + 1), (10..<100).contains(rest), tag(i + 2) == .over || mark(i + 2) == "/",
                   let low = number(i + 3), low < hundred * 100 + rest { add(.pair(hundred * 100 + rest, low), 4); continue }
                // "13/8" beside a blood pressure is not the 13th of August.
                if pressure, let high = number(i), mark(i + 1) == "/", let low = number(i + 2), high > low, mark(i + 3) != "/" { add(.pair(high, low), 3); continue }
                if let (days, count) = date(from: i) {
                    if let days { var said = Said(); said.daysAgo = days; add(.time(said), count) } else { add(.stop, count) }
                    continue
                }
                // zh: "65点5公斤" is a decimal, not five past.
                if chinese, let value = number(i), tag(i + 1) == .oclock, let digit = number(i + 2), digit < 10, let unit = tag(i + 3), isUnit(unit), unit != .minute {
                    add(.quantity(value + digit / 10, unit), 4); continue
                }
                // "凌晨一點半": the phrase for "a little" in front of a half is one o'clock.
                if chinese, ["一点", "一點"].contains(written(i)) {
                    var said = Said(); said.hour = 1; said.open = true
                    if isHalf(i + 1) || tag(i + 1) == .halfOf { said.minute = 30; add(.time(said), 2); continue }
                    if let part = tag(i - 1), [.morning, .noon, .afternoon, .atNight].contains(part) { add(.time(said), 1); continue }
                }
                // Names with a number in them.
                if ["licor", "cuarenta"].contains(written(i)), number(i + 1) == 43 { add(.head(.spirit), 2); continue }
                if number(i) == 1664, SpokenText.code(language) == "fr", !isUnit(tag(i + 1)) { add(.head(.beer), 1); continue }
                switch pieces[i].kind {
                case .mark(let mark):
                    switch mark {
                    case ",", "?": add(.comma, 1)
                    case "+": add(.and, 1)
                    default: add(.filler, 1)
                    }
                case .half:
                    if let half = halfBefore(i) { add(.time(half), 2); continue }
                    var next = i + 1
                    if number(next, weak: true) == 1 { next += 1 }
                    if let unit = tag(next), isUnit(unit) { measure(0.5, unit, next + 1 - i) } else { add(.filler, 1) }
                case .word:
                    // "Zweimal zehn Minuten".
                    if let often = ["zweimal": 2.0, "dreimal": 3, "viermal": 4][written(i)], let each = number(i + 1), tag(i + 2) == .minute { add(.minutes(often * each), 3, doubt: true); continue }
                    add(.unknown, 1)
                case .number(let value, let weak, _):
                    // "一个半小时": the measure word stands between the one and the half.
                    if chinese, i + 2 < pieces.count, ["个", "個"].contains(written(i + 1)), tag(i + 2) == .halfHour { add(.minutes(value * 60 + 30), 3); continue }
                    // "7 of the planned 10 km", "40 minutes of the 60 I wanted": the first was done.
                    if tag(i + 1) == .outOfPlan, let plan = number(i + 2), plan > value, let unit = tag(i + 3), isUnit(unit) {
                        measure(value, unit, 4); out[out.count - 1].doubt = true; continue
                    }
                    if let unit = tag(i + 1), isUnit(unit), tag(i + 2) == .outOfPlan, let plan = number(i + 3), plan > value {
                        measure(value, unit, tag(i + 4) == unit ? 5 : 4); out[out.count - 1].doubt = true; continue
                    }
                    if let lasted = lasted(from: i) { add(.minutes(lasted.minutes), lasted.count, doubt: lasted.doubt); continue }
                    if let spaced = spaced(from: i), let unit = tag(i + 2) {
                        // Steps are counted, not measured: the word stays for itself.
                        add(.quantity(spaced.value, isUnit(unit) ? unit : nil), isUnit(unit) ? 3 : 2, doubt: spaced.doubt); continue
                    }
                    // "72 chili e 3" is 72.3.
                    if ["it", "es", "pt"].contains(SpokenText.code(language)), tag(i + 1) == .kilogram, value >= 30, value == value.rounded(), tag(i + 2) == .and, let tenth = number(i + 3), (1...9).contains(tenth), tenth == tenth.rounded(),
                       i + 4 >= pieces.count || mark(i + 4) == "," { add(.quantity(value + tenth / 10, .kilogram), 4, doubt: true); continue }
                    if let count = range(from: i) {
                        if let unit = tag(i + count), isUnit(unit) {
                            switch unit {
                            case .minute: add(.minutes(value), count + 1, doubt: true)
                            case .hour, .halfHour, .day: add(.unknown, count + 1)
                            default: add(.quantity(value, unit), count + 1, doubt: true)
                            }
                        } else { add(.quantity(value, nil), count, doubt: true) }
                        continue
                    }
                    if let (said, used) = clock(from: i, sure: false) { add(.time(said), used); continue }
                    if mark(i + 1) == "/", let other = number(i + 2) { add(.pair(value, other), 3); continue }
                    if tag(i + 1) == .over || tag(i + 1) == .outOf, let other = number(i + 2), !isUnit(tag(i + 3)) || chinese, [5, 10, 100].contains(other) || (value >= 60 && other >= 30) {
                        add(.pair(value, other), chinese && tag(i + 3) == .minute ? 4 : 3); continue
                    }
                    if chinese, tag(i + 1) == .minute, tag(i + 2) == .outOf, let other = number(i + 3) { add(.pair(value, other), tag(i + 4) == .minute ? 5 : 4); continue }
                    if chinese, tag(i + 1) == .over, let other = number(i + 2), value >= 60 { add(.pair(value, other), 3); continue }
                    if mark(i + 1) == "%" { add(.quantity(value, .percent), 2); continue }
                    if mark(i + 1) == "x", times(i).map({ number(i + $0) == nil || tag(i + $0 + 1) != .minute }) ?? true { add(.quantity(value, .piece), 2); continue }
                    // "Soixante-quinze kilos deux" is 75.2.
                    if SpokenText.code(language) == "fr", tag(i + 1) == .kilogram, value >= 30, value == value.rounded(), let tenth = number(i + 2), (1...9).contains(tenth), tenth == tenth.rounded(),
                       i + 3 >= pieces.count || mark(i + 3) == "," { add(.quantity(value + tenth / 10, .kilogram), 3, doubt: true); continue }
                    if let unit = tag(i + 1), isUnit(unit) { measure(measured(value, at: i, unit), unit, 2); continue }
                    if value == 0 { add(.no, 1); continue }
                    if chinese, tag(i + 1) == .outOfFirst, let other = number(i + 2) { add(.pair(other, value), tag(i + 3) == .minute ? 4 : 3); continue }
                    // A 斤 is half a kilogram on the mainland and 600 g or more elsewhere; only the first is certain.
                    if chinese, i + 1 < pieces.count, written(i + 1) == "斤" {
                        if Self.simplified(language) { add(.quantity(value / 2, .kilogram), 2) } else { add(.unknown, 2) }
                        continue
                    }
                    if tag(i + 1) == .deka { add(.quantity(value * 10, .gram), 2); continue }
                    // "三两米饭": 50 g each on the mainland.
                    if chinese, Self.simplified(language), i + 2 < pieces.count, written(i + 1) == "两", number(i + 2) == nil, !isUnit(tag(i + 2)) { add(.quantity(value * 50, .gram), 2); continue }
                    if tag(i + 1) == .hecto { add(.quantity(value * 100, .gram), 2); continue }
                    // "Zweimal zehn Minuten", "deux fois dix minutes".
                    if (2...10).contains(value), let used = times(i), let each = number(i + used), tag(i + used + 1) == .minute { add(.minutes(value * each), used + 2, doubt: true); continue }
                    if weak { add(.filler, 1) } else { add(.quantity(value, nil), 1) }
                case .tag(let word):
                    switch word {
                    case .at where number(i + 1) != nil && (tag(i + 2) == .outOf || mark(i + 2) == "/" || (tag(i + 2) == .over && [5, 10].contains(number(i + 3) ?? 0))) && number(i + 3) != nil: add(.filler, 1)
                    case .at:
                        if date(from: i + 1) != nil || lastsAbout(i) { add(.filler, 1) }
                        else if isHalf(i + 1) == false, let (said, used) = clock(from: i + 1, sure: true) { add(.time(said), used + 1) }
                        else if tag(i + 1) == .quarterPast || tag(i + 1) == .quarterTo || tag(i + 1) == .halfPast || tag(i + 1) == .halfTo { add(.filler, 1) }
                        else { add(.filler, 1) }
                    case .halfTo:
                        if let hour = number(i + 1, weak: true), (1...12).contains(hour) {
                            var said = Said(); said.hour = Int(hour) - 1; said.minute = 30; said.open = true
                            if said.hour == 0 { said.hour = 12 }
                            add(.time(said), 2)
                        } else if tag(i + 1) == .hour { add(.minutes(30), 2) } else { add(.filler, 1) }
                    case .halfPast, .quarterPast, .quarterTo:
                        if let hour = number(i + 1, weak: true), (1...24).contains(hour) {
                            var said = Said(); said.hour = Int(hour); said.open = hour < 12
                            said.minute = word == .halfPast ? 30 : 15
                            if word == .quarterTo { said.hour = Int(hour) - 1; said.minute = 45 }
                            var used = 2
                            if tag(i + 2) == .pm, hour < 12 { said.hour = (said.hour ?? 0) + 12; said.open = false; used = 3 }
                            if tag(i + 2) == .am { said.open = false; used = 3 }
                            add(.time(said), used)
                        } else { add(.filler, 1) }
                    case .clock(let value):
                        var said = Said(); said.hour = Int(value); said.minute = Int((value - value.rounded(.down)) * 60); said.open = value < 12
                        if said.hour == 0 { said.hour = 12 }
                        add(.time(said), 1)
                    case .ago:
                        // "vor zwei Stunden", "hace dos horas": in front of what it counts.
                        if let (minutes, used) = span(from: i + 1) {
                            var said = Said(); if minutes >= 1440 { said.daysAgo = Int(minutes / 1440) } else { said.minutesAgo = minutes }
                            add(.time(said), used + 1)
                        } else { add(.filler, 1) }
                    case .halfHour: measure(1, .halfHour, 1)
                    case .quarterHour(let minutes): add(.minutes(minutes), 1)
                    case .few: add(.few, 1)
                    // "litro y medio": one is not said, only the half.
                    case .litre where isHalf(i + 1), .kilogram where isHalf(i + 1): add(.quantity(1.5, word), 2)
                    // "Gestern morgen" is yesterday's morning; alone the word is tomorrow.
                    case .stop where ["morgen", "domani mattina"].contains(written(i)) && i > 0 && isDay(tag(i - 1)): time { $0.part = .morning }
                    case .aHour: measure(1, .hour, 1)
                    case .hour where number(i + 1) != nil && tag(i + 2) != .hour && !isUnit(tag(i + 2)) || (tag(i) == .hour && isHalf(i + 1)):
                        // "hour and a half" without its "an".
                        if isHalf(i + 1) { add(.minutes(90), 2) } else { add(.filler, 1) }
                    // Without articles a single litre or hour is just named: "litr wody", "час йоги".
                    case .litre where ["литр", "litr"].contains(written(i)): measure(1, .litre, 1)
                    case .hour where ["час", "часик", "часок", "godzina", "godzinę", "godzinka", "godzinkę"].contains(written(i)): add(.minutes(60), 1)
                    case .percent:
                        if let value = number(i + 1) { add(.quantity(value, .percent), 2) } else { add(.filler, 1) }
                    case .today: time { $0.daysAgo = 0 }
                    case .yesterday: time { $0.daysAgo = 1 }
                    case .beforeYesterday: time { $0.daysAgo = 2 }
                    case .lastNight: time { $0.daysAgo = 1; $0.part = .evening }
                    case .now: add(.now, 1)
                    case .weekday(let day): time { $0.weekday = day }
                    case .morning: time { $0.part = .morning; if ofToday(i) { $0.daysAgo = 0 } }
                    case .noon: time { $0.part = .noon; if ofToday(i) { $0.daysAgo = 0 } }
                    case .afternoon: time { $0.part = .afternoon; if ofToday(i) { $0.daysAgo = 0 } }
                    case .evening: time { $0.part = .evening }
                    case .atNight: time { $0.part = .night }
                    case .easy: add(.effort(.easy), 1)
                    case .moderate: add(.effort(.moderate), 1)
                    case .hard: add(.effort(.hard), 1)
                    case .large: add(.large, 1)
                    case .small: add(.small, 1)
                    case .double: add(.double, 1)
                    case .poor: add(.quality(1), 1)
                    case .okay: add(.quality(2), 1)
                    case .good: add(.quality(3), 1)
                    // "è" and "é" are "is", not "and"; "où" is "where", not "or".
                    case .and: add(["è", "é"].contains(written(i)) ? .filler : .and, 1)
                    case .or: add(written(i) == "où" ? .stop : .or, 1)
                    case .halfOf:
                        if let half = halfBefore(i) { add(.time(half), 2); continue }
                        var next = i + 1
                        if number(next, weak: true) == 1 { next += 1 }
                        if let unit = tag(next), isUnit(unit) { measure(0.5, unit, next + 1 - i) } else { add(.quantity(0.5, nil), 1) }
                    case .no: add(.no, 1)
                    case .with: add(.with, 1)
                    case .eat: add(.eat(strong: true), 1)
                    case .have: add(.eat(strong: false), 1)
                    case .edible: add(.edible, 1)
                    case .stop: add(.stop, 1)
                    case .month: add(.unknown, 1)
                    case .other: add(.other, 1)
                    case .me: add(.me, 1)
                    case .but: add(.but, 1)
                    case .result: add(.result, 1)
                    case .correct: add(.correct, 1)
                    case .compare: add(.compare, 1)
                    case .low: add(.low, 1)
                    case .high: add(.high, 1)
                    case .wentTo: add(.wentTo, 1)
                    case .weighAt:
                        guard let value = number(i + 1), (30...250).contains(value) || (pounds && (66...550).contains(value)), !isUnit(tag(i + 2)) || tag(i + 2) == .kilogram || tag(i + 2) == .pound else { add(.me, 1); continue }
                        // "I'm at 78" of what? With kilos there is no doubt.
                        add(.me, 1)
                        if isUnit(tag(i + 1)) { out.append(Token(item: .head(.weigh), start: pieces[i].start, end: pieces[i].start)) }
                    case .couple: if tag(i + 1) == .day || tag(i + 1) == .hour || tag(i + 1) == .minute { add(.few, 1) } else { add(.quantity(2, .piece), 1, doubt: true) }
                    case .unsure: add(.unsure, 1)
                    case .sugar:
                        if let value = number(i + 1) ?? (mark(i + 1) == nil ? number(i + 2) : nil), (1...600).contains(value), ![.gram, .kilogram, .piece, .milligram].contains(tag(i + 2)) { add(.head(.cannot("glucose")), 1) } else { add(.unknown, 1) }
                    case .insteadOf:
                        out.append(Token(item: .comma, start: pieces[i].start, end: pieces[i].start)); add(.stop, 1)
                    case .almost:
                        if number(i + 1, weak: true) != nil || isHalf(i + 1) || isUnit(tag(i + 1)) || tag(i + 1) == .halfHour || tag(i + 1) == .aHour || tag(i + 1) == .no || i == 0 && pieces.count == 1 || SpokenText.code(language) == "de" && !(tag(i + 1) == .stop) && i > 0 { add(.filler, 1) } else { add(.stop, 1) }
                    case .one:
                        if case .sport? = tag(i + 1) { add(.filler, 1) } else { add(.quantity(1, nil), 1) }
                    case .finished: add(out.contains { if case .head(.fastStart) = $0.item { return true } else { return false } } ? .head(.fastStop) : .filler, 1)
                    case .another:
                        var next = i + 1
                        while tag(next) == .filler { next += 1 }
                        if case .word? = pieces.indices.contains(next) ? pieces[next].kind : nil { add(.filler, 1); continue }
                        if let word = tag(next), ![.at, .and, .but, .morning, .noon, .afternoon, .evening, .atNight, .now, .today, .yesterday, .result].contains(word), !isClock(word) { add(.quantity(1, nil), 1); continue }
                        out.append(Token(item: .result, start: pieces[i].start, end: pieces[i].start)); add(.quantity(1, nil), 1)
                    case .outOfPlan: add(.filler, 1)
                    case .forgot: add(named ? .no : .unsure, 1)
                    case .deka: add(.unknown, 1)
                    case .volume(let ml): add(.quantity(ml, .ml), 1)
                    case .hecto:
                        if isHalf(i + 1) { add(.quantity(150, .gram), 2) } else { add(.quantity(100, .gram), 1) }
                    case .regionalQuarter(let minute):
                        if let hour = number(i + 1), (1...12).contains(hour), !isUnit(tag(i + 2)) {
                            var said = Said(); said.hour = hour == 1 ? 12 : Int(hour) - 1; said.minute = Int(minute); said.open = true
                            add(.time(said), 2)
                        } else { add(.unknown, 1) }
                    case .vessel, .bottle: add(.quantity(1, word), 1)
                    // French "pas" counts steps only behind a number.
                    case .cannot("steps") where SpokenText.code(language) == "fr" && number(i - 1) == nil: add(.no, 1)
                    case .filler, .over, .outOf, .oclock, .am, .pm: add(.filler, 1)
                    // "Минут пятнадцать": about fifteen.
                    case .minute where SpokenText.code(language) == "ru" && number(i - 1) == nil && number(i + 1) != nil && !isUnit(tag(i + 2)): add(.minutes(number(i + 1) ?? 0), 2, doubt: true)
                    case let unit where isUnit(unit): add(.filler, 1)
                    default: add(.head(word), 1)
                    }
                }
            }
            return settled(out, pressure: pressure)

            /// "This morning" names its day, also behind a stretch about Monday.
            func ofToday(_ index: Int) -> Bool {
                let said = SpokenText.fold(written(index))
                return ["this ", "today", "heute", "esta ", "este ", "hoy", "ce ", "cet ", "aujourd", "sta", "oggi", "hoje", "dzis", "сегодня", "今"].contains { said.hasPrefix($0) }
            }

            func isDay(_ word: QuickWord?) -> Bool {
                switch word { case .yesterday?, .beforeYesterday?, .weekday?, .today?: return true; default: return false }
            }

            /// "Walked around 2 hours": a duration, not two o'clock.
            func lastsAbout(_ index: Int) -> Bool {
                guard number(index + 1) != nil, tag(index + 2) == .hour, written(index + 2).count > 2 else { return false }
                switch SpokenText.code(language) {
                case "en", "de": return true
                case "pl": return ["około", "koło", "ok"].contains(written(index))
                // "Около 2 часов" is both; only an activity settles it.
                case "ru": return ["около", "примерно"].contains(written(index)) && pieces.contains {
                    if case .tag(let word) = $0.kind { switch word { case .sport, .slept: return true; default: return false } } else { return false }
                }
                default: return false
                }
            }

            func time(_ set: (inout Said) -> Void) { var said = Said(); set(&said); add(.time(said), 1) }

            /// Minutes said from an index on: "1 hour 20 minutes", "half an hour", "3 days".
            func span(from index: Int) -> (Double, Int)? {
                if tag(index) == .halfHour { return (30, 1) }
                var next = index, value: Double
                if isHalf(next) { value = 0.5; next += 1; if number(next, weak: true) == 1 { next += 1 } }
                else if let amount = number(next, weak: true) { value = amount; next += 1 }
                else { return nil }
                switch tag(next) {
                case .day?: return (value * 1440, next + 1 - index)
                case .minute?: return (value, next + 1 - index)
                case .halfHour?: return value == 1 ? (30, next + 1 - index) : nil
                case .hour?:
                    var minutes = value * 60
                    next += 1
                    var after = next
                    if tag(after) == .and { after += 1 }
                    if isHalf(after) { return (minutes + 30, after + 1 - index) }
                    // "una hora y cuarto", "an hour and a quarter".
                    if tag(next) == .quarterPast { return (minutes + 15, next + 1 - index) }
                    if case .quarterHour(let more)? = tag(after) { return (minutes + more, after + 1 - index) }
                    if let more = number(after), more < 60, more == more.rounded() {
                        if tag(after + 1) == .minute { minutes += more; next = after + 2 }
                        else if after == next, !isUnit(tag(after + 1)), mark(after + 1) != "/", more >= 5 { minutes += more; next = after + 1 }
                    }
                    return (minutes, next - index)
                default: return nil
                }
            }

            func measure(_ value: Double, _ unit: QuickWord, _ count: Int) {
                switch unit {
                case .minute, .hour, .day, .halfHour:
                    let start = unit == .halfHour && count == 1 ? i : i
                    guard let (minutes, used) = span(from: start) else {
                        add(unit == .halfHour ? .minutes(30) : .filler, count); return
                    }
                    if tag(i + used) == .ago {
                        var said = Said(); if minutes >= 1440 { said.daysAgo = Int(minutes / 1440) } else { said.minutesAgo = minutes }
                        add(.time(said), used + 1)
                    } else if unit == .day { add(.filler, used) } else { add(.minutes(minutes), used) }
                default: add(.quantity(value, unit), count)
                }
            }
        }

        private static let untilOnly: Set<String> = ["till", "until", "til", "bis", "jusqu", "hasta", "até", "до", "do", "到", "打到", "跑到", "做到", "游到", "练到", "練到", "骑到", "騎到"]
        private static let fromWords: Set<String> = ["from", "von", "de", "desde", "dalle", "das", "da", "od", "с", "со", "从", "從"]
        private static let untilWords: Set<String> = ["to", "till", "until", "til", "bis", "a", "à", "jusqu", "alle", "às", "do", "до", "到", "至", "hasta", "até"]
        private static let rangeWords: Set<String> = ["to", "bis", "a", "à", "do", "до", "到", "至", "hasta", "até"]
        private static let inWords: Set<String> = ["in", "en", "em", "w", "за"]
        private static let dateWords: Set<String> = ["on", "am", "vom", "el", "le", "il", "del", "du", "em", "dia", "día", "dnia", "от"]
        /// "Without", which is about what is not in a drink and never denies the drink in front of it.
        private static let withoutWords: Set<String> = ["without", "ohne", "sin", "sans", "senza", "sem", "bez", "без", "不加", "无", "無"]
        /// A pulse beside one of these is not the one at rest.
        private static let peakWords = ["max", "peak", "höchst", "maxim", "massim", "máx", "maks", "макс", "пик", "最高", "最大"]

        private static func simplified(_ language: String) -> Bool {
            let tag = language.lowercased()
            return !["hant", "tw", "hk", "mo"].contains { tag.contains($0) }
        }

        private func isUnit(_ word: QuickWord?) -> Bool {
            switch word {
            case .ml?, .cl?, .dl?, .litre?, .ounce?, .vessel?, .bottle?, .gram?, .kilogram?, .milligram?, .microgram?, .iu?, .pound?, .piece?, .minute?, .hour?,
                 .halfHour?, .day?, .km?, .mile?, .metre?, .cm?, .inch?, .percent?, .kcal?, .degree?, .bpm?: return true
            default: return false
            }
        }

        // MARK: - Food

        /// Turns the words behind "ate", behind an amount, or known as food into one thing to look up.
        private func foods(_ work: inout [Token], eating: inout Bool, continued: Bool) {
            var strong = false, hasHead = false
            for token in work {
                switch token.item {
                case .eat(let isStrong): strong = strong || isStrong
                case .head(let word): if !isMeal(word) { hasHead = true }
                default: break
                }
            }
            let mealHere = work.contains { if case .head(let word) = $0.item { return isMeal(word) } else { return false } }
            if strong || mealHere { eating = true } else if hasHead || !continued { eating = false }
            // Weighed or eaten meat, dairy or fish is food, not the journal's yes or no.
            let weighed = work.contains {
                if case .quantity(_, let unit) = $0.item { return [.gram, .kilogram, .ml].contains(unit ?? .stop) } else { return false }
            }
            for k in work.indices {
                if case .head(.journal(let id)) = work[k].item, strong || weighed, let behaviour = JournalBehaviourCatalog.behaviour(id),
                   behaviour.category == .food, !behaviour.captures.contains(.amount), !isMeal(.journal(id)) { work[k].item = .edible }
            }
            var out: [Token] = [], k = 0
            func isWord(_ index: Int) -> Bool {
                switch work[index].item { case .unknown, .edible: return true; default: return false }
            }
            while k < work.count {
                guard isWord(k) else { out.append(work[k]); k += 1; continue }
                var end = k, known = false, scan = k
                while scan < work.count {
                    if isWord(scan) { end = scan; if case .edible = work[scan].item { known = true } }
                    else {
                        switch work[scan].item { case .filler, .with, .large, .small, .quality, .effort, .few: break; default: scan = work.count; continue }
                    }
                    scan += 1
                }
                var amount = false
                if let last = out.last(where: { if case .filler = $0.item { return false } else { return true } }), case .quantity(_, let unit) = last.item {
                    switch unit { case .gram?, .kilogram?, .ml?, .cl?, .dl?, .litre?, .ounce?, .piece?, .vessel?, .bottle?, .kcal?: amount = true; default: break }
                }
                let isFood = known || amount || eating
                if isFood {
                    // "Coffee with milk": what goes into a drink is not a meal of its own.
                    let into = out.last.map { if case .with = $0.item { return true } else { return false } } ?? false
                    if into, hasHead, !amount { out += work[k...end]; k = end + 1; continue }
                    out.append(Token(item: .head(.food), start: work[k].start, end: work[end].end))
                } else { out += work[k...end] }
                k = end + 1
            }
            work = out
        }

        private func isMeal(_ word: QuickWord) -> Bool {
            [.journal("breakfast"), .journal("lunch"), .journal("dinner")].contains(word)
        }

        private func isCaffeine(_ word: QuickWord) -> Bool {
            switch word { case .caffeine, .caffeineLoosely: return true; default: return false }
        }

        // MARK: - One stretch

        /// - Returns: whether sleep was named, so that a quality said behind the next comma still belongs to it.
        private func read(_ work: inout [Token], heads all: [Int], into found: inout [Entry], unclear: inout Bool, deniedBehind: inout Bool,
                          text slice: (Int, Int) -> String) -> Bool {
            var heads = all
            func word(_ index: Int) -> QuickWord { if case .head(let word) = work[index].item { return word } else { return .stop } }
            func drop(_ remove: (QuickWord) -> Bool) {
                for index in heads where remove(word(index)) { work[index].used = true }
                heads.removeAll { remove(word($0)) }
            }
            // One thing named twice, or named by where and when it happened.
            if heads.count > 1 {
                let words = heads.map(word)
                let sports = words.filter { if case .sport = $0 { return true } else { return false } }
                if sports.contains(where: { $0 != .sport("Strength") }) { drop { $0 == .sport("Strength") } }
                if !sports.isEmpty { drop { $0 == .journal("outdoors") || $0 == .journal("strength_training") || $0 == .journal("zone2") } }
                // "Wine with dinner", "lunch: rice and chicken": the meal says when, or is what follows.
                if words.contains(where: { [.food, .water, .beer, .beerLarge, .beerSmall, .wine, .spirit, .alcohol].contains($0) || isCaffeine($0) }) { drop(isMeal) }
                for index in heads.dropFirst() where isMeal(word(index)) {
                    if case .with? = work[..<index].last?.item { work[index].used = true }
                }
                heads.removeAll { work[$0].used }
                if words.contains(.cannot("steps")) { drop { $0 == .sport("Walking") || $0 == .sport("Running") } }
                if words.contains(.journal("pain")) { drop { if case .site = $0 { return true } else { return false } } }
                if words.contains(where: { if case .site = $0 { return true } else { return $0 == .bodyFat } }) { drop { $0 == .weigh && !work.contains { if case .quantity(_, .kilogram?) = $0.item { return true } else { return false } } } }
                // "Flu jab" in any language is the jab, not the flu.
                if words.contains(.journal("vaccination")) { drop { $0 == .journal("sick") } }
                if words.contains(.bloodPressure) { drop { $0 == .scale("tension") } }
                if words.contains(where: { if case .night = $0 { return true } else { return false } }) { drop { $0 == .slept } }
                var seen: [QuickWord] = []
                for index in heads {
                    let one = word(index)
                    if one != .food, seen.contains(one) { work[index].used = true } else { seen.append(one) }
                }
                heads.removeAll { work[$0].used }
            }

            // A pulse while running, or the highest one, is not the pulse at rest.
            if all.contains(where: { word($0) == .pulse }) {
                let moving = all.contains { if case .sport = word($0) { return true } else { return false } }
                let peak = work.contains { token in
                    guard case .unknown = token.item else { return false }
                    let said = slice(token.start, token.end).lowercased()
                    return Self.peakWords.contains { said.hasPrefix($0) }
                }
                if moving || peak { unclear = true; return false }
            }

            // Who gets which number.
            let measures = work.indices.filter { isMeasure(work[$0].item) }
            let prefixed = (measures.first ?? .max) < (heads.first ?? 0)
            // "No coffee just two beers": what was not had takes no number that follows it.
            func isDenied(_ head: Int) -> Bool {
                let from = (heads.last { $0 < head }).map { $0 + 1 } ?? 0
                guard let no = (from..<head).last(where: { isNo(work[$0].item) }) else { return false }
                return !work[no..<head].contains { isMeasure($0.item) }
            }
            var given: [Int: [Int]] = [:]
            for index in measures {
                // "Beer with 2 friends", "coffee with 2 sugars": what stands behind "with" does not count the drink.
                let before = heads.last { head in head < index && !isDenied(head) && !(isDrink(word(head)) && work[head..<index].contains { if case .with = $0.item { return true } else { return false } }) }
                let after = heads.first { $0 > index }
                let order = (prefixed ? [after, before] : [before, after]).compactMap { $0 }
                let owner = order.first { head in
                    accepts(word(head), work[index].item) && !(given[head] ?? []).contains { sameKind(work[$0].item, work[index].item) }
                }
                if let owner { given[owner, default: []].append(index); work[index].used = true }
            }
            // "Kaffee nicht getrunken": a denial behind the last thing.
            var deniesLast = false
            if let last = heads.last, let no = work.indices.last(where: { $0 > last && isNo(work[$0].item) }),
               !Self.withoutWords.contains(slice(work[no].start, work[no].end).lowercased().split(separator: " ").first.map(String.init) ?? "") {
                // "Not much", "not any more", "not good": the denial is about a word of its own.
                let behind = work[(no + 1)...].first { token in switch token.item { case .filler, .time, .eat, .with: return false; default: return true } }
                if behind == nil { deniesLast = true; deniedBehind = true; work[no].used = true } else { unclear = true; return false }
            }
            var slept = false, wasDenied = false
            for (order, index) in heads.enumerated() {
                let near = (order == 0 ? 0 : heads[order - 1] + 1)..<index
                var denied = deniesLast && order == heads.count - 1, doubt = false
                if let no = near.last(where: { isNo(work[$0].item) }) {
                    denied = true
                    for token in work[no..<index] {
                        switch token.item {
                        // "Nicht viel Kaffee" is some coffee.
                        case .few, .large: unclear = true; return false
                        // "No more than 2 beers": not none.
                        case .quantity(let value, _) where value != 1: denied = false; doubt = true
                        case .unknown: doubt = true
                        default: break
                        }
                    }
                    if order > 0, no > near.lowerBound { doubt = true }
                } else if !denied, wasDenied, !work[near].contains(where: { isMeasure($0.item) }) { doubt = true }
                wasDenied = denied
                let next = order + 1 < heads.count ? heads[order + 1] : work.count
                let items = (given[index] ?? []).map { work[$0].item }
                let start = min(index, given[index]?.min() ?? index), end = max(index, given[index]?.max() ?? index)
                let around = (order == 0 ? 0 : heads[order - 1] + 1)..<next
                if case .night = word(index) { slept = true }
                if word(index) == .slept {
                    slept = true
                    if case .quality(let quality)? = work[around].first(where: { if case .quality = $0.item { return true } else { return false } })?.item {
                        for k in around { if case .quality = work[k].item { work[k].used = true } }
                        if !denied { found.append(entry(.nightFeel, amount: Double(quality), text: slice(work[start].start, work[around.upperBound - 1].end))) }
                        if items.isEmpty { work[index].used = true; continue }
                    }
                }
                let sizes = around.filter { switch work[$0].item { case .large, .small, .double, .few: return true; default: return false } }
                let words = slice(work[start].start, work[end].end)
                guard var entry = entry(for: word(index), items: items, sizes: sizes.map { work[$0].item }, denied: denied,
                                        name: slice(work[index].start, work[index].end), text: words) else {
                    // A number that makes no sense goes back together with its word.
                    for k in given[index] ?? [] { work[k].used = false }
                    continue
                }
                work[index].used = true
                for k in near where isNo(work[k].item) { work[k].used = true }
                // Two numbers for one value, or one that could be read twice.
                let bare = items.filter { if case .quantity(_, nil) = $0 { return true } else { return false } }.count
                if doubt || work[index].doubt || (bare > 1 && word(index) != .bloodPressure) || (given[index] ?? []).contains(where: { work[$0].doubt }) { entry.certainty = .likely }
                found.append(entry)
            }
            // A size, a mood word or "easy" next to something understood says nothing that is missing.
            for k in work.indices {
                switch work[k].item { case .large, .small, .double, .few, .quality, .effort: if !found.isEmpty { work[k].used = true }; default: break }
            }
            return slept
        }

        func isDrink(_ word: QuickWord) -> Bool {
            switch word { case .water, .caffeine, .caffeineLoosely, .beer, .beerLarge, .beerSmall, .wine, .spirit, .alcohol: return true; default: return false }
        }

        func accepts(_ word: QuickWord, _ item: Item) -> Bool {
            let unit: QuickWord?, value: Double
            switch item {
            case .quantity(let amount, let said): (value, unit) = (amount, said)
            case .pair:
                switch word { case .bloodPressure, .scale: return true; default: return false }
            case .minutes:
                switch word {
                case .sport, .slept: return true
                case .cannot: return true
                case .journal(let id): return JournalBehaviourCatalog.behaviour(id)?.captures.contains(.duration) ?? false
                default: return false
                }
            case .effort: if case .sport = word { return true } else { return false }
            default: return false
            }
            let isVolume = [.ml, .cl, .dl, .litre, .ounce].contains(unit ?? .stop)
            let isCount = unit == nil || unit == .piece || unit == .vessel || unit == .bottle
            switch word {
            case .water: return isVolume || isCount
            case .caffeine, .caffeineLoosely: return isVolume || isCount || unit == .milligram
            case .beer, .beerLarge, .beerSmall, .wine, .spirit, .alcohol: return isVolume || isCount || unit == .percent
            case .food: return isVolume || isCount || [.gram, .kilogram, .kcal].contains(unit ?? .stop)
            case .journal(let id):
                if isMeal(word) { return unit == .kcal }
                guard let behaviour = JournalBehaviourCatalog.behaviour(id) else { return false }
                if behaviour.category == .supplements || behaviour.category == .medication {
                    return isCount || [.gram, .milligram, .microgram, .iu].contains(unit ?? .stop)
                }
                if behaviour.captures.contains(.amount) { return isCount || [.gram, .milligram].contains(unit ?? .stop) }
                return id == "nicotine" && isCount
            case .scale: return unit == nil
            case .weigh: return unit == .kilogram || unit == .pound || unit == nil
            case .site: return unit == .cm || unit == .inch || unit == nil
            case .bodyFat: return unit == .percent || unit == nil
            case .bloodPressure: return unit == nil
            case .pulse: return unit == nil || unit == .bpm
            case .sport: return unit == .km || unit == .mile || (unit == .metre && value >= 50)
            case .burned: return unit == .kcal
            case .cannot: return true
            default: return false
            }
        }

        private func sameKind(_ a: Item, _ b: Item) -> Bool {
            switch (a, b) {
            case (.minutes, .minutes), (.effort, .effort), (.pair, .pair): return true
            case (.quantity(_, let x), .quantity(_, let y)):
                if x == nil && y == nil { return false }
                let counts: [QuickWord?] = [nil, .piece, .vessel, .bottle]
                return counts.contains(x) == counts.contains(y) && (x == .kcal) == (y == .kcal)
            default: return false
            }
        }

        private func entry(_ kind: Kind, id: String? = nil, name: String? = nil, amount: Double? = nil, unit: String? = nil, second: Double? = nil,
                           count: Double? = nil, answer: Bool? = nil, likely: Bool = false, missing: [Field] = [], text: String) -> Entry {
            Entry(kind: kind, id: id, name: name, amount: amount, unit: unit, second: second, count: count, answer: answer,
                  when: clock.when(Said())!.when, certainty: likely ? .likely : .clear, missing: missing, text: text)
        }

        /// The entry for one thing with its numbers, or nil when they make no sense for it.
        private func entry(for word: QuickWord, items: [Item], sizes: [Item], denied: Bool, name: String, text: String) -> Entry? {
            var volume: Double?, count: Double?, bottle = false, bare: [Double] = [], mass: (Double, QuickWord)?, minutes: Double?, pair: (Double, Double)?
            var kcal: Double?, length: Double?, percent: Double?, effort: Effort?
            for item in items {
                switch item {
                case .quantity(let value, let unit):
                    switch unit {
                    case nil: bare.append(value)
                    case .ml?: volume = value
                    case .cl?: volume = value * 10
                    case .dl?: volume = value * 100
                    case .litre?: volume = value * 1000
                    case .ounce?: if word == .food { mass = (value * 28.349523125, .gram) } else { volume = value * 29.5735295625 }
                    case .piece?, .vessel?: count = value * (count ?? 1)
                    case .bottle?: count = value; bottle = true
                    case .gram?, .kilogram?, .milligram?, .microgram?, .iu?, .pound?: mass = unit.map { (value, $0) }
                    case .kcal?: kcal = value
                    case .km?: length = value
                    case .mile?: length = value * 1.609344
                    case .metre?: length = value / 1000
                    case .cm?: length = value
                    case .inch?: length = value * 2.54
                    case .percent?: percent = value
                    case .bpm?: bare.append(value)
                    default: break
                    }
                case .minutes(let value): minutes = value
                case .pair(let a, let b): pair = (a, b)
                case .effort(let value): effort = value
                default: break
                }
            }
            var large = false, small = false, double = false, few = false
            for size in sizes { switch size { case .large: large = true; case .small: small = true; case .double: double = true; case .few: few = true; default: break } }

            if denied {
                switch word {
                case .caffeine, .caffeineLoosely: return entry(.journal, id: "caffeine", answer: false, likely: word != .caffeine("coffee_cup"), text: text)
                case .beer, .beerLarge, .beerSmall, .wine, .spirit: return entry(.journal, id: "alcohol", answer: false, likely: true, text: text)
                case .alcohol: return entry(.journal, id: "alcohol", answer: false, text: text)
                case .journal(let id): return entry(.journal, id: id, answer: false, text: text)
                default: return nil
                }
            }
            // "Wein 0,2" and "выпил 0,5 воды" are litres nobody named, not a fifth of a glass.
            var litres = false
            if isDrink(word), volume == nil, count == nil, bare.count == 1, bare[0] > 0, bare[0] < 3, word == .water ? bare[0] != bare[0].rounded() : (bare[0] * 2) != (bare[0] * 2).rounded() {
                volume = bare[0] * 1000; bare = []; litres = true
            }
            func howMany() -> Double? { count ?? bare.first }
            // "A few coffees" is not one coffee: the number is asked for.
            let uncounted = few && howMany() == nil && volume == nil && mass == nil

            switch word {
            case .water:
                if volume == nil, count == nil, let value = bare.first, value >= 100 {
                    return entry(.water, amount: value, unit: "ml", likely: true, text: text)
                }
                if let volume {
                    let all = volume * (howMany() ?? 1)
                    guard (20...10_000).contains(all) else { return nil }
                    return entry(.water, amount: all, unit: "ml", likely: litres, text: text)
                }
                return entry(.water, count: howMany(), missing: [.amount], text: text)

            case .caffeine(let preset), .caffeineLoosely(let preset):
                if let (value, unit) = mass, unit == .milligram {
                    return (1...1000).contains(value) ? entry(.journal, id: "caffeine", amount: value, unit: "mg", text: text) : nil
                }
                if uncounted { return entry(.caffeine, id: preset, likely: word != .caffeine(preset), missing: [.amount], text: text) }
                let many = (howMany() ?? 1) * (double ? 2 : 1)
                guard many > 0, many <= 20 else { return nil }
                return entry(.caffeine, id: preset, count: many, likely: word != .caffeine(preset) || volume != nil || double, text: text)

            case .beer, .beerLarge, .beerSmall, .wine, .spirit, .alcohol:
                var id: String?, many = howMany() ?? 1
                switch word {
                case .beerLarge: id = "beer_large"
                case .beerSmall: id = "beer_small"
                case .beer: id = large ? "beer_large" : small ? "beer_small" : volume.map { $0 >= 400 ? "beer_large" : "beer_small" }
                case .wine: id = bottle || (volume ?? 0) > 300 ? nil : "wine_glass"
                case .spirit: id = bottle || (volume ?? 0) > 100 ? nil : "spirit_shot"; if double { many *= 2 }
                default: break
                }
                guard many > 0, many <= 30, (volume ?? 20) >= 20 else { return nil }
                var out = entry(.alcohol, id: id, name: name, count: uncounted ? nil : many, likely: litres || many != many.rounded(),
                                missing: (id == nil ? [.size] : []) + (uncounted ? [.amount] : []), text: text)
                if let volume { out.amount = volume; out.unit = "ml" }
                return out

            case .food:
                var out = entry(.food, name: name, count: howMany(), text: text)
                if let (value, unit) = mass { out.amount = unit == .kilogram ? value * 1000 : value; out.unit = "g" }
                else if let volume { out.amount = volume; out.unit = "ml" }
                else if out.count == nil && kcal == nil { out.missing = [.amount] }
                out.kcal = kcal
                // Eighty kilos are not a meal.
                if let amount = out.amount, !(0.1...5000).contains(amount) { return nil }
                return out

            case .journal("caffeine"):
                guard let (value, unit) = mass, unit == .milligram else { return entry(.journal, id: "caffeine", missing: [.amount], text: text) }
                return entry(.journal, id: "caffeine", amount: value, unit: "mg", text: text)

            case .journal(let id):
                guard let behaviour = JournalBehaviourCatalog.behaviour(id) else { return nil }
                if isMeal(word), let kcal {
                    var out = entry(.food, name: name, text: text); out.kcal = kcal
                    return out
                }
                if behaviour.captures.contains(.duration) {
                    return entry(.journal, id: id, amount: minutes, unit: minutes == nil ? nil : "min", answer: true, missing: minutes == nil ? [.minutes] : [], text: text)
                }
                guard let unit = behaviour.unit, behaviour.captures.contains(.amount) else {
                    return entry(.journal, id: id, count: howMany(), answer: true, text: text)
                }
                if let mass {
                    guard mass.0 > 0 else { return nil }
                    guard let amount = Self.convert(mass.0, mass.1, to: unit, id: id) else {
                        return entry(.journal, id: id, answer: true, missing: [.amount], text: text)
                    }
                    return entry(.journal, id: id, amount: amount * (howMany() ?? 1), unit: unit.rawValue, answer: true, text: text)
                }
                // "Ibuprofen 400": a number that can only be the strength.
                if count == nil, let value = bare.first, unit == .mg && value >= 50 || unit == .iu && value >= 400 {
                    return entry(.journal, id: id, amount: value, unit: unit.rawValue, answer: true, likely: true, text: text)
                }
                return entry(.journal, id: id, count: howMany(), answer: true, missing: [.amount], text: text)

            case .scale(let id):
                if id == "tension", let pair, pair.0 >= 70, pair.0 > pair.1 { return self.entry(for: .bloodPressure, items: items, sizes: [], denied: false, name: name, text: text) }
                if let pair, pair.1 == 5, (1...5).contains(pair.0), pair.0 == pair.0.rounded() { return entry(.journal, id: id, amount: pair.0, unit: "scale", text: text) }
                if pair == nil, let value = bare.first, (1...5).contains(value), value == value.rounded() { return entry(.journal, id: id, amount: value, unit: "scale", text: text) }
                return entry(.cannotLog, id: id, name: name, missing: [.amount], text: text)

            case .night(let quality): return entry(.nightFeel, amount: Double(quality), text: text)
            case .slept: return entry(.cannotLog, id: "sleep_duration", name: name, amount: minutes, unit: minutes == nil ? nil : "min", text: text)

            case .weigh:
                guard let value = mass?.0 ?? bare.first else { return entry(.weight, missing: [.amount], text: text) }
                let unit = mass?.1 ?? (pounds ? .pound : .kilogram)
                let kg = unit == .pound ? value * 0.45359237 : value
                guard (20...400).contains(kg) else { return nil }
                return weight(value, unit, text: text)

            case .site(let key):
                guard let value = length ?? bare.first.map({ pounds ? $0 * 2.54 : $0 }), (15...250).contains(value) else { return nil }
                return entry(.bodyMeasure, id: key, amount: value, unit: "cm", likely: length == nil, text: text)
            case .bodyFat:
                guard let value = percent ?? bare.first, (2...75).contains(value) else { return nil }
                return entry(.bodyMeasure, id: "body_fat", amount: value, unit: "%", text: text)
            case .bloodPressure:
                guard let (high, low) = pair ?? (bare.count == 2 ? (bare[0], bare[1]) : nil), (60...280).contains(high), (30...180).contains(low), high > low else { return nil }
                return entry(.bloodPressure, amount: high, unit: "mmHg", second: low, text: text)
            case .pulse:
                // Above this it is hardly the pulse at rest, the only one kept.
                guard let value = bare.first, (25...120).contains(value) else { return nil }
                // "Resting pulse 58" says it; "pulse 58" may be any other.
                let atRest = ["rest", "ruhe", "repos", "riposo", "repouso", "spoczyn", "поко", "静息", "靜息", "安静", "安靜", "休息"].contains { name.lowercased().contains($0) }
                return entry(.pulse, id: "resting_pulse", amount: value, unit: "bpm", likely: !atRest, text: text)

            case .sport(let id):
                var out = entry(.workout, id: id, name: name, missing: minutes == nil ? [.minutes] : [], text: text)
                out.minutes = minutes; out.km = length; out.effort = effort
                if let minutes, !(1...1440).contains(minutes) { return nil }
                if let length, !(0.05...400).contains(length) { return nil }
                // Five hours, a hundred kilometres on foot or a speed nobody has: possible, but asked.
                let speed = length.flatMap { km in minutes.map { km / $0 * 60 } } ?? 0
                if (minutes ?? 0) > 300 || (id != "Cycling" && (length ?? 0) > 100) || speed > (["Running", "Walking", "Hiking"].contains(id) ? 25 : 80) { out.certainty = .likely }
                return out
            case .fastStart: return entry(.fastStart, text: text)
            case .fastStop: return entry(.fastStop, text: text)
            case .periodStart: return entry(.cycleStart, text: text)
            case .burned: return kcal == nil ? nil : entry(.cannotLog, id: "calories_burned", name: name, amount: kcal, unit: "kcal", text: text)
            case .cannot(let id): return entry(.cannotLog, id: id, name: name, amount: bare.first ?? mass?.0 ?? volume, text: text)
            default: return nil
            }
        }

        /// Always in kilograms, as it is stored; what was said in pounds stays beside it.
        private func weight(_ value: Double, _ unit: QuickWord, likely: Bool = false, text: String) -> Entry {
            var out = entry(.weight, amount: unit == .pound ? value * 0.45359237 : value, unit: "kg", likely: likely, text: text)
            if unit == .pound { out.saidAmount = value; out.saidUnit = "lb" }
            return out
        }

        /// Only conversions that are certain: grams among each other, and vitamin D, where 1 µg is 40 IU by definition.
        static func convert(_ value: Double, _ unit: QuickWord, to target: JournalUnit, id: String) -> Double? {
            let milligrams: Double
            switch unit {
            case .gram: milligrams = value * 1000
            case .milligram: milligrams = value
            case .microgram: milligrams = value / 1000
            case .iu: return target == .iu ? value : nil
            default: return nil
            }
            switch target {
            case .mg: return milligrams
            case .g: return milligrams / 1000
            case .iu: return id == "vitamin_d" ? milligrams * 1000 * 40 : nil
            default: return nil
            }
        }

        // MARK: - Stretches without a thing in them

        /// "81.4 kg" and "120/80" name themselves.
        private func headless(_ left: [Token], time: Said, text: String) -> Entry? {
            guard left.count == 1, let when = resolve(time) else { return nil }
            var out: Entry?
            switch left[0].item {
            case .quantity(let value, let unit) where unit == .kilogram || unit == .pound:
                let kg = unit == .pound ? value * 0.45359237 : value
                if (35...250).contains(kg) { out = weight(value, unit ?? .kilogram, likely: true, text: text) }
            case .pair(let high, let low) where (80...220).contains(high) && (40...130).contains(low) && high - low >= 15:
                out = entry(.bloodPressure, amount: high, unit: "mmHg", second: low, likely: true, text: text)
            default: break
            }
            out?.when = when.when
            return out
        }

        private static let millilitres: [QuickWord: Double] = [.ml: 1, .cl: 10, .dl: 100, .litre: 1000]

        /// "Bike, 30 minutes, easy": measures behind the comma complete the last entry where it lacks them.
        private func complete(_ entries: inout [Entry], with left: [Token]) -> Bool {
            guard let last = entries.indices.last, left.allSatisfy({ isMeasure($0.item) }) else { return false }
            var entry = entries[last]
            for token in left {
                switch token.item {
                case .minutes(let value):
                    if entry.kind == .workout, entry.minutes == nil { entry.minutes = value }
                    else if entry.kind == .journal, entry.missing == [.minutes] { entry.amount = value; entry.unit = "min" }
                    else { return false }
                    entry.missing.removeAll { $0 == .minutes }
                case .effort(let effort): guard entry.kind == .workout, entry.effort == nil else { return false }; entry.effort = effort
                case .quantity(let value, let unit):
                    // "A beer, half a litre".
                    if entry.kind == .alcohol, entry.missing == [.size], entry.id == nil, let ml = Self.millilitres[unit ?? .stop].map({ $0 * value }), (200...1000).contains(ml) { entry.id = ml >= 400 ? "beer_large" : "beer_small"; entry.missing = [] }
                    // "Tea, two cups".
                    else if entry.kind == .caffeine, entry.count == 1, unit == .vessel, value > 1, value <= 20 { entry.count = value }
                    else if entry.kind == .workout, entry.km == nil, unit == .km || unit == .mile { entry.km = unit == .mile ? value * 1.609344 : value }
                    else if entry.kind == .weight, entry.amount == nil, unit == .kilogram || unit == .pound || unit == nil {
                        let said = weight(value, unit == .pound || (unit == nil && pounds) ? .pound : .kilogram, text: entry.text)
                        guard (20...400).contains(said.amount ?? 0) else { return false }
                        entry.amount = said.amount; entry.unit = said.unit; entry.saidAmount = said.saidAmount; entry.saidUnit = said.saidUnit; entry.missing = []
                    } else if entry.kind == .water, entry.amount == nil, let ml = Self.millilitres[unit ?? .stop] {
                        entry.amount = value * ml * (entry.count ?? 1); entry.unit = "ml"; entry.count = nil; entry.missing = []
                    } else if entry.kind == .journal, entry.missing == [.amount], let id = entry.id, let target = JournalBehaviourCatalog.behaviour(id)?.unit,
                              let unit, let amount = Self.convert(value, unit, to: target, id: id) {
                        entry.amount = amount; entry.unit = target.rawValue; entry.missing = []
                    } else { return false }
                default: return false
                }
            }
            entries[last] = entry
            return true
        }

        private func matters(_ token: Token) -> Bool {
            guard !token.used else { return false }
            switch token.item { case .unknown, .unsure, .other, .edible, .quantity, .minutes, .pair, .head, .no: return true; default: return false }
        }

        /// Runs of words nobody used, with the little words between them.
        private func leftovers(_ work: [Token], _ add: (Int, Int) -> Void) {
            var run: (Int, Int)?, lead: Int?
            for token in work {
                if matters(token) {
                    run = (run?.0 ?? lead ?? token.start, token.end); lead = nil
                } else if !token.used, case .with = token.item { lead = run == nil ? token.start : nil }
                else if token.used { if let done = run { add(done.0, done.1) }; run = nil; lead = nil }
            }
            if let run { add(run.0, run.1) }
        }
    }
}
