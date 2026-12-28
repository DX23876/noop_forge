/// Do a strap's beat intervals fit the heart rate it sends with them? For straps whose packets carry no skin contact
/// flag. Diagnostic only: it says what does not fit, nothing is dropped, and early heart beats look the same.
/// `BeatPlausibility.kt` is the Android copy.
public struct BeatPlausibility: Sendable {
    /// Packets looked back over, about half a minute.
    public static let window = 30
    static let beatsNeeded = 3

    private var short: [Int] = []
    private var reported = false

    public init() {}

    /// Under 60 % of the interval the heart rate stands for.
    static func tooShort(rrMs: Int, bpm: Int) -> Bool { bpm > 0 && rrMs * bpm < 36_000 }

    /// The line to log when enough beats do not fit, once until a whole window fits again.
    public mutating func packet(bpm: Int, rrMs: [Int]) -> String? {
        short.append(rrMs.filter { Self.tooShort(rrMs: $0, bpm: bpm) }.count)
        if short.count > Self.window { short.removeFirst() }
        let n = short.reduce(0, +)
        if n == 0 { reported = false }
        guard n >= Self.beatsNeeded, !reported else { return nil }
        reported = true
        return "\(n) beats in the last \(short.count) packets are far shorter than the heart rate sent with them "
            + "(\(bpm) bpm). No skin contact flag from this strap: it may be loose or off the body, or these are early beats"
    }
}
