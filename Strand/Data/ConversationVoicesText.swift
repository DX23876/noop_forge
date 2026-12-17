import Foundation
import StrandCore

/// The words of the voices page "How much should Forge say?" (`ConversationVoices`, plan "lebendig"): each voice's
/// name and what it says, its switch, when it last spoke and how long a pause runs. Shared with Android through
/// `NoopCoreJNI` (`Shared/`, op `conversation.voices`), so both phones word the page from one source.
enum ConversationVoicesText {
    /// A voice's name on the page.
    static func name(_ kind: String) -> String {
        switch kind {
        case "morningTalk": return String(localized: "Morning talk")
        case "workoutMoment": return String(localized: "After a workout")
        case ConversationVoices.morningLetterKind: return String(localized: "Morning letter")
        case ConversationVoices.eveningLetterKind: return String(localized: "Evening letter")
        case ConversationVoices.morningAdviceKind: return String(localized: "Morning advice")
        case "illness": return String(localized: "Signs of getting ill")
        case "battery": return String(localized: "Strap battery")
        case "night-missing": return String(localized: "Missing night")
        default: return kind
        }
    }

    /// What the voice says, one line.
    static func line(_ kind: String) -> String {
        switch kind {
        case "morningTalk": return String(localized: "Asks how you slept and says what the night was")
        case "workoutMoment": return String(localized: "Asks after a workout how hard it was, 1 to 10")
        case ConversationVoices.morningLetterKind:
            return String(localized: "Your coach writes a few lines once the night is in")
        case ConversationVoices.eveningLetterKind:
            return String(localized: "Your coach looks back on the day and asks one question")
        case ConversationVoices.morningAdviceKind: return String(localized: "A notification with the day's training advice")
        case "illness": return String(localized: "When your body shows signs of getting ill")
        case "battery": return String(localized: "When your strap may run out before the night is saved")
        case "night-missing": return String(localized: "When a night did not reach the app")
        default: return ""
        }
    }

    /// The switch as the page names it, short, for the value beside a voice.
    static func state(_ state: ConversationVoices.State) -> String {
        switch state {
        case .on: return String(localized: "On")
        case .rarer: return String(localized: "Rarer")
        case .off: return String(localized: "Off")
        case .alwaysOn: return String(localized: "Always on")
        }
    }

    /// When the voice last spoke: "Last: today", "Last: yesterday", "Last: 12 Dec", "Not yet". Nil for an urgent voice
    /// with no saying in the ledger, since those speak without asking it and "Not yet" could be untrue.
    static func lastSaid(_ row: ConversationVoices.Row, today: String) -> String? {
        guard let day = row.lastDay else { return row.state == .alwaysOn ? nil : String(localized: "Has not spoken yet") }
        switch ConversationLedger.dayGap(from: day, to: today) {
        case 0: return String(localized: "Last: today")
        case 1: return String(localized: "Last: yesterday")
        default:
            guard let date = dayDate(day) else { return nil }
            let when = formatted(date, template: "dMMM")
            return String(localized: "Last: \(when)")
        }
    }

    /// The running pause: "Paused until Wed 24 Dec".
    static func pausedUntil(_ epoch: Int) -> String {
        let when = formatted(Date(timeIntervalSince1970: TimeInterval(epoch)), template: "EEEdMMM")
        return String(localized: "Paused until \(when)")
    }

    private static func formatted(_ date: Date, template: String) -> String {
        let f = DateFormatter()
        f.locale = AppLanguage.activeLocale
        f.setLocalizedDateFormatFromTemplate(template)
        return f.string(from: date)
    }

    /// Noon of a day key in the local calendar, so no time zone moves it to the day before.
    private static func dayDate(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }
}
