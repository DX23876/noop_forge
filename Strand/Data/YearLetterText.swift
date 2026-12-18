import Foundation
import StrandAnalytics

// YearLetterText.swift: the words of the year letter (wave 2, package W2-4), written once for both phones from the
// figures `YearReview` builds. Shared with the core (`NoopCoreJNI/Sources/NoopCore/Shared`), so Android's inbox and
// letter page read the same sentences. Every sentence states a figure with what it rests on (days, nights, sessions);
// none praises, none judges, none diagnoses. Analysis migration required: no.

enum YearLetterText {
    /// The letter's title and its paragraphs, one per line, from the figures alone.
    static func words(_ n: [String: Double]) -> AppMessageText.Words {
        let year = String(Int(n["year"] ?? 0))
        let full = (n["full"] ?? 0) == 1
        let title = full ? String(localized: "Your year with Forge: \(year)")
                         : String(localized: "Your year so far: \(year)")
        let paragraphs = [basis(n, year: year, full: full), sleep(n), charge(n), effort(n), training(n), change(n),
                          goals(n), String(localized: "These are the figures as Forge stored them. They describe the year; they are no verdict on it.")]
        return AppMessageText.Words(title: title, body: paragraphs.compactMap { $0 }.joined(separator: "\n"))
    }

    private static func int(_ n: [String: Double], _ key: String) -> Int? { n[key].map { Int($0.rounded()) } }

    /// The month's name in the language in force, standing alone ("January").
    static func monthName(_ month: Int) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.activeLocale
        let names = f.standaloneMonthSymbols ?? []
        return (1...names.count).contains(month) ? names[month - 1] : ""
    }

    private static func basis(_ n: [String: Double], year: String, full: Bool) -> String {
        let days = int(n, "dataDays") ?? 0, nights = int(n, "nights") ?? 0
        let held = full
            ? String(localized: "Days of \(year) with data in Forge: \(days). Nights recorded among them: \(nights).")
            : String(localized: "Days of \(year) so far with data in Forge: \(days). Nights recorded among them: \(nights).")
        return held + " " + String(localized: "Every figure below comes from those days.")
    }

    private static func sleep(_ n: [String: Double]) -> String? {
        guard let median = n["sleepMedian"], let nights = int(n, "nights") else { return nil }
        var text = String(localized: "A typical night lasted \(AppMessageText.clock(median)), the middle of \(nights) recorded nights.")
        if let fm = int(n, "sleepFromMonth"), let fv = n["sleepFromMin"], let fc = int(n, "sleepFromNights"),
           let tm = int(n, "sleepToMonth"), let tv = n["sleepToMin"], let tc = int(n, "sleepToNights") {
            text += " " + String(localized: "In \(monthName(fm)) it was \(AppMessageText.clock(fv)) (\(fc) nights), in \(monthName(tm)) \(AppMessageText.clock(tv)) (\(tc) nights).")
        }
        return text
    }

    private static func charge(_ n: [String: Double]) -> String? {
        var parts: [String] = []
        if let hm = int(n, "chargeHighMonth"), let hv = int(n, "chargeHighMean"), let hd = int(n, "chargeHighDays"),
           let lm = int(n, "chargeLowMonth"), let lv = int(n, "chargeLowMean"), let ld = int(n, "chargeLowDays") {
            parts.append(String(localized: "Charge was highest in \(monthName(hm)), \(hv) on average over \(hd) days, and lowest in \(monthName(lm)), \(lv) over \(ld) days."))
        }
        if let lo = int(n, "chargeLow"), let hi = int(n, "chargeHigh"), let days = int(n, "chargeDays") {
            parts.append(String(localized: "On half of the \(days) days with a Charge it lay between \(lo) and \(hi)."))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private static func effort(_ n: [String: Double]) -> String? {
        guard let lo = n["effortLow"], let hi = n["effortHigh"], let days = int(n, "effortDays") else { return nil }
        let scale = UnitPrefs.currentEffortScale()
        let low = UnitFormatter.effortWithScale(lo, scale: scale), high = UnitFormatter.effortWithScale(hi, scale: scale)
        return String(localized: "On half of the \(days) days with an Effort it lay between \(low) and \(high).")
    }

    private static func training(_ n: [String: Double]) -> String? {
        guard let sessions = int(n, "sessions") else { return nil }
        guard sessions > 0 else { return String(localized: "No training session was recorded.") }
        let hours = Int(((n["trainingMin"] ?? 0) / 60).rounded())
        return String(localized: "Training sessions recorded: \(sessions), about \(hours) hours in all.")
    }

    private static func change(_ n: [String: Double]) -> String? {
        guard let raw = int(n, "changeMeasure"), let measure = YearReview.ChangeMeasure(rawValue: raw),
              let fm = int(n, "changeFromMonth"), let from = int(n, "changeFrom"), let fc = int(n, "changeFromCount"),
              let tm = int(n, "changeToMonth"), let to = int(n, "changeTo"), let tc = int(n, "changeToCount") else { return nil }
        let a = monthName(fm), b = monthName(tm)
        switch measure {
        case .restingHR:
            return String(localized: "The biggest change was in resting heart rate: \(from) beats a minute in \(a) (\(fc) nights), \(to) in \(b) (\(tc) nights).")
        case .hrv:
            return String(localized: "The biggest change was in heart rate variability: \(from) ms in \(a) (\(fc) nights), \(to) ms in \(b) (\(tc) nights).")
        case .trainingMinutesPerWeek:
            return String(localized: "The biggest change was in training time: about \(from) minutes a week in \(a) (\(fc) sessions), about \(to) in \(b) (\(tc) sessions).")
        }
    }

    private static func goals(_ n: [String: Double]) -> String? {
        let achieved = int(n, "goalsAchieved") ?? 0, waypoints = int(n, "waypoints") ?? 0
        guard achieved > 0 || waypoints > 0 else { return nil }
        return String(localized: "Goals reached: \(achieved). Waypoints passed on the way: \(waypoints).")
    }

    /// The goals closed as reached in `year` and the waypoints first passed in it, from the stored goals.
    static func goals(_ goals: [CoachGoal], year: Int, calendar: Calendar = .current) -> YearReview.Goals {
        func inYear(_ date: Date?) -> Bool { date.map { calendar.component(.year, from: $0) == year } ?? false }
        let achieved = goals.filter { $0.closure?.kind == .achieved && inYear($0.closure?.date) }.count
        let waypoints = goals.flatMap(\.milestones).filter { inYear($0.achievedAt) }.count
        return YearReview.Goals(achieved: achieved, waypoints: waypoints)
    }
}
