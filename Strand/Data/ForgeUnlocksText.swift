import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of "What works" per behaviour (`JournalWhatWorks`, Forge rounds wave 2), one text for both phones: the
/// Forge journal's card on the iPhone and on Android (core op `learned.whatWorks`), and the learned page's section
/// (`LearnedAboutYouText`). Each line says what went together, never what caused it, and what it rests on: the days
/// with and without the behaviour, and the significance rule in plain words. The effect sentence reuses the journal's
/// own wording (`JournalEffectText.line`), so the cards read alike.
///
/// Analysis migration required: no. Presentation of stored comparisons.
enum JournalWhatWorksText {
    struct Line: Equatable, Encodable {
        /// The behaviour's key.
        let id: String
        let name: String
        /// `JournalWhatWorks.Verdict` raw value.
        let verdict: String
        let text: String
        let note: String?
    }

    /// The lines for every behaviour the wearer logs, read from the store, in the order of `JournalWhatWorks`.
    static func lines(store: WhoopStore, languageTag: String) async -> [Line] {
        let settings = Dictionary(((try? await store.journalBehaviourSettings()) ?? []).map { ($0.id, $0) },
                                  uniquingKeysWith: { _, b in b })
        let summaries = await JournalWhatWorks.read(store: store)
        return summaries.map { s in
            line(s, name: JournalAnswers.displayName(s.behaviourId, languageTag: languageTag, settings: settings),
                 unit: settings[base(s.behaviourId)]?.unit, languageTag: languageTag)
        }
    }

    /// The lines as the journal's card shows them: the results first, then the behaviours that share one plain statement
    /// ("No clear difference so far.") as one entry naming them all, instead of the same sentence ten times over. The
    /// learned page keeps one row each, since every row there can be put away.
    static func card(_ lines: [Line]) -> [Line] {
        var out: [Line] = []
        for line in lines {
            let shared = line.verdict == JournalWhatWorks.Verdict.noDifference.rawValue
                || line.verdict == JournalWhatWorks.Verdict.unchanged.rawValue
            guard shared else { out.append(line); continue }
            if let i = out.firstIndex(where: { $0.verdict == line.verdict }) {
                out[i] = Line(id: out[i].id, name: out[i].name + ", " + line.name, verdict: line.verdict, text: line.text,
                              // The days differ per behaviour, so the shared entry names none.
                              note: line.verdict == JournalWhatWorks.Verdict.unchanged.rawValue ? line.note : nil)
            } else {
                out.append(line)
            }
        }
        return out
    }

    static func base(_ key: String) -> String { key.split(separator: ".", maxSplits: 1).first.map(String.init) ?? key }

    static func line(_ s: JournalWhatWorks.Summary, name: String, unit: String? = nil, languageTag: String) -> Line {
        let text: String
        var note: String?
        switch s.verdict {
        case .clear, .tendency:
            guard let row = s.row else { return Line(id: s.behaviourId, name: name, verdict: s.verdict.rawValue, text: "", note: nil) }
            let step = JournalInsights.stepText(row.behaviourId, unit: unit, languageTag: languageTag)
            // "for each drink more": English drops the one, the other languages keep it ("je 1 Getränk mehr").
            let one = languageTag.hasPrefix("en") && step.hasPrefix("1 ")
            text = effect(row, step: one ? String(step.dropFirst(2)) : step, languageTag: languageTag)
            note = [days(row), s.verdict == .clear
                        ? String(localized: "Clear: very unlikely to be chance.")
                        : String(localized: "A first tendency: it could still be chance.")].joined(separator: " ")
        case .noDifference:
            text = String(localized: "No clear difference so far.")
            note = s.row.map(days)
        case .unchanged:
            text = String(localized: "No difference can show yet.")
            note = String(localized: "Your answer has not changed in 30 days.")
        case .tooFew:
            text = String(localized: "Still too few days for a statement.")
            note = needs(s.daysNeeded ?? JournalEffectEngine.tendencyPairs, side: s.side)
        }
        return Line(id: s.behaviourId, name: name, verdict: s.verdict.rawValue, text: text, note: note)
    }

    /// "From 8 days with it and 30 without."
    static func days(_ row: BehaviourEffectRow) -> String {
        String(localized: "From \(row.nWith) days with it and \(row.nWithout) without.")
    }

    /// What a behaviour still collecting needs, by the engine's own count.
    static func needs(_ days: Int, side: String?) -> String {
        if days == 1 { return side == "without" ? String(localized: "Needs one more day without it.") : String(localized: "Needs one more day with it.") }
        return side == "without" ? String(localized: "Needs \(days) more days without it.")
                                 : String(localized: "Needs \(days) more days with it.")
    }

    // MARK: - The effect sentence (the journal's own wording, `JournalEffectText`)

    static func outcome(_ key: String, languageTag: String) -> String {
        switch key {
        case "recovery": return String(localized: "Charge")
        case "hrv": return "HRV"
        case "rhr": return String(localized: "Resting HR")
        case "sleep_performance": return String(localized: "Rest")
        case "deep_share": return String(localized: "Deep sleep")
        default: return JournalBehaviourNames.name(key, languageTag: languageTag) ?? key
        }
    }

    static func amount(_ row: BehaviourEffectRow, languageTag: String) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: languageTag)
        f.numberStyle = .decimal
        f.minimumFractionDigits = 0
        f.maximumFractionDigits = 1
        let delta = abs(JournalInsights.shownDelta(row) ?? 0)
        let number = f.string(from: NSNumber(value: delta)) ?? String(format: "%.1f", delta)
        switch row.outcome {
        case "hrv": return "\(number) ms"
        case "rhr": return "\(number) bpm"
        case "deep_share": return "\(number) %"
        default: return number
        }
    }

    static func lag(_ days: Int) -> String {
        switch days {
        case 0: return String(localized: "the same day")
        case 1: return String(localized: "the next morning")
        default: return String(localized: "\(days) days later")
        }
    }

    /// One sentence for one comparison, for example "Charge 8 lower the next morning on days with it".
    static func effect(_ row: BehaviourEffectRow, step: String, languageTag: String) -> String {
        let higher = (JournalInsights.shownDelta(row) ?? 0) > 0
        let what = outcome(row.outcome, languageTag: languageTag), size = amount(row, languageTag: languageTag)
        let when = lag(row.lag)
        switch row.kind {
        case "amount":
            return higher ? String(localized: "\(what) \(size) higher \(when) for each \(step) more")
                          : String(localized: "\(what) \(size) lower \(when) for each \(step) more")
        default:
            return higher ? String(localized: "\(what) \(size) higher \(when) on days with it")
                          : String(localized: "\(what) \(size) lower \(when) on days with it")
        }
    }
}

/// The words of what Forge newly learned (`ForgeUnlocks`, Forge rounds wave 2), one text for both phones: Today's
/// Momentum row "From today, Forge knows ..." (riding on the lively moments, which the iPhone's Today and Android's
/// Momentum feed both read), and the learned page's sections "What Forge knows now" and "Not yet".
///
/// Analysis migration required: no.
enum ForgeUnlocksText {
    /// Today's row, when the ledger lets one through (at most one a day).
    static func message(reader: StoreReader, now: Date = Date(), patternsShown: Bool) async -> MomentumMessage? {
        guard let r = await ForgeUnlocks.announcement(reader: reader, now: now, patternsShown: patternsShown) else {
            return nil
        }
        let store = reader.store
        let settings = Dictionary(((try? await store.journalBehaviourSettings()) ?? []).map { ($0.id, $0) },
                                  uniquingKeysWith: { _, b in b })
        let lang = JournalLanguage.tag
        let name = r.subject.map { JournalAnswers.displayName($0, languageTag: lang, settings: settings) } ?? ""
        var detail = basis(r)
        // What the new result says, in the journal's own words.
        if r.capability == .whatWorks, let subject = r.subject,
           let s = await JournalWhatWorks.read(store: store).first(where: { $0.behaviourId == subject }),
           s.verdict.isResult {
            let line = JournalWhatWorksText.line(s, name: name, unit: settings[JournalWhatWorksText.base(subject)]?.unit,
                                                 languageTag: lang)
            detail = line.text + ". " + detail
        }
        return MomentumMessage(kind: .learnedNew, tone: .positive, headline: headline(r, name: name), detail: detail)
    }

    /// "From today, Forge knows ..." for Today.
    static func headline(_ r: ForgeUnlocks.Record, name: String) -> String {
        switch r.capability {
        case .baseline:
            return String(localized: "From today, Forge knows your own baseline for Charge.")
        case .whatWorks:
            let outcome = JournalWhatWorksText.outcome(r.aspect ?? "recovery", languageTag: JournalLanguage.tag)
            return String(localized: "From today, Forge knows how \(name) goes together with your \(outcome).")
        case .pattern:
            return String(localized: "From today, Forge knows a first pattern in your days.")
        case .sleepComparison:
            return String(localized: "From today, Forge can compare the nights you rated with the measured ones.")
        }
    }

    /// What it rests on, said once with the announcement.
    static func basis(_ r: ForgeUnlocks.Record) -> String {
        switch r.capability {
        case .baseline: return String(localized: "From \(r.basis) of your nights.")
        case .whatWorks: return String(localized: "From \(r.basis) days with it.")
        case .pattern: return String(localized: "From \(r.basis) of your days.")
        case .sleepComparison: return String(localized: "From \(r.basis) nights you rated.")
        }
    }

    /// What Forge knows, for the learned page.
    static func knows(_ r: ForgeUnlocks.Record, name: String, languageTag: String) -> String {
        switch r.capability {
        case .baseline:
            return String(localized: "Your own baseline for Charge.")
        case .whatWorks:
            let outcome = JournalWhatWorksText.outcome(r.aspect ?? "recovery", languageTag: languageTag)
            return String(localized: "How \(name) goes together with your \(outcome).")
        case .pattern:
            return String(localized: "A first pattern in your days that held up.")
        case .sleepComparison:
            return String(localized: "How the nights you rated compare with the measured ones.")
        }
    }

    /// When it was learned. One known before the record began says so instead of a date it does not have.
    static func since(_ r: ForgeUnlocks.Record) -> String {
        let day = HiddenPatternsText.dayText(r.day)
        return r.before ? String(localized: "Already known on \(day), when this list began.")
                        : String(localized: "Learned on \(day).")
    }

    /// From how many on the entries of the journal that need more days stand behind one line.
    static let foldsFrom = 3
    /// That one line. A tap opens it.
    static func waiting(_ count: Int) -> String { String(localized: "\(count) things in your journal need more days before Forge can say what works.") }

    /// What is still missing, for the learned page's "Not yet".
    static func missing(_ m: ForgeUnlocks.Missing, name: String) -> String {
        switch m.need {
        case .daysWith where m.count == 1: return String(localized: "What works for \(name): needs one more day with it.")
        case .daysWithout where m.count == 1: return String(localized: "What works for \(name): needs one more day without it.")
        case .historyDays where m.count == 1: return String(localized: "Patterns: the first search needs one more day of history.")
        case .daysWith:
            return String(localized: "What works for \(name): needs \(m.count ?? 0) more days with it.")
        case .daysWithout:
            return String(localized: "What works for \(name): needs \(m.count ?? 0) more days without it.")
        case .historyDays:
            return String(localized: "Patterns: the first search needs \(m.count ?? 0) more days of history.")
        case .search:
            return String(localized: "Patterns: the weekly search has not found one that holds up yet.")
        }
    }

    // MARK: - The learned page

    /// The three sections' lines: what Forge knows now (with the day it learned it), what works per behaviour (the
    /// ones still collecting are under "Not yet" instead, so no count is said twice), and what is still missing.
    static func learnedLines(reader: StoreReader, now: Date, patternsShown: Bool, languageTag: String,
                             name: (String) -> String)
        async -> (unlocks: [LearnedAboutYouText.Line], whatWorks: [LearnedAboutYouText.Line],
                  notYet: [LearnedAboutYouText.Line], waiting: [LearnedAboutYouText.Line]) {
        let page = await ForgeUnlocks.page(reader: reader, now: now, patternsShown: patternsShown)
        let settings = Dictionary(((try? await reader.store.journalBehaviourSettings()) ?? []).map { ($0.id, $0) },
                                  uniquingKeysWith: { _, b in b })
        let unlocks = page.held.map { r in
            LearnedAboutYouText.Line(id: "unlock.\(r.id)", source: LearnedAboutYou.Source.unlocks.rawValue,
                                     text: knows(r, name: r.subject.map(name) ?? "", languageTag: languageTag),
                                     note: since(r), actions: [])
        }
        let works = page.whatWorks.filter { $0.verdict != .tooFew }.map { s -> LearnedAboutYouText.Line in
            let line = JournalWhatWorksText.line(s, name: name(s.behaviourId),
                                                 unit: settings[JournalWhatWorksText.base(s.behaviourId)]?.unit,
                                                 languageTag: languageTag)
            return LearnedAboutYouText.Line(id: "whatWorks.\(s.behaviourId)",
                                            source: LearnedAboutYou.Source.whatWorks.rawValue,
                                            text: line.name + ": " + line.text, note: line.note, actions: [])
        }
        // Nearly the same sentence for everything in the journal: from three on they stand behind one line.
        func waits(_ m: ForgeUnlocks.Missing) -> Bool { m.need == .daysWith || m.need == .daysWithout }
        let folds = page.missing.filter(waits).count >= foldsFrom
        func line(_ m: ForgeUnlocks.Missing) -> LearnedAboutYouText.Line {
            LearnedAboutYouText.Line(id: "notYet.\(m.id)", source: LearnedAboutYou.Source.notYet.rawValue,
                                     text: missing(m, name: m.subject.map(name) ?? ""), note: nil, actions: [])
        }
        return (unlocks, works, page.missing.filter { !folds || !waits($0) }.map(line), folds ? page.missing.filter(waits).map(line) : [])
    }
}
