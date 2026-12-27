import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of the state today is in (`TodayStateLine`, plan "lebendig" step 2.6), one text for both phones: the iPhone
/// reads `read`, Android asks the core op `today.stateLine`, which reads the same function.
///
/// Two places, never one fact twice: what speaks to the wearer (ill, a night still being scored, a silent strap, back
/// after days away, an empty ring) is a message on Today's card (`TodayMessages`, owner 2026-12-26); whose night a
/// carried figure is and a running pause stay the one quiet line at the rings.
///
/// Each state is worded by the source that already words its fact, so the line cannot disagree with the card beside it:
/// a night still being scored through `UnsettledNightReadout` (the timeline notice's own words), a carried Charge
/// through `CarriedRecovery.caption` (the ring's own stamp), the strap's silence only where the strap warning card does
/// not already speak (`StrapSyncHealth`).
enum TodayStateLineText {
    struct Reading: Equatable {
        /// The line at the rings: the nights of carried figures, a running pause. Nil on an ordinary day.
        var line: String?
        var messages: [Message] = []
    }

    /// A state that speaks on the message card, as "state.<what>" (`MessageKinds`).
    struct Message: Codable, Equatable, Sendable {
        var kind: String
        var title: String
        var body: String
    }

    /// The state now. Reads the wearer's status, the strap's last contact, the strap
    /// warning and the nights since the last visit; rolls the visit log. The host supplies what only it knows: the link
    /// facts, a night still being scored (the coach's verdict on the iPhone), the carried Charge and Rest of its rings,
    /// why a ring is empty, and the scores' names as its rings name them (`DomainTheme.charge.productName`, which the
    /// score-name switch may translate).
    ///
    /// `strap` is the reading Today's strap warning card shows (Forge round 2026-12-17, item 4): the line's silence and
    /// the card's warning come from one read on one clock, and `now` is that reading's moment. Without one the line
    /// reads its own at `now`. A running pause of Forge's voice is read from the conversation ledger (item 11).
    static func read(reader: StoreReader, deviceId: String, facts: StrapLinkFacts,
                     nightPending: UnsettledNightReadout.Reading?, coachNoteWaits: Bool = false, carried: (day: String, anchorDay: String)?,
                     restCarried: String? = nil, ringsEmpty: TodayStateLine.RingsEmpty? = nil,
                     strap: TodayStateLine.StrapReading? = nil,
                     chargeName: String = "Charge", restName: String = "Rest", now: Date = Date(),
                     defaults: UserDefaults = .standard) async -> Reading {
        let now = strap.map { Date(timeIntervalSince1970: TimeInterval($0.nowTs)) } ?? now
        let nowTs = Int(now.timeIntervalSince1970)
        let today = LogicalDay.key(now)
        let log = TodayStateLine.OpenLog.load(defaults).rolled(today: today)
        log.save(defaults)
        var inputs = TodayStateLine.Inputs(
            status: ActivityStatusStore.load(from: defaults, now: now).state.rawValue,
            nightPendingWakeTs: nightPending?.wakeTs, fetching: nightPending?.fetching ?? false,
            hasStrap: facts.hasStrap, connected: facts.connected, openLog: log,
            carriedDay: carried?.day, carriedAnchorDay: carried?.anchorDay, ringsEmpty: ringsEmpty,
            restCarriedDay: restCarried)
        if facts.hasStrap {
            let reading: TodayStateLine.StrapReading
            if let strap { reading = strap } else {
                reading = await TodayStateLine.strapReading(store: reader.store, deviceId: deviceId, facts: facts,
                                                             now: now)
            }
            inputs.strapWarningShown = reading.warning != nil
            inputs.lastContactTs = reading.lastContactTs
        }
        inputs.pausedUntil = ConversationVoices.activePause(
            await ConversationLedger.Book(store: reader.store).preferences(), now: nowTs)
        if let since = log.before(today: today), (log.awayDays(today: today) ?? 0) >= TodayStateLine.awayDays {
            let from = Int(Calendar.current.startOfDay(for: now).timeIntervalSince1970)
                - ((log.awayDays(today: today) ?? 0) + 1) * 86_400
            let sessions = await reader.allSleepSessions(from: from, to: nowTs + 3_600)
            inputs.nightsWhileAway = TodayStateLine.nightsAfter(
                since, today: today, nights: sessions.map { ($0.effectiveStartTs, $0.endTs) },
                wakeDay: { StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval($0))) })
        }
        var out = Reading()
        // A carried figure must always say whose night it is (`ChargeDisplay.carriedCaption`, the Rest page's
        // overline), whatever else today says.
        var line = stamps(carried: carried, restCarried: restCarried, chargeName: chargeName, restName: restName)
        // A night still being scored has a question of its own ("Wake time is right"), so another state never hides it.
        if let nightPending {
            out.messages.append(Message(kind: "state.nightPending", title: nightPending.headline,
                                        body: coachNoteWaits ? nightPending.line + " " + UnsettledNightReadout.coachNoteFollows
                                                             : nightPending.line))
        }
        if let state = TodayStateLine.resolve(inputs, nowTs: nowTs, today: today) {
            switch state {
            case .carried, .restCarried, .nightPending: break
            case .paused: line.insert(words(state, chargeName: chargeName, restName: restName, now: now), at: 0)
            // The stamp at the rings names the night already.
            case .ringsEmpty(.nightsMissing(let last?)) where last == carried?.day || last == restCarried:
                out.messages.append(Message(kind: "state.noRings", title: String(localized: "Last night is missing"),
                                            body: String(localized: "Wear your strap to sleep to fill the rings.")))
            // Dates end in a full stop in some languages, so these two are never taken apart at one.
            case .ringsEmpty(.nightsMissing(let last)):
                out.messages.append(Message(
                    kind: "state.noRings",
                    title: last.map { String(localized: "Last night measured: \(CarriedRecovery.shortDate($0))") }
                        ?? String(localized: "No night measured lately"),
                    body: String(localized: "Wear your strap to sleep to fill the rings.")))
            case .strapSilent:
                out.messages.append(Message(kind: "state.strapSilent",
                                            title: words(state, chargeName: chargeName, restName: restName, now: now), body: ""))
            default:
                let (title, body) = parts(words(state, chargeName: chargeName, restName: restName, now: now))
                out.messages.append(Message(kind: kind(state), title: title, body: body))
            }
        }
        out.line = line.isEmpty ? nil : line.joined(separator: "\n")
        return out
    }

    private static func kind(_ state: TodayStateLine.State) -> String {
        switch state {
        case .unwell: return "state.unwell"
        case .strapSilent: return "state.strapSilent"
        case .welcomeBack: return "state.welcomeBack"
        case .ringsEmpty(.recalibrating): return "state.recalibrating"
        case .ringsEmpty(.nightsMissing): return "state.noRings"
        case .nightPending: return "state.nightPending"
        case .carried, .restCarried, .paused: return "state.line"
        }
    }

    /// A text as a headline and the rest: its first sentence without the full stop, then what follows. The languages
    /// without a space after a sentence end it with their own stop.
    static func parts(_ text: String) -> (title: String, body: String) {
        for (stop, keeps) in [(". ", false), ("。", false), ("। ", false), ("! ", true), ("？", true)] {
            guard let r = text.range(of: stop), r.upperBound < text.endIndex else { continue }
            let title = String(text[..<r.lowerBound]) + (keeps ? stop.trimmingCharacters(in: .whitespaces) : "")
            return (title, text[r.upperBound...].trimmingCharacters(in: .whitespaces))
        }
        let bare = text.hasSuffix(".") || text.hasSuffix("。") ? String(text.dropLast()) : text
        return (bare, "")
    }

    /// The nights of the carried figures: one stamp when Charge and Rest come from the same night ("Charge and Rest ·
    /// Last night · 16 Dec"), one each when they differ.
    static func stamps(carried: (day: String, anchorDay: String)?, restCarried: String?, chargeName: String = "Charge",
                       restName: String = "Rest") -> [String] {
        let anchor = carried?.anchorDay ?? LogicalDay.key(Date())
        switch (carried, restCarried) {
        case let (c?, r?) where c.day == r:
            return [String(localized: "\(chargeName) and \(restName)") + " · "
                    + CarriedRecovery.caption(priorDayKey: c.day, todayKey: c.anchorDay)]
        default:
            var out: [String] = []
            if let c = carried { out.append(words(.carried(day: c.day, anchorDay: c.anchorDay), chargeName: chargeName)) }
            if let r = restCarried {
                out.append(words(.restCarried(day: r, anchorDay: anchor), restName: restName))
            }
            return out
        }
    }

    /// One state in words.
    static func words(_ state: TodayStateLine.State, chargeName: String = "Charge", restName: String = "Rest",
                      now: Date = Date(), locale: Locale = AppClock.formattingLocale,
                      timeZone: TimeZone = .current) -> String {
        switch state {
        case .unwell(let injured):
            return injured
                ? String(localized: "Recovering from an injury. Forge keeps training suggestions aside.")
                : String(localized: "Resting while you're ill. Forge keeps today light.")
        case .nightPending(let wake, let fetching):
            let reading = UnsettledNightReadout.reading(wakeTs: wake, fetching: fetching, locale: locale,
                                                        timeZone: timeZone)
            return "\(reading.headline) · \(reading.line)"
        case .strapSilent(let since):
            return String(localized: "No data from your strap since \(sinceText(since, now: now, locale: locale, timeZone: timeZone)).")
        case .welcomeBack(let nights, _):
            switch nights {
            case 0: return String(localized: "Welcome back.")
            case 1: return String(localized: "Welcome back. One night arrived while you were away.")
            default: return String(localized: "Welcome back. \(nights) nights arrived while you were away.")
            }
        case .carried(let day, let anchorDay):
            return "\(chargeName) · \(CarriedRecovery.caption(priorDayKey: day, todayKey: anchorDay))"
        case .restCarried(let day, let anchorDay):
            return "\(restName) · \(CarriedRecovery.caption(priorDayKey: day, todayKey: anchorDay))"
        case .paused(let until):
            return ConversationVoicesText.pausedUntil(until)
        case .ringsEmpty(.recalibrating(let nights, let of)):
            return String(localized: "\(chargeName) is learning your usual values again, \(nights) of \(of) nights. Wear your strap to sleep tonight.")
        case .ringsEmpty(.nightsMissing(let last)):
            guard let last else {
                return String(localized: "No night measured lately. Wear your strap to sleep to fill the rings.")
            }
            return String(localized: "Last night measured: \(CarriedRecovery.shortDate(last)). Wear your strap to sleep to fill the rings.")
        }
    }

    /// A time today ("14:20"), or the day and the time before today ("12 Dec, 14:20").
    static func sinceText(_ ts: Int, now: Date, locale: Locale, timeZone: TimeZone) -> String {
        let time = UnsettledNightReadout.timeString(ts, locale: locale, timeZone: timeZone)
        var calendar = Calendar.current
        calendar.timeZone = timeZone
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        guard !calendar.isDate(date, inSameDayAs: now) else { return time }
        return "\(CarriedRecovery.shortDate(StoreReader.localDayKey(date))), \(time)"
    }
}
