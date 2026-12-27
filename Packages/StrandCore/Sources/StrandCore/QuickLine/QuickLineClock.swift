import Foundation

/// Times as they are said, against one clock. A time of day belongs to the app's day, which starts at four.
struct QuickLineClock {
    let now: Date
    let calendar: Calendar

    /// What was said about time, before it is put against the clock.
    struct Said: Equatable {
        var daysAgo: Int?
        var weekday: Int?
        var part: QuickLine.Part?
        var hour: Int?
        var minute = 0
        /// "7" could be seven in the evening; "19:00", "7 pm" and "7 in the morning" could not.
        var open = false
        var minutesAgo: Double?
        var isEmpty: Bool { daysAgo == nil && weekday == nil && part == nil && hour == nil && minutesAgo == nil }

        /// Fills what this lacks from a time said for the whole line.
        func filled(from other: Said) -> Said {
            var out = self
            guard minutesAgo == nil else { return self }
            // "Yesterday evening a beer and today a cold": a day of its own takes no part of the other one.
            guard daysAgo == nil, weekday == nil else { return self }
            if out.daysAgo == nil && out.weekday == nil { out.daysAgo = other.daysAgo; out.weekday = other.weekday }
            if out.part == nil && out.hour == nil { out.part = other.part; out.hour = other.hour; out.minute = other.minute; out.open = other.open }
            if out.isEmpty { out.minutesAgo = other.minutesAgo }
            return out
        }
    }

    /// Days since a date somebody named; without a year the last one that has been. Nil for no such day, one still to come and
    /// one more than a year ago, which is hardly an entry (a birthday).
    func daysAgo(day: Int, month: Int, year: Int?) -> Int? {
        let today = LogicalDay.date(now, calendar: calendar), current = calendar.component(.year, from: today)
        for candidate in year.map({ [$0] }) ?? [current, current - 1] {
            var parts = DateComponents(); parts.year = candidate; parts.month = month; parts.day = day; parts.hour = 12
            guard let date = calendar.date(from: parts), calendar.component(.month, from: date) == month else { continue }
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: today), to: calendar.startOfDay(for: date)).day ?? 0
            if (-366...0).contains(days) { return -days }
        }
        return nil
    }

    /// Nil when the time said has not come yet: a plan is not an entry.
    func when(_ said: Said) -> (when: QuickLine.When, likely: Bool)? {
        let today = LogicalDay.date(now, calendar: calendar)
        func key(_ date: Date) -> String {
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        }
        func back(_ days: Int) -> Date { calendar.date(byAdding: .day, value: -days, to: today) ?? today }
        func exact(_ date: Date, _ precision: QuickLine.Precision) -> QuickLine.When {
            let day = LogicalDay.date(date, calendar: calendar)
            let clock = calendar.dateComponents([.hour, .minute], from: date)
            return .init(day: key(day), daysAgo: calendar.dateComponents([.day], from: day, to: today).day ?? 0, part: said.part,
                         hour: precision == .clock ? clock.hour : nil, minute: precision == .clock ? clock.minute : nil,
                         at: Int(date.timeIntervalSince1970), precision: precision)
        }
        if let minutes = said.minutesAgo { return (exact(now.addingTimeInterval(-minutes * 60), .clock), false) }
        if said.isEmpty { return (exact(now, .notSaid), false) }

        var likely = false
        var days = said.daysAgo ?? 0
        if let weekday = said.weekday {
            days = (calendar.component(.weekday, from: today) - weekday + 7) % 7
            // "On Wednesday", said on a Wednesday, is today or a week ago.
            if days == 0 { likely = true }
        }
        let day = back(days), dayKey = key(day)
        guard var hour = said.hour else {
            if days == 0, let part = said.part {
                let begins: [QuickLine.Part: Int] = [.morning: 4, .noon: 11, .afternoon: 12, .evening: 17, .night: 20]
                let past = calendar.component(.hour, from: now) + (calendar.component(.hour, from: now) < LogicalDay.rolloverHour ? 24 : 0)
                // "At night", said by day, is the night that just ended.
                if past < begins[part] ?? 0, part != .night { return nil }
            }
            return (.init(day: dayKey, daysAgo: days, part: said.part, precision: said.part == nil ? .day : .part), likely)
        }
        guard hour <= 24, (0..<60).contains(said.minute) else { return nil }
        var open = said.open, early = false
        if let part = said.part, hour <= 12 {
            open = false
            switch part {
            case .morning: if hour == 12 { hour = 0 }
            case .noon: if hour < 6 { hour += 12 }
            case .afternoon: if hour < 12 { hour += 12 }
            case .evening: hour = hour == 12 ? 24 : (hour < 4 ? hour + 24 : hour + 12)
            case .night:
                // "At night at half past one", said by day, is the night that just ended.
                early = hour < 6 && said.daysAgo == nil && said.weekday == nil
                hour = hour == 12 ? 24 : (hour < 6 ? hour + 24 : hour + 12)
            }
        }
        func moment(_ hour: Int) -> Date? {
            guard let start = calendar.date(byAdding: .day, value: hour / 24, to: day) else { return nil }
            return calendar.date(bySettingHour: hour % 24, minute: said.minute, second: 0, of: start)
        }
        let dayWasSaid = said.daysAgo != nil || said.weekday != nil
        var choices = [hour]
        if open, hour < 12, hour > 0 { choices = hour >= 6 ? [hour, hour + 12] : [hour + 12, hour] }
        if hour < 4, !dayWasSaid { choices = choices.map { $0 < 4 ? $0 + 24 : $0 } + choices }
        if early { choices.append(hour - 24) }
        // A minute of grace: "at 14:30" said at 14:29:40.
        let past = choices.compactMap(moment).filter { $0 <= now.addingTimeInterval(60) }
        guard let date = past.first else { return nil }
        if (open && past.count > 1) || early { likely = true }
        var when = exact(date, .clock)
        when.part = said.part
        return (when, likely)
    }
}
