import Foundation
#if canImport(UserNotifications)
import StrandCore
@preconcurrency import UserNotifications

/// Gives planned notifications to the phone, and keeps the ones it has no place for (`NoticePlan` decides which).
///
/// The phone's own list is the record of what is planned; only what waits is kept here, whole, in the app's settings. So
/// a notification an older version planned takes part, and one that waits is still there after the app was closed.
/// While everything fits, a request goes to the phone exactly as its scheduler made it, at once and in order.
///
/// Used only on the queue of `NotificationQueue`, which is the way in.
final class NoticeDesk: @unchecked Sendable {
    /// When a notification counted in seconds comes: such a trigger does not say it once it is planned.
    static let atKey = "noop.notice.at"
    private static let waitingKey = "noop.notices.waiting"
    private static let placedKey = "noop.notices.placed"

    private let queue: DispatchQueue
    private var center: UNUserNotificationCenter { .current() }

    private var isLoaded = false
    private var waiting: [String: UNNotificationRequest] = [:]
    /// `waiting` as it is stored, so one change does not archive all of them again.
    private var archived: [String: Data] = [:]
    /// The app's own suggestions and when each comes or came (`NoticePlan.place`).
    private var placed: [String: Int] = [:]
    /// What the phone holds, as far as this process knows. One that came is still counted until the list is read again,
    /// so it can only be too long, never too short. Nil before the first look.
    private var registered: Set<String>?
    private var owesSettling = false

    init(queue: DispatchQueue) { self.queue = queue }

    // MARK: - Asked by the queue

    func add(_ asked: UNNotificationRequest) {
        load()
        let now = Self.now
        let request = timed(asked, now: now)
        let id = request.identifier
        let waited = forget(id)
        defer { if waited { save() } }
        // One without a trigger comes now and takes no place.
        guard request.trigger != nil else { return register(request) }
        if registered == nil { registered = pendingRequests().map { Set($0.map(\.identifier)) } }
        // Without an answer from the phone it goes out as before, and the next one asks again.
        let taken = registered.map { $0.union([id]).count } ?? 0
        if waiting.isEmpty, taken <= NoticePlan.places {
            register(request)
        } else {
            hold(request)
            save()
            owe()
        }
    }

    func removePending(_ ids: [String]) {
        load()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        registered?.subtract(ids)
        let now = Self.now
        var changed = false
        for id in ids {
            if forget(id) { changed = true }
            // One that came keeps its time a while, so the next one keeps its distance.
            if let at = placed[id], at > now { placed[id] = nil; savePlaced() }
        }
        if changed { save() }
        if waiting.isEmpty { tell() } else { owe() }
    }

    func removePending(prefix: String) {
        let ids = allPending().map(\.identifier).filter { $0.hasPrefix(prefix) }
        if !ids.isEmpty { removePending(ids) }
    }

    /// Everything planned: what the phone holds and what waits.
    func allPending() -> [UNNotificationRequest] {
        load()
        let held = (pendingRequests() ?? []).filter { waiting[$0.identifier] == nil }
        return held + Array(waiting.values)
    }

    /// The app opened, a background refresh runs or the clock changed.
    func refresh() {
        load()
        registered = nil
        settle()
    }

    /// Settles now what a change left to be settled.
    func settleIfOwed() { if owesSettling { settle() } }

    // MARK: - Places

    /// Settles once behind everything already asked: a scheduler takes back and plans many in a row.
    private func owe() {
        guard !owesSettling else { return }
        owesSettling = true
        queue.async { self.settleIfOwed() }
    }

    private func settle() {
        owesSettling = false
        guard !waiting.isEmpty else { return tell() }
        let now = Self.now, calendar = Calendar.current
        guard let pending = pendingRequests() else {
            // The phone does not answer. What must never be missing goes out all the same, the rest asks again later.
            for request in waiting.values where NoticePlan.Kind(id: request.identifier).tier == .reserved {
                _ = forget(request.identifier)
                register(remaining(request, now: now))
            }
            save()
            return tell()
        }
        let held = Set(pending.map(\.identifier))
        var all: [String: UNNotificationRequest] = [:]
        for request in pending { all[request.identifier] = request }
        // A changed wish that waits stands for the one the phone still holds.
        for (id, request) in waiting { all[id] = request }

        let wishes = all.values.map { Self.wish($0, now: now) }
        // One the phone still lists though it cannot come any more takes a place until the phone drops it.
        let stale = wishes.filter { waiting[$0.id] == nil && $0.when.next(after: now, calendar: calendar) == nil }.count
        let outcome = NoticePlan.plan(wishes, now: now, calendar: calendar, places: NoticePlan.places - stale)

        var takenBack: [String] = []
        for id in outcome.wait where held.contains(id) {
            takenBack.append(id)
            if waiting[id] == nil, let request = all[id] { hold(request) }
        }
        for id in outcome.gone where forget(id) && held.contains(id) { takenBack.append(id) }
        // Room first, then the ones that take it.
        if !takenBack.isEmpty { center.removePendingNotificationRequests(withIdentifiers: takenBack) }
        registered = held.subtracting(takenBack)
        for id in outcome.register {
            guard let request = waiting[id] else { continue }
            _ = forget(id)
            register(remaining(request, now: now))
        }
        save()
        tell()
    }

    private func register(_ request: UNNotificationRequest) {
        if request.trigger != nil { registered?.insert(request.identifier) }
        center.add(request) { error in
            guard let error else { return }
            self.queue.async { self.refused(request, error: error) }
        }
    }

    /// The phone did not take it. What the wearer set waits and is offered again; without the permission nothing can
    /// come and the switch says so itself.
    private func refused(_ request: UNNotificationRequest, error: Error) {
        let id = request.identifier
        guard request.trigger != nil, registered?.contains(id) ?? true, waiting[id] == nil else { return }
        registered?.remove(id)
        guard (error as? UNError)?.code != .notificationsNotAllowed,
              NoticePlan.Kind(id: id).tier < .suggestion else { return }
        hold(request)
        save()
        tell()
    }

    /// Writes down which kinds the wearer must be told about (`NoticeWaitingLine`).
    private func tell() {
        let now = Self.now
        let kinds = NoticePlan.toTell(waiting: waiting.values.map { Self.wish($0, now: now) }, now: now)
        let words = kinds.map(\.rawValue).joined(separator: ",")
        DispatchQueue.main.async {
            guard UserDefaults.standard.string(forKey: NotificationQueue.untakenKey) ?? "" != words else { return }
            UserDefaults.standard.set(words, forKey: NotificationQueue.untakenKey)
        }
    }

    // MARK: - Times

    private static var now: Int { Int(Date().timeIntervalSince1970) }

    /// The request with its time: one counted in seconds carries its instant, and a suggestion of the app that would
    /// come too close to another, or inside the quiet hours, comes later (`NoticePlan.place`).
    private func timed(_ request: UNNotificationRequest, now: Int) -> UNNotificationRequest {
        let id = request.identifier
        let trigger = request.trigger
        let counted = (trigger as? UNTimeIntervalNotificationTrigger).map { now + Int($0.timeInterval.rounded()) }
        if NoticePlan.Kind(id: id).tier == .suggestion, trigger?.repeats != true {
            let wanted: Int?
            if let counted {
                wanted = counted
            } else if trigger == nil {
                wanted = now
            } else {
                wanted = Self.when(request).flatMap { $0.next(after: now, calendar: .current) }
            }
            // A time already past never comes, as before.
            guard let wanted else { return request }
            let placing = NoticePlan.place(id, at: wanted, now: now, placed: placed) { QuietHoursReader.quietEnd(at: $0) }
            placed = placing.placed
            savePlaced()
            if placing.at > wanted { return counting(request, to: placing.at, now: now) }
        }
        guard let counted, let trigger else { return request }
        return Self.copy(request, at: counted, trigger: trigger)
    }

    /// One that waited and was counted in seconds counts what is left.
    private func remaining(_ request: UNNotificationRequest, now: Int) -> UNNotificationRequest {
        guard request.trigger is UNTimeIntervalNotificationTrigger,
              let at = request.content.userInfo[Self.atKey] as? Int else { return request }
        return counting(request, to: at, now: now)
    }

    private func counting(_ request: UNNotificationRequest, to at: Int, now: Int) -> UNNotificationRequest {
        let seconds = TimeInterval(max(1, at - now))
        return Self.copy(request, at: at, trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
    }

    private static func copy(_ request: UNNotificationRequest, at: Int, trigger: UNNotificationTrigger) -> UNNotificationRequest {
        guard let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return request }
        content.userInfo[atKey] = at
        return UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger)
    }

    /// When a request comes, nil when it does not say (one counted in seconds that an older version planned).
    static func when(_ request: UNNotificationRequest) -> NoticePlan.When? {
        if request.trigger is UNTimeIntervalNotificationTrigger {
            return (request.content.userInfo[atKey] as? Int).map { NoticePlan.When.at($0) }
        }
        guard let calendar = request.trigger as? UNCalendarNotificationTrigger else { return nil }
        let parts = calendar.dateComponents
        guard let hour = parts.hour, let minute = parts.minute else { return nil }
        if calendar.repeats {
            guard let weekday = parts.weekday else { return .daily(hour: hour, minute: minute) }
            return .weekly(weekday: weekday, hour: hour, minute: minute)
        }
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return .wall(year: year, month: month, day: day, hour: hour, minute: minute)
    }

    /// One that does not say when it comes counts as the nearest, so it keeps its place.
    static func wish(_ request: UNNotificationRequest, now: Int) -> NoticePlan.Wish {
        NoticePlan.Wish(id: request.identifier, when: when(request) ?? .at(now + 1))
    }

    // MARK: - The phone's list

    private final class Answer: @unchecked Sendable { var requests: [UNNotificationRequest] = [] }

    /// Nil when the phone does not answer in time.
    private func pendingRequests() -> [UNNotificationRequest]? {
        let answer = Answer()
        let done = DispatchSemaphore(value: 0)
        center.getPendingNotificationRequests { requests in
            answer.requests = requests
            done.signal()
        }
        return done.wait(timeout: .now() + 5) == .success ? answer.requests : nil
    }

    // MARK: - What waits

    private func hold(_ request: UNNotificationRequest) {
        waiting[request.identifier] = request
        archived[request.identifier] = try? NSKeyedArchiver.archivedData(withRootObject: request, requiringSecureCoding: true)
    }

    /// True when it waited.
    private func forget(_ id: String) -> Bool {
        archived[id] = nil
        return waiting.removeValue(forKey: id) != nil
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        placed = UserDefaults.standard.dictionary(forKey: Self.placedKey) as? [String: Int] ?? [:]
        archived = UserDefaults.standard.dictionary(forKey: Self.waitingKey) as? [String: Data] ?? [:]
        for (id, data) in archived {
            waiting[id] = try? NSKeyedUnarchiver.unarchivedObject(ofClass: UNNotificationRequest.self, from: data)
        }
    }

    private func save() {
        if archived.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.waitingKey)
        } else {
            UserDefaults.standard.set(archived, forKey: Self.waitingKey)
        }
    }

    private func savePlaced() { UserDefaults.standard.set(placed, forKey: Self.placedKey) }
}
#endif
