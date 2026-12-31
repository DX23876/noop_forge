import Foundation

/// Whether a connected WHOOP 5.0/MG gives its stored history to NOOP, from what the strap itself said.
///
/// Four facts, strongest first: stored history that really arrived, the lock state in the strap's revision-3
/// hello (`HelloLockState`), an offload that answered but banked nothing twice in a row, and the firmware
/// version. The hello's word is never enough on its own: a strap whose night had just come over said "locked"
/// and the app told its wearer that nothing would arrive (tester report, 2026-12-28). The version alone
/// proves nothing (a strap freed with a lock bypass reports a stock-looking version), so it only raises
/// a caution before the stronger facts arrive. One resolver for every screen that states it, so the
/// pairing step, the Devices card and Today can never disagree.
public enum StrapHistoryAccess: String, Equatable, Sendable {
    /// The strap says it is locked and handed over nothing when asked: its history stays on the strap.
    case locked = "locked"
    /// The strap answered offloads but sent no history, twice in a row.
    case heldBack = "held_back"
    /// The firmware is one that can lock, or the strap says it is locked and has not been asked for its history yet.
    case mayLock = "may_lock"
    /// Nothing to warn about: unlocked, an older firmware, or not a 5/MG.
    case open = "open"

    /// Firmware 50.43 and later can hold the history back.
    static func firmwareCanLock(_ version: String?) -> Bool {
        guard let parts = version?.split(separator: ".").compactMap({ Int($0) }), parts.count >= 2 else { return false }
        return parts[0] == 50 && parts[1] >= 43
    }

    /// How long history that arrived proves the strap open, seconds. A day and a half: a strap worn daily hands
    /// something over within it, and one that locks later is still named soon after.
    static let arrivalProves = 36 * 3_600

    /// - Parameters:
    ///   - lockState: the decoded hello lock state ("locked", "unlocked", "not_initialised"), nil when none.
    ///   - historyEmpty: the empty-offload streak crossed its threshold.
    ///   - firmware: the strap's firmware version, nil when not yet read.
    ///   - arrivedAt: when this strap last handed over stored records (unix seconds), nil when it never did.
    ///   - asked: an offload ended on this link, with or without records.
    ///   - now: the caller's clock, unix seconds.
    public static func assess(isWhoop5: Bool, lockState: String?, historyEmpty: Bool, firmware: String?,
                              arrivedAt: Int?, asked: Bool, now: Int) -> StrapHistoryAccess {
        guard isWhoop5 else { return .open }
        if let arrivedAt, now - arrivedAt <= arrivalProves { return historyEmpty ? .heldBack : .open }
        // A firmware from before the lock cannot hold anything back, whatever its hello says: a 5.0 on 50.42 called itself
        // locked right after a full sync (tester, 2026-12-31). Without a version the hello's word is weighed as before.
        let believed = firmware == nil || firmwareCanLock(firmware) ? lockState : nil
        switch believed {
        case "locked": return asked || historyEmpty ? .locked : .mayLock
        case "unlocked": return historyEmpty ? .heldBack : .open
        default: break
        }
        if historyEmpty { return .heldBack }
        return firmwareCanLock(firmware) ? .mayLock : .open
    }

    /// The public page that explains the firmware and what can be done about it.
    public static let helpURL = URL(string: "https://dx23876.github.io/forge/firmware/")!
}
