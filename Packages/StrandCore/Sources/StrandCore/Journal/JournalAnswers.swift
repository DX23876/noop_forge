import Foundation
import WhoopStore

// JournalAnswers.swift — the journal's answers in the yes/no row shape older readers count with.
//
// Goals, "What works for you", the body-signal notice and the coach count journal days as rows of
// (day, question, yes/no). They keep that shape, but the "question" is now the behaviour's KEY: the behaviour
// id (`magnesium`), the end of a feeling scale (`tension.high`, `mood.low`), or for a wording nobody sorted
// yet the wording itself, exactly as before. Every reader therefore counts one habit once, in every language
// and every wording, through the one fold in `JournalObservations`.
//
// A key stored before this change (a habit goal's question text) is translated with `key(forStored:)`, so an
// existing goal keeps counting the same habit.
//
// Analysis migration required: yes, with the readers switched to it (AI-41): imported wordings in another
// language now count as the behaviour they name.

public enum JournalAnswers {

    /// The key for one end of a feeling scale.
    public static func feelingKey(_ id: String, _ qualifier: JournalQualifier) -> String { id + "." + qualifier.rawValue }

    /// Yes/no rows for these observations. A feeling gives one row per known end of its scale; a behaviour
    /// without a yes or no (a rating alone) gives none.
    public static func entries(_ observations: [JournalObservation]) -> [JournalEntry] {
        var out: [JournalEntry] = []
        for o in observations {
            if JournalBehaviourCatalog.behaviour(o.behaviourId)?.isFeeling == true {
                if let low = o.low {
                    out.append(JournalEntry(day: o.day, question: feelingKey(o.behaviourId, .low), answeredYes: low,
                                            notes: o.note))
                }
                if let high = o.high {
                    out.append(JournalEntry(day: o.day, question: feelingKey(o.behaviourId, .high), answeredYes: high,
                                            notes: o.note))
                }
                continue
            }
            guard let answer = o.answer else { continue }
            out.append(JournalEntry(day: o.day, question: key(of: o), answeredYes: answer, notes: o.note,
                                    numericValue: answer ? o.amount : nil))
        }
        return out.sorted { ($0.day, $0.question) < ($1.day, $1.question) }
    }

    /// An observation's key: its behaviour id, or for an unsorted wording the wording itself.
    public static func key(of observation: JournalObservation) -> String {
        let prefix = JournalObservations.unknownKey(for: "")
        return observation.behaviourId.hasPrefix(prefix)
            ? String(observation.behaviourId.dropFirst(prefix.count)) : observation.behaviourId
    }

    /// The key a stored question or key stands for today: a behaviour id or feeling key is returned as it is,
    /// a wording resolves through the wearer's decisions and the wording table, an unknown wording stays
    /// itself.
    public static func key(forStored stored: String, resolver: JournalWordingResolver) -> String {
        if JournalBehaviourCatalog.behaviour(stored) != nil || stored.hasPrefix("custom.") { return stored }
        if let dot = stored.lastIndex(of: "."), JournalBehaviourCatalog.behaviour(String(stored[..<dot]))?.isFeeling == true,
           JournalQualifier(rawValue: String(stored[stored.index(after: dot)...])) != nil {
            return stored
        }
        switch resolver.resolve(stored) {
        case .behaviour(let id, let qualifier?): return feelingKey(id, qualifier)
        case .behaviour(let id, nil): return id
        case .ignored, .unknown: return stored
        }
    }

    /// The name shown for a key in `languageTag`: the wearer's own name, the catalogue name, "Tension · Tense"
    /// for a feeling end, or the wording itself.
    public static func displayName(_ key: String, languageTag: String, settings: [String: JournalBehaviourSetting] = [:])
        -> String {
        if let own = settings[key]?.nameOverride, !own.isEmpty { return own }
        if let name = JournalBehaviourNames.name(key, languageTag: languageTag) { return name }
        if let dot = key.lastIndex(of: "."), let qualifier = JournalQualifier(rawValue: String(key[key.index(after: dot)...])) {
            let id = String(key[..<dot])
            if let name = JournalBehaviourNames.name(id, languageTag: languageTag),
               let end = JournalBehaviourNames.scaleStep(id, step: qualifier == .low ? 2 : 4, languageTag: languageTag) {
                return name + " · " + end
            }
        }
        return key
    }

    /// Reads and folds both stores for `from` through `to`.
    public static func read(reader: StoreReader, from: String, to: String) async -> [JournalEntry] {
        entries(await JournalObservations.read(reader: reader, from: from, to: to))
    }

    /// The resolver for the wearer's stored decisions.
    public static func resolver(store: WhoopStore) async -> JournalWordingResolver {
        JournalWordingResolver(decisions: (try? await store.journalWordingDecisions()) ?? [])
    }

    /// Whether a row's key is the habit a stored question names (a goal's question, a goal action's
    /// question), resolved with the decisions of the latest read (`JournalWordingResolver.latest`).
    public static func matches(_ entryKey: String, stored: String) -> Bool {
        entryKey == stored || entryKey == key(forStored: stored, resolver: JournalWordingResolver.latest)
    }
}
