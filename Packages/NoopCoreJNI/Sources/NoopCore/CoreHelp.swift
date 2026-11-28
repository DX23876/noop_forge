import Foundation

/// The help source for Android (`help.topics`): the same topics, texts and targets the iOS How it works page reads
/// from `HelpCatalog`, in the wearer's language through `CoreLocalization`. The page chrome rides along so the
/// Android screen writes no copy of its own.
///
/// Analysis migration required: no. Presentation only.
enum CoreHelp {
    struct Row: Encodable, Equatable {
        let id: String, title: String, body: String, symbol: String, target: String
    }
    struct Section: Encodable, Equatable {
        let id: String, title: String, topics: [Row]
    }
    struct Page: Encodable {
        let sections: [Section]
        let labels: [String: String]
    }
    struct Split: Encodable {
        let text: String
        let topic: Row?
    }

    static func topics(query: String) -> Page {
        let found = Set(HelpCatalog.search(query))
        let sections = HelpTopic.Section.allCases.compactMap { section -> Section? in
            let rows = HelpCatalog.topics.filter { $0.section == section && found.contains($0) }
            guard !rows.isEmpty else { return nil }
            return Section(id: section.rawValue, title: section.title, topics: rows.map(row))
        }
        return Page(sections: sections, labels: labels)
    }

    static func row(_ topic: HelpTopic) -> Row {
        Row(id: topic.rawValue, title: topic.title, body: topic.body, symbol: topic.symbol,
            target: topic.target?.rawValue ?? "")
    }

    /// A coach reply split into its text and the topic its marker names (`help.split`).
    static func split(_ reply: String) -> Split {
        let parts = HelpCatalog.split(reply)
        return Split(text: parts.text, topic: parts.topic.map(row))
    }

    static var labels: [String: String] {
        ["title": String(localized: "How it works"),
         "search": String(localized: "Search the guide"),
         "showMe": String(localized: "Show me"),
         "empty": String(localized: "Nothing found. Try another word or ask the coach.")]
    }
}
