import Foundation
import WhoopStore
import StrandCore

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
        ["title": String(localized: "Quick guide"),
         "search": String(localized: "Search the guide"),
         "showMe": String(localized: "Show me"),
         "empty": String(localized: "Nothing found. Try another word or ask the coach."),
         "startTour": String(localized: "Start the tour"),
         "tips": String(localized: "Tips"),
         "hideTip": String(localized: "Hide tip")]
    }

    /// The first-week line for Today (`today.firstWeek`): the same days the Momentum feed reads, through
    /// `FirstWeekLine`.
    static func firstWeek(reader: StoreReader, now: Date = Date()) async -> [String: String] {
        let todayKey = LogicalDay.key(now)
        let from = StoreReader.localDayKey(now.addingTimeInterval(-30 * 86_400))
        let to = StoreReader.localDayKey(now.addingTimeInterval(86_400))
        let imported = await reader.unionDailyMetrics(from: from, to: to)
        let computed = await reader.unionComputedDailyMetrics(from: from, to: to)
        let days = StoreReader.mergeDaily(imported: imported, computed: computed)
        let line = FirstWeekLine.line(days: days, todayKey: todayKey)
        return ["line": line?.text ?? "", "dismissible": line?.dismissible == true ? "1" : ""]
    }

    // MARK: - The tour and the tips (Android)

    struct TourStep: Encodable { let topic: Row; let progress: String; let skip: String }

    static func tourCurrent(coachAvailable: Bool) -> TourStep? {
        HelpTour.current(coachAvailable: coachAvailable).map {
            TourStep(topic: row($0), progress: HelpTour.progress(of: $0, coachAvailable: coachAvailable),
                     skip: String(localized: "Skip the tour"))
        }
    }

    static func tip(visible ids: [String], dayKey: String) -> Row? {
        HelpTips.next(visible: ids.compactMap(HelpTopic.init(rawValue:)), dayKey: dayKey).map(row)
    }
}
