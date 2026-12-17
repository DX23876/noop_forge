import Foundation
import StrandAnalytics
import StrandCore
import WhoopStore

/// The words of Today's state line (`TodayStateLine`, plan "lebendig" step 2.6), one text for both phones: the iPhone's
/// `dayAnswer` reads `line`, Android's twin asks the core op `today.stateLine`, which reads the same function.
///
/// Each state is worded by the source that already words its fact, so the line cannot disagree with the card beside it:
/// a night still being scored through `UnsettledNightReadout` (the timeline notice's own words), a carried Charge
/// through `CarriedRecovery.caption` (the ring's own stamp), the strap's silence only where the strap warning card does
/// not already speak (`StrapSyncHealth`).
enum TodayStateLineText {
    /// The line for now, or nil for an ordinary day. Reads the wearer's status, the strap's last contact, the strap
    /// warning and the nights since the last visit; rolls the visit log. The host supplies what only it knows: the link
    /// facts, a night still being scored (the coach's verdict on the iPhone), the carried Charge of its rings and the
    /// score's name as its rings name it (`DomainTheme.charge.productName`, which the score-name switch may translate).
    static func line(reader: StoreReader, deviceId: String, facts: StrapLinkFacts,
                     nightPending: UnsettledNightReadout.Reading?, carried: (day: String, anchorDay: String)?,
                     chargeName: String = "Charge", now: Date = Date(),
                     defaults: UserDefaults = .standard) async -> String? {
        let nowTs = Int(now.timeIntervalSince1970)
        let today = LogicalDay.key(now)
        let log = TodayStateLine.OpenLog.load(defaults).rolled(today: today)
        log.save(defaults)
        var inputs = TodayStateLine.Inputs(
            status: ActivityStatusStore.load(from: defaults, now: now).state.rawValue,
            nightPendingWakeTs: nightPending?.wakeTs, fetching: nightPending?.fetching ?? false,
            hasStrap: facts.hasStrap, connected: facts.connected, openLog: log,
            carriedDay: carried?.day, carriedAnchorDay: carried?.anchorDay)
        if facts.hasStrap {
            inputs.strapWarningShown = await StrapSyncHealth.read(store: reader.store, deviceId: deviceId, facts: facts,
                                                                  now: now) != nil
            if let times = try? await reader.store.latestStrapTimes(deviceId: deviceId) {
                inputs.lastContactTs = [times.history, times.live].compactMap { $0 }.max()
            }
        }
        if let since = log.before(today: today), (log.awayDays(today: today) ?? 0) >= TodayStateLine.awayDays {
            let from = Int(Calendar.current.startOfDay(for: now).timeIntervalSince1970)
                - ((log.awayDays(today: today) ?? 0) + 1) * 86_400
            let sessions = await reader.allSleepSessions(from: from, to: nowTs + 3_600)
            inputs.nightsWhileAway = TodayStateLine.nightsAfter(
                since, today: today, nights: sessions.map { ($0.effectiveStartTs, $0.endTs) },
                wakeDay: { StoreReader.localDayKey(Date(timeIntervalSince1970: TimeInterval($0))) })
        }
        guard let state = TodayStateLine.resolve(inputs, nowTs: nowTs, today: today) else { return nil }
        let text = words(state, chargeName: chargeName, now: now)
        // A carried Charge must always say whose night it is (`ChargeDisplay.carriedCaption`): under a state that
        // leads, its stamp follows on a second line.
        if case .carried = state { return text }
        guard let carried else { return text }
        return text + "\n" + words(.carried(day: carried.day, anchorDay: carried.anchorDay), chargeName: chargeName, now: now)
    }

    /// One state in words.
    static func words(_ state: TodayStateLine.State, chargeName: String = "Charge", now: Date = Date(),
                      locale: Locale = .current,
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
