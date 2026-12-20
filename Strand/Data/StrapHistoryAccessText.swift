import SwiftUI
import StrandCore
import StrandDesign

/// The words for `StrapHistoryAccess`, the one resolver behind the pairing step, the Devices card and
/// Today. Twin of the Android `R.string.strap_access_*`.
extension StrapHistoryAccess {
    /// Resolves the access state from the live link, so every screen reads it the same way.
    @MainActor static func current(_ live: LiveState, isWhoop5: Bool) -> StrapHistoryAccess {
        guard live.connected || live.strapLockState != nil else { return .open }
        return assess(isWhoop5: isWhoop5, lockState: live.strapLockState,
                      historyEmpty: live.historySyncExperimental, firmware: live.strapFirmware)
    }

    var title: String? {
        switch self {
        case .locked: return String(localized: "Your strap is locked")
        case .heldBack: return String(localized: "Your strap sends no history")
        case .mayLock: return String(localized: "This firmware can lock your strap")
        case .open: return nil
        }
    }

    var detail: String? {
        switch self {
        case .heldBack:
            return String(localized: "Two offloads in a row brought no history. A strap whose clock was never set, or whose firmware holds the history back, does this. Live heart rate still works while your phone is near.")
        case .locked:
            return String(localized: "Its firmware keeps the stored data for the official app. Live heart rate, HRV and Effort still work while your phone is near, and Forge finds your nights from them. Steps, skin temperature, blood oxygen and anything recorded while the phone was away are missing.")
        case .mayLock:
            return String(localized: "Firmware 50.43 and later can keep the stored data for the official app. Forge checks this in the first minutes after connecting.")
        case .open:
            return nil
        }
    }
}

/// A calm note with the title, the paragraph and the link to the firmware page. Draws nothing when the
/// strap gives its history.
struct StrapHistoryAccessNote: View {
    let access: StrapHistoryAccess

    var body: some View {
        if let title = access.title, let detail = access.detail {
            VStack(alignment: .leading, spacing: NoopMetrics.space2) {
                Label(title, systemImage: access == .locked ? "lock.fill" : access == .heldBack ? "exclamationmark.triangle.fill" : "info.circle.fill")
                    .font(StrandFont.subhead.weight(.semibold))
                    .foregroundStyle(access == .mayLock ? StrandPalette.textPrimary : StrandPalette.statusWarningForeground)
                Text(access == .locked ? detail + " " + String(localized: "Strap Lab (straplab.org) can unlock it.") : detail)
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Link(String(localized: "What you can do"), destination: StrapHistoryAccess.helpURL)
                    .font(StrandFont.footnote.weight(.semibold))
            }
            .accessibilityElement(children: .combine)
        }
    }
}
