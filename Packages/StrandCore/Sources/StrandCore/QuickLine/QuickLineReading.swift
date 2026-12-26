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

        private typealias Said = QuickLineClock.Said

        private enum Item {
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
        }

        private struct Token { var item: Item; var start: Int; var end: Int; var used = false }

        private struct Segment { var tokens: [Token]; var joined: Bool }

        private var chinese: Bool { SpokenText.code(language) == "zh" }

        func answer() -> Answer {
            let characters = Array(text), whole = text.trimmingCharacters(in: .whitespacesAndNewlines)
            // A question is never an entry.
            guard !whole.isEmpty else { return Answer(entries: [], leftover: []) }
            guard !text.contains("?"), !text.contains("？") else { return Answer(entries: [], leftover: [whole]) }
            var tokens = self.tokens()
            tokens.append(Token(item: .comma, start: characters.count, end: characters.count))

            var segments: [Segment] = [], current: [Token] = [], joined = false
            for token in tokens {
                switch token.item {
                case .comma, .and, .or:
                    if !current.isEmpty { segments.append(Segment(tokens: current, joined: joined)); joined = false }
                    if case .comma = token.item { joined = false } else if !segments.isEmpty { joined = true }
                    if case .or = token.item, let last = segments.last, last.tokens.contains(where: { if case .no = $0.item { return true } else { return false } }) {
                        current = [Token(item: .no, start: token.start, end: token.end)]
                    } else { current = [] }
                default: current.append(token)
                }
            }

            func slice(_ from: Int, _ to: Int) -> String {
                String(characters[max(0, from)..<min(characters.count, max(from, to))])
                    .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ",.;，。、；!！")))
            }

            // Questions, plans and instructions are not entries: the stretch, and what is joined to it by "and".
            var stopped = segments.map { $0.tokens.contains { if case .stop = $0.item { return true } else { return false } } }
            for index in segments.indices where index > 0 && stopped[index - 1] && segments[index].joined { stopped[index] = true }

            var entries: [Entry] = [], leftover: [String] = []
            var lineTime = Said(), pending: [Token] = [], eating = false
            var openTime: [Int] = []       // entries of this "and" chain that carry no time of their own
            var lastSlept = false
            var restRun: (start: Int, end: Int)?
            func rest(_ from: Int, _ to: Int, extend: Bool) {
                if extend, let run = restRun { restRun = (run.start, to) } else { flush(); restRun = (from, to) }
            }
            func flush() {
                if let run = restRun { let words = slice(run.start, run.end); if !words.isEmpty { leftover.append(words) } }
                restRun = nil
            }

            for (index, segment) in segments.enumerated() {
                let from = segment.tokens.first?.start ?? 0, to = segment.tokens.last?.end ?? 0
                if !segment.joined { openTime = [] }
                if stopped[index] { rest(from, to, extend: index > 0 && stopped[index - 1] && segment.joined); lastSlept = false; continue }

                var work = pending + segment.tokens
                pending = []
                foods(&work, eating: &eating, continued: segment.joined || index > 0)
                var time = Said(), hasTime = false
                for k in work.indices {
                    if case .time(let said) = work[k].item { time = merge(time, said); hasTime = true; work[k].used = true }
                }
                let heads = work.indices.filter { if case .head = work[$0].item { return true } else { return false } }

                if heads.isEmpty {
                    let left = work.filter { !$0.used && !isFiller($0.item) }
                    // "Slept seven hours, badly".
                    if lastSlept, left.count == 1, case .quality(let quality) = left[0].item,
                       let when = resolve(Said()) {
                        if entries.last?.kind == .nightFeel { continue }
                        entries.append(Entry(kind: .nightFeel, amount: Double(quality), when: when.when, certainty: .clear, missing: [], text: slice(from, to)))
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
                    if complete(&entries, with: left) {
                        if hasTime, let last = entries.indices.last, entries[last].when.precision == .notSaid, let when = resolve(time) { entries[last].when = when.when }
                        continue
                    }
                    if let entry = headless(left, time: time.filled(from: lineTime), text: slice(from, to)) {
                        entries.append(entry); lastSlept = false
                        continue
                    }
                    // "30 minutes, easy, bike": measures before the thing they measure.
                    if entries.isEmpty, index + 1 < segments.count, left.allSatisfy({ isMeasure($0.item) }) { pending = work; continue }
                    rest(from, to, extend: false)
                    continue
                }

                var found: [Entry] = []
                let slept = read(&work, heads: heads, into: &found, text: { slice($0, $1) })
                lastSlept = slept
                let said = time.filled(from: lineTime)
                if hasTime, index == 0 || entries.isEmpty, leads(work, heads[0]) { lineTime = merge(lineTime, time) }
                guard let when = resolve(said) else { rest(from, to, extend: false); continue }
                for k in found.indices {
                    if found[k].kind == .nightFeel {
                        // A night is rated for the morning it ended on; "last night" is this morning's.
                        var night = Said()
                        if said.part == nil, let days = said.daysAgo, days > 0 { night.daysAgo = days }
                        if let resolved = resolve(night) { found[k].when = resolved.when }
                        continue
                    }
                    found[k].when = when.when
                    if when.likely { found[k].certainty = .likely }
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
                let first = entries.count
                entries += found
                if !hasTime { openTime += Array(first..<entries.count) }
                if !nothing { leftovers(work) { rest($0, $1, extend: false) } }
            }
            for token in pending where !isFiller(token.item) { rest(token.start, token.end, extend: restRun != nil) }
            flush()
            return Answer(entries: entries, leftover: leftover)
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
            switch item { case .filler, .time, .eat, .with, .no: return true; default: return false }
        }

        private func isMeasure(_ item: Item) -> Bool {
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
            func add(_ item: Item, _ count: Int) {
                out.append(Token(item: item, start: pieces[i].start, end: pieces[i + count - 1].end))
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
                    if chinese, tag(index + used) == .halfOf, !isUnit(tag(index + used + 1)) { said.minute = 30; used += 1 }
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

            while i < pieces.count {
                // zh: "65点5公斤" is a decimal, not five past.
                if chinese, let value = number(i), tag(i + 1) == .oclock, let digit = number(i + 2), digit < 10, let unit = tag(i + 3), isUnit(unit), unit != .minute {
                    add(.quantity(value + digit / 10, unit), 4); continue
                }
                switch pieces[i].kind {
                case .mark(let mark):
                    switch mark {
                    case ",", "?": add(.comma, 1)
                    case "+": add(.and, 1)
                    default: add(.filler, 1)
                    }
                case .half:
                    var next = i + 1
                    if number(next, weak: true) == 1 { next += 1 }
                    if let unit = tag(next), isUnit(unit) { measure(0.5, unit, next + 1 - i) } else { add(.filler, 1) }
                case .word: add(.unknown, 1)
                case .number(let value, let weak, _):
                    // "一个半小时": the measure word stands between the one and the half.
                    if chinese, i + 2 < pieces.count, ["个", "個"].contains(written(i + 1)), tag(i + 2) == .halfHour { add(.minutes(value * 60 + 30), 3); continue }
                    if let (said, used) = clock(from: i, sure: false) { add(.time(said), used); continue }
                    if mark(i + 1) == "/", let other = number(i + 2) { add(.pair(value, other), 3); continue }
                    if tag(i + 1) == .over || tag(i + 1) == .outOf, let other = number(i + 2), !isUnit(tag(i + 3)) || chinese, [5, 10, 100].contains(other) || (value >= 60 && other >= 30) {
                        add(.pair(value, other), chinese && tag(i + 3) == .minute ? 4 : 3); continue
                    }
                    if chinese, tag(i + 1) == .minute, tag(i + 2) == .outOf, let other = number(i + 3) { add(.pair(value, other), tag(i + 4) == .minute ? 5 : 4); continue }
                    if chinese, tag(i + 1) == .over, let other = number(i + 2), value >= 60 { add(.pair(value, other), 3); continue }
                    if mark(i + 1) == "%" { add(.quantity(value, .percent), 2); continue }
                    if mark(i + 1) == "x" { add(.quantity(value, .piece), 2); continue }
                    if let unit = tag(i + 1), isUnit(unit) { measure(value, unit, 2); continue }
                    if value == 0 { add(.no, 1); continue }
                    if chinese, tag(i + 1) == .outOfFirst, let other = number(i + 2) { add(.pair(other, value), tag(i + 3) == .minute ? 4 : 3); continue }
                    // A 斤 is half a kilogram on the mainland and 600 g or more elsewhere; only the first is certain.
                    if chinese, i + 1 < pieces.count, written(i + 1) == "斤" {
                        if Self.simplified(language) { add(.quantity(value / 2, .kilogram), 2) } else { add(.unknown, 2) }
                        continue
                    }
                    if weak { add(.filler, 1) } else { add(.quantity(value, nil), 1) }
                case .tag(let word):
                    switch word {
                    case .at:
                        if isHalf(i + 1) == false, let (said, used) = clock(from: i + 1, sure: true) { add(.time(said), used + 1) }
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
                    case .now: add(.filler, 1)
                    case .weekday(let day): time { $0.weekday = day }
                    case .morning: time { $0.part = .morning }
                    case .noon: time { $0.part = .noon }
                    case .afternoon: time { $0.part = .afternoon }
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
                        var next = i + 1
                        if number(next, weak: true) == 1 { next += 1 }
                        if let unit = tag(next), isUnit(unit) { measure(0.5, unit, next + 1 - i) } else { add(.quantity(0.5, nil), 1) }
                    case .no: add(.no, 1)
                    case .with: add(.with, 1)
                    case .eat: add(.eat(strong: true), 1)
                    case .have: add(.eat(strong: false), 1)
                    case .edible: add(.edible, 1)
                    case .stop: add(.stop, 1)
                    case .vessel, .bottle: add(.quantity(1, word), 1)
                    // French "pas" counts steps only behind a number.
                    case .cannot("steps") where SpokenText.code(language) == "fr" && number(i - 1) == nil: add(.no, 1)
                    case .filler, .over, .outOf, .oclock, .am, .pm: add(.filler, 1)
                    case let unit where isUnit(unit): add(.filler, 1)
                    default: add(.head(word), 1)
                    }
                }
            }
            return out

            func isDay(_ word: QuickWord?) -> Bool {
                switch word { case .yesterday?, .beforeYesterday?, .weekday?, .today?: return true; default: return false }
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
        private func read(_ work: inout [Token], heads all: [Int], into found: inout [Entry], text slice: (Int, Int) -> String) -> Bool {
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

            // Who gets which number.
            let measures = work.indices.filter { isMeasure(work[$0].item) }
            let prefixed = (measures.first ?? .max) < (heads.first ?? 0)
            var given: [Int: [Int]] = [:]
            for index in measures {
                let before = heads.last { $0 < index }, after = heads.first { $0 > index }
                let order = (prefixed ? [after, before] : [before, after]).compactMap { $0 }
                let owner = order.first { head in
                    accepts(word(head), work[index].item) && !(given[head] ?? []).contains { sameKind(work[$0].item, work[index].item) }
                }
                if let owner { given[owner, default: []].append(index); work[index].used = true }
            }
            var slept = false
            var denied = false
            for (order, index) in heads.enumerated() {
                let near = (order == 0 ? 0 : heads[order - 1] + 1)..<index
                if work[near].contains(where: { if case .no = $0.item { return true } else { return false } }) { denied = true }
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
                guard let entry = entry(for: word(index), items: items, sizes: sizes.map { work[$0].item }, denied: denied,
                                        name: slice(work[index].start, work[index].end), text: words) else {
                    // A number that makes no sense goes back together with its word.
                    for k in given[index] ?? [] { work[k].used = false }
                    continue
                }
                work[index].used = true
                if denied { for k in near { if case .no = work[k].item { work[k].used = true } } }
                found.append(entry)
            }
            // A size, a mood word or "easy" next to something understood says nothing that is missing.
            for k in work.indices {
                switch work[k].item { case .large, .small, .double, .few, .quality, .effort: if !found.isEmpty { work[k].used = true }; default: break }
            }
            return slept
        }

        private func accepts(_ word: QuickWord, _ item: Item) -> Bool {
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
                    guard (1...10_000).contains(all) else { return nil }
                    return entry(.water, amount: all, unit: "ml", text: text)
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
                guard many > 0, many <= 30 else { return nil }
                var out = entry(.alcohol, id: id, name: name, count: uncounted ? nil : many,
                                missing: (id == nil ? [.size] : []) + (uncounted ? [.amount] : []), text: text)
                if let volume { out.amount = volume; out.unit = "ml" }
                return out

            case .food:
                var out = entry(.food, name: name, count: howMany(), text: text)
                if let (value, unit) = mass { out.amount = unit == .kilogram ? value * 1000 : value; out.unit = "g" }
                else if let volume { out.amount = volume; out.unit = "ml" }
                else if out.count == nil && kcal == nil { out.missing = [.amount] }
                out.kcal = kcal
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
                return entry(.weight, amount: value, unit: unit == .pound ? "lb" : "kg", text: text)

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
                guard let value = bare.first, (25...230).contains(value) else { return nil }
                return entry(.pulse, id: "resting_pulse", amount: value, unit: "bpm", likely: true, text: text)

            case .sport(let id):
                var out = entry(.workout, id: id, name: name, missing: minutes == nil ? [.minutes] : [], text: text)
                out.minutes = minutes; out.km = length; out.effort = effort
                if let minutes, !(1...1440).contains(minutes) { return nil }
                return out
            case .fastStart: return entry(.fastStart, text: text)
            case .fastStop: return entry(.fastStop, text: text)
            case .periodStart: return entry(.cycleStart, text: text)
            case .burned: return kcal == nil ? nil : entry(.cannotLog, id: "calories_burned", name: name, amount: kcal, unit: "kcal", text: text)
            case .cannot(let id): return entry(.cannotLog, id: id, name: name, amount: bare.first ?? mass?.0 ?? volume, text: text)
            default: return nil
            }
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
                if (35...250).contains(kg) { out = entry(.weight, amount: value, unit: unit == .pound ? "lb" : "kg", likely: true, text: text) }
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
                    if entry.kind == .workout, entry.km == nil, unit == .km || unit == .mile { entry.km = unit == .mile ? value * 1.609344 : value }
                    else if entry.kind == .weight, entry.amount == nil, unit == .kilogram || unit == .pound || unit == nil {
                        entry.amount = value; entry.unit = unit == .pound || (unit == nil && pounds) ? "lb" : "kg"; entry.missing = []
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

        /// Runs of words nobody used, with the little words between them.
        private func leftovers(_ work: [Token], _ add: (Int, Int) -> Void) {
            var run: (Int, Int)?, lead: Int?
            func matters(_ token: Token) -> Bool {
                guard !token.used else { return false }
                switch token.item { case .unknown, .edible, .quantity, .minutes, .pair, .head, .no: return true; default: return false }
            }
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
