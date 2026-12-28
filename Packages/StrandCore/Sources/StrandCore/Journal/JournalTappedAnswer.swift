// JournalTappedAnswer.swift: a tap on the journal shows before the store has it.
//
// A long sync or a rebuild can hold a write back for seconds. The page used to change only once the write was done, so
// its buttons looked dead (issue 196). Android's twin is `CoreJournal.Page.showing`.
//
// Analysis migration required: no. Nothing here is stored.

import WhoopStore

extension JournalBook {
    /// An answer the wearer just tapped; without yes, no or a step it was taken back.
    public struct TappedAnswer: Equatable, Sendable {
        public var answer: Bool?
        public var amount: Double?
        public var unit: String?
        public var minuteOfDay: Int?
        public var durationMinutes: Double?
        public var scale: Int?

        public init(answer: Bool? = nil, amount: Double? = nil, unit: String? = nil, minuteOfDay: Int? = nil,
                    durationMinutes: Double? = nil, scale: Int? = nil) {
            self.answer = answer
            self.amount = amount
            self.unit = unit
            self.minuteOfDay = minuteOfDay
            self.durationMinutes = durationMinutes
            self.scale = scale
        }

        func on(_ row: Row) -> Row {
            let open = answer == nil && scale == nil
            return Row(id: row.id, state: open ? "open" : "answered", answer: scale == nil ? answer : nil, amount: amount,
                       unit: unit ?? row.unit, minuteOfDay: minuteOfDay, durationMinutes: durationMinutes, scale: scale,
                       count: answer == true && scale == nil ? 1 : 0, basis: open ? nil : JournalEvent.Origin.new.rawValue,
                       sources: [], askStillTrue: false)
        }
    }
}

extension JournalBook.DayPage {
    /// The page as it reads with `tapped` answers the store has not taken yet, by entry id.
    public func showing(_ tapped: [String: JournalBook.TappedAnswer]) -> JournalBook.DayPage {
        guard !tapped.isEmpty else { return self }
        func rows(_ list: [JournalBook.Row]) -> [JournalBook.Row] { list.map { tapped[$0.id]?.on($0) ?? $0 } }
        let check = rows(dayCheck), mostly = rows(mostlySame)
        let grouped = groups.map { JournalBook.Group(category: $0.category, name: $0.name, rows: rows($0.rows)) }
        let answered = (check + grouped.flatMap(\.rows) + mostly).filter { $0.state == "answered" }.count
        return JournalBook.DayPage(day: day, canEdit: canEdit, dayCheck: check, groups: grouped, mostlySame: mostly,
                                   answered: answered, asked: asked, entries: entries)
    }
}
