import Foundation

/// How far the download of a longer strap backlog has come, for the pages that show a running sync.
///
/// It only observes: the caller reports what the strap sent anyway and nothing here reaches the strap. Every value it
/// shows has to be carried by that data, otherwise the sync stays without a number.
///
/// What the counters mean (docs/PROTOCOL.md, `DataRange`):
/// - A full data range reply names the ring's write page, the acknowledged page and the capacity. The difference is the
///   backlog in pages. A WHOOP 4.0 is asked once per link, a 5.0/MG by Android at every offload and by the iPhone and
///   the Mac never, so there the time of the records has to serve.
/// - The token at the end of a chunk is a page on the same ring. That is documented for the 5.0/MG and only likely for
///   the 4.0, so a token counts only while it moves the way the backlog allows. A few that do not, and the pages are
///   given up for this link.
///
/// Progress is measured in legs. Each range reply, and each new link, starts one that covers what is left of the
/// backlog, on top of what was reached before. So the figure never falls and never jumps, however much the strap has
/// recorded in the meantime. The end is the strap's to say: until then the figure stops at 99.
///
/// A pure state machine like `StrapClockExchange`: the iPhone and the Mac hold it, Android hands it back and forth as
/// text (`strap.catchUp`), and both keep it over a restart.
public struct HistoryCatchUp: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case whoop4, whoop5

        /// Pages an hour of recording fills: ten records of a second each on a 4.0, fifteen on a 5.0/MG.
        var pagesPerHour: Double { self == .whoop4 ? 360 : 240 }
    }

    /// What a page shows while a longer backlog loads.
    public struct Readout: Codable, Equatable, Sendable {
        /// 0 to 99; nil while nothing trustworthy says how far it is.
        public var percent: Int?
        /// The newest stored record, in unix seconds.
        public var reachedUnix: Int?
        /// Measured from this sync's own speed and rounded; nil until there is enough of it.
        public var minutesLeft: Int?

        public init(percent: Int? = nil, reachedUnix: Int? = nil, minutesLeft: Int? = nil) {
            self.percent = percent
            self.reachedUnix = reachedUnix
            self.minutesLeft = minutesLeft
        }

        /// A download at 40 percent for a photo of the pages (`--demo-catchup`, `demo_catchup`), loaded up to 3:10 at night.
        public static func demo(now: Date, calendar: Calendar = .current) -> Readout {
            let midnight = calendar.startOfDay(for: now)
            let tonight = midnight.addingTimeInterval(3 * 3600 + 600)
            let reached = tonight <= now ? tonight : tonight.addingTimeInterval(-86_400)
            return Readout(percent: 40, reachedUnix: Int(reached.timeIntervalSince1970), minutesLeft: 25)
        }
    }

    /// How an offload ended.
    public enum End: String, Codable, Sendable {
        /// The strap said it has no more, and everything it sent is stored.
        case complete
        /// The strap fell silent, with everything it sent stored. A 4.0 ends whole nights this way, so it counts as
        /// the end when the count agrees.
        case quiet
        /// Cut off, or something could not be stored.
        case broken
    }

    // MARK: Limits. Chosen, not measured, except where a line says otherwise.

    /// From this much recording on a sync says how far it is; below it stays as quiet as it always was.
    static let longFrom: Double = 2 * 3600
    /// A token this far behind the start is a chunk that was under way when the range was read, not nonsense.
    static let lateTokens = 64
    static let tokenSlack = 32.0
    static let oddLimit = 3
    /// Chunks in a row without the token moving; a chunk fills at least a page.
    static let stillLimit = 20
    /// The strap says it is done with up to six pages left (seen in captures); twice that counts as finished.
    static let pagesLeftOver = 12.0
    static let secondsLeftOver = 300
    /// The records of one link come oldest first. One that falls back further than this says they do not.
    static let orderSlack = 3600
    static let paceWindow: Double = 300
    static let paceFrom: Double = 60
    static let paceChunks = 5
    static let paceGap: Double = 60
    static let earliest = 1_700_000_000

    // MARK: State

    enum Measure: Codable, Equatable, Sendable {
        case pages(start: Int, total: Int, capacity: Int)
        case time(start: Int, end: Int)
    }

    struct Leg: Codable, Equatable, Sendable {
        var measure: Measure
        /// The fraction reached before this leg.
        var base: Double
        var began: Double
        /// 0 to 1 of this leg.
        var done: Double = 0

        /// The recording this leg covers, in seconds.
        func length(_ kind: Kind) -> Double {
            switch measure {
            case .pages(_, let total, _): return Double(total) / kind.pagesPerHour * 3600
            case .time(let start, let end): return Double(end - start)
            }
        }

        var isPages: Bool {
            if case .pages = measure { return true }
            return false
        }
    }

    struct Sample: Codable, Equatable, Sendable {
        var at: Double
        /// Recording still to load, in seconds.
        var left: Double
    }

    private(set) var strap = ""
    private(set) var kind = Kind.whoop4
    /// An offload is running on this link.
    private(set) var running = false
    /// A longer backlog is being loaded; it stays true over a lost link and a restart.
    private(set) var long = false
    private(set) var fraction = 0.0
    private(set) var reached: Int?
    /// The backlog's length when it was first seen, in seconds of recording.
    private(set) var length = 0.0
    private(set) var lastActivity = 0.0
    private(set) var leg: Leg?

    // Of this link only.
    private(set) var chunks = 0
    private(set) var linkNewest: Int?
    private(set) var unordered = false
    private(set) var oddTokens = 0
    private(set) var stillTokens = 0
    private(set) var emptyEnds = 0
    /// Chunks arrive and nothing measures them.
    private(set) var blind = false
    private(set) var pace: [Sample] = []

    public init() {}

    /// What an earlier run of the app kept. It has no link yet, whatever it had then.
    public init(stored: String?) {
        self = stored.flatMap { try? JSONDecoder().decode(HistoryCatchUp.self, from: Data($0.utf8)) } ?? HistoryCatchUp()
        linkLost()
    }

    /// The state as text, to be kept and handed back.
    public var stored: String {
        (try? JSONEncoder().encode(self)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    // MARK: Events

    /// An offload started.
    public mutating func began(strap: String, kind: Kind, now: Double) {
        meet(strap: strap, kind: kind, now: now)
        running = true
    }

    /// The strap's data range, from a complete and checked reply.
    public mutating func range(strap: String, kind: Kind, acked: Int, behind: Int, capacity: Int, now: Double) {
        meet(strap: strap, kind: kind, now: now)
        guard capacity > 0, (0..<capacity).contains(acked), (0...capacity).contains(behind) else { return }
        oddTokens = 0
        stillTokens = 0
        let waiting = Double(behind) / kind.pagesPerHour * 3600
        startIfNew(waiting: waiting, now: now)
        setLeg(.pages(start: acked, total: behind, capacity: capacity), now: now)
    }

    /// A chunk is stored and acknowledged. `newest` is the time of its newest record, nil when it held none.
    public mutating func chunk(token: UInt32, newest: Int?, now: Double) {
        guard running else { return }
        if now - lastActivity > Self.paceGap { pace = [] }
        chunks += 1
        lastActivity = now
        let time = newest.flatMap { $0 >= Self.earliest && Double($0) <= now + 300 ? $0 : nil }
        let before = linkNewest
        if let time {
            if let before, time < before - Self.orderSlack { unordered = true }
            linkNewest = max(before ?? time, time)
            if long { reached = max(reached ?? time, time) }
        }
        if leg?.isPages == true { count(token: token, now: now) }
        if leg == nil { startTimeLeg(from: time, after: before, now: now) }
        if case .time(let start, let end)? = leg?.measure {
            if unordered { leg = nil } else if let linkNewest {
                advance(Double(linkNewest - start) / Double(max(1, end - start)))
            }
        }
        blind = leg == nil
        measurePace(now: now)
    }

    /// The offload ended; `rows` is what this session stored.
    public mutating func ended(_ end: End, rows: Int, now: Double) {
        guard running else { return }
        running = false
        guard end != .broken else { return }
        // The strap can end an offload in slices and send the next one right after, so its word alone is not the end
        // of the backlog. Nothing left in the count is, or a slice that brought nothing, twice when the count disagrees.
        let saysDone = end == .complete && rows == 0
        emptyEnds = saysDone ? emptyEnds + 1 : 0
        let nothingLeft: Bool
        switch leg?.measure {
        case .pages(_, let total, _)?:
            nothingLeft = Double(total) * (1 - (leg?.done ?? 0)) <= Self.pagesLeftOver
        default:
            nothingLeft = saysDone || reached.map { now - Double($0) <= Double(Self.secondsLeftOver) } ?? false
        }
        guard nothingLeft || emptyEnds >= 2 else { return }
        let (strap, kind) = (self.strap, self.kind)
        self = HistoryCatchUp()
        self.strap = strap
        self.kind = kind
        lastActivity = now
    }

    /// The link is gone, or the app starts anew: what was reached stays, what belonged to the link goes.
    public mutating func linkLost() {
        running = false
        leg = nil
        chunks = 0
        linkNewest = nil
        unordered = false
        oddTokens = 0
        stillTokens = 0
        emptyEnds = 0
        blind = false
        pace = []
    }

    // MARK: Reading

    /// nil unless a longer backlog is loading right now.
    public var readout: Readout? { running ? standing : nil }

    /// Where a longer backlog stands that is not all here yet, also between two slices of it. nil without one.
    public var standing: Readout? {
        guard long else { return nil }
        // Rounded down; the small addition keeps 0.29 from reading as 28.
        let percent = min(99, max(0, Int((fraction * 100 + 1e-6).rounded(.down))))
        return Readout(percent: blind ? nil : percent,
                       reachedUnix: unordered ? nil : reached,
                       minutesLeft: blind ? nil : minutesLeft)
    }

    var minutesLeft: Int? {
        guard chunks >= Self.paceChunks, let first = pace.first, let last = pace.last,
              last.at - first.at >= Self.paceFrom, first.left > last.left else { return nil }
        let perSecond = (first.left - last.left) / (last.at - first.at)
        return Self.rounded(minutes: last.left / perSecond / 60)
    }

    /// Fine near the end, coarse far from it: a figure that is off by a tenth must not look exact.
    static func rounded(minutes: Double) -> Int? {
        guard minutes.isFinite, minutes >= 0, minutes <= 48 * 60 else { return nil }
        if minutes < 10 { return max(2, Int(minutes.rounded(.up))) }
        if minutes < 57.5 { return Int((minutes / 5).rounded()) * 5 }
        if minutes < 105 { return Int((minutes / 10).rounded()) * 10 }
        return Int((minutes / 60).rounded()) * 60
    }

    // MARK: Steps

    /// The same strap goes on where it was, unless so long has passed that this is another backlog.
    private mutating func meet(strap: String, kind: Kind, now: Double) {
        let pause = now - lastActivity
        let other = strap != self.strap || kind != self.kind
        let stale = long && (pause >= max(Self.longFrom, length / 2) || pause < -3600)
        guard other || stale else { return }
        let wasRunning = running && !other
        self = HistoryCatchUp()
        self.strap = strap
        self.kind = kind
        running = wasRunning
        lastActivity = now
    }

    private mutating func startIfNew(waiting: Double, now: Double) {
        // In the middle of a download a larger count is the same backlog counted another way.
        if long, waiting <= length * 1.5 || chunks > 0 { return }
        guard waiting >= Self.longFrom else { return }
        long = true
        fraction = 0
        reached = nil
        length = waiting
        lastActivity = now
    }

    private mutating func setLeg(_ measure: Measure, now: Double) {
        let next = Leg(measure: measure, base: fraction, began: now)
        // The amount left means the same in two legs of one kind, so the speed measured so far stays good.
        if leg?.isPages != next.isPages { pace = [] }
        leg = next
        blind = false
    }

    private mutating func advance(_ done: Double) {
        guard var leg else { return }
        leg.done = min(1, max(leg.done, done))
        self.leg = leg
        fraction = max(fraction, leg.base + (1 - leg.base) * leg.done)
    }

    private mutating func count(token: UInt32, now: Double) {
        guard let leg, case .pages(let start, let total, let capacity) = leg.measure, token != .max else { return }
        let page = Int(token)
        guard page < capacity else { odd(); return }
        let ahead = (page - start + capacity) % capacity
        if capacity - ahead <= Self.lateTokens { still(); return }
        // What the strap records meanwhile is loaded in the same go, so the token may pass the first count by that much.
        let recorded = max(0, now - leg.began) / 3600 * kind.pagesPerHour * 2
        guard Double(ahead) <= Double(total) + Self.tokenSlack + recorded else { odd(); return }
        oddTokens = 0
        guard total > 0 else { return }
        let done = Double(ahead) / Double(total)
        guard done > leg.done || leg.done >= 1 else { still(); return }
        stillTokens = 0
        advance(done)
    }

    private mutating func still() {
        stillTokens += 1
        if stillTokens >= Self.stillLimit { refusePages() }
    }

    private mutating func odd() {
        oddTokens += 1
        if oddTokens >= Self.oddLimit { refusePages() }
    }

    private mutating func refusePages() {
        leg = nil
        pace = []
    }

    /// Without pages the records' own time measures: from the first one of this link to now.
    private mutating func startTimeLeg(from time: Int?, after before: Int?, now: Double) {
        guard let time, !unordered else { return }
        let waiting = now - Double(time)
        if !long {
            // One old chunk is no backlog: the second has to follow it and still be old.
            guard let before, time >= before, waiting >= Self.longFrom else { return }
            startIfNew(waiting: now - Double(before), now: now)
            reached = time
            setLeg(.time(start: before, end: Int(now)), now: now)
            return
        }
        guard waiting > 0 else { return }
        startIfNew(waiting: waiting, now: now)
        reached = max(reached ?? time, time)
        setLeg(.time(start: time, end: Int(now)), now: now)
    }

    private mutating func measurePace(now: Double) {
        guard long, let leg else { return }
        let left = leg.length(kind) * (1 - leg.done)
        // One sample in five seconds is enough; the last one always is the newest.
        if pace.count > 1, now - pace[pace.count - 2].at < 5 { pace.removeLast() }
        pace.append(Sample(at: now, left: left))
        pace.removeAll { now - $0.at > Self.paceWindow }
    }
}
