// i18n: data (catalogue phrases; English and German stand in docs/fork/handoff/core-training-care-strings.md until the catalogue has them)
import Foundation

/// The words of the connection help. The three Bluetooth reasons and their steps have theirs in `StrapRadioText` already, so they answer nil here.
public enum StrapHelpText {
    /// What is wrong, as far as the app knows. It names a likely cause as likely.
    public static func reason(_ r: StrapHelp.Reason) -> CatalogPhrase? {
        switch r {
        case .bluetoothOff, .bluetoothNotAllowed, .bluetoothUnsupported: return nil
        case .empty: return CatalogPhrase("strapHelp.reason.empty", "Your strap was almost empty the last time it was connected.")
        case .outOfRange: return CatalogPhrase("strapHelp.reason.outOfRange", "Your phone cannot find the strap right now.")
        case .heldElsewhere: return CatalogPhrase("strapHelp.reason.heldElsewhere", "Your strap refuses to pair. Another app or phone is probably using it.")
        case .pairingNow: return CatalogPhrase("strapHelp.reason.pairingNow", "Your strap and your phone are pairing. Keep them close together.")
        case .pairingLost: return CatalogPhrase("strapHelp.reason.pairingLost", "Your strap and your phone no longer know each other. They need to be paired again.")
        case .noAnswer: return CatalogPhrase("strapHelp.reason.noAnswer", "Your strap does not answer when the app wants its stored data.")
        case .keepsDropping: return CatalogPhrase("strapHelp.reason.keepsDropping", "The connection keeps breaking off before your data arrives.")
        case .noHistory: return CatalogPhrase("strapHelp.reason.noHistory", "Your strap is connected but sends no stored data.")
        case .clockWrong: return CatalogPhrase("strapHelp.reason.clockWrong", "The clock in your strap is wrong, so it stores nothing.")
        case .locked: return CatalogPhrase("strapHelp.reason.locked", "Your strap is locked and keeps its stored data.")
        }
    }

    public static func title(_ s: StrapHelp.Step) -> CatalogPhrase? {
        switch s {
        case .allowBluetooth, .turnOnBluetooth: return nil
        case .comeClose: return CatalogPhrase("strapHelp.comeClose", "Hold your phone next to the strap")
        case .reconnect: return CatalogPhrase("strapHelp.reconnect", "Connect again")
        case .closeOtherApps: return CatalogPhrase("strapHelp.closeOtherApps", "Close other apps that use the strap")
        case .charge: return CatalogPhrase("strapHelp.charge", "Charge the strap")
        case .chargeFull: return CatalogPhrase("strapHelp.chargeFull", "Charge the strap to 100%")
        case .keepAlive: return CatalogPhrase("strapHelp.keepAlive", "Let the app run in the background")
        case .toggleBluetooth: return CatalogPhrase("strapHelp.toggleBluetooth", "Turn Bluetooth off and on")
        case .restartPhone: return CatalogPhrase("strapHelp.restartPhone", "Restart your phone")
        case .forgetOnPhone: return CatalogPhrase("strapHelp.forgetOnPhone", "Remove the old pairing")
        case .pairingMode: return CatalogPhrase("strapHelp.pairingMode", "Pair the strap again")
        case .restartStrap: return CatalogPhrase("strapHelp.restartStrap", "Restart the strap")
        case .unlock: return CatalogPhrase("strapHelp.unlock", "See what you can do")
        }
    }

    public static func detail(_ s: StrapHelp.Step, host: StrapHelp.Host) -> CatalogPhrase? {
        switch s {
        case .allowBluetooth, .turnOnBluetooth: return nil
        case .comeClose: return CatalogPhrase("strapHelp.comeClose.how", "Keep both within an arm's length for a minute and leave the app open.")
        case .reconnect: return CatalogPhrase("strapHelp.reconnect.how", "Then keep the phone close for a few minutes. Your oldest data comes first.")
        case .closeOtherApps: return CatalogPhrase("strapHelp.closeOtherApps.how", "The strap talks to one app at a time. Think of a second phone or tablet too, and turn off Bluetooth there.")
        case .charge: return CatalogPhrase("strapHelp.charge.how", "Half an hour is enough to find out if this was the reason.")
        case .chargeFull: return CatalogPhrase("strapHelp.chargeFull.how", "Only then does its clock start again. Connect it while it is full.")
        case .keepAlive: return CatalogPhrase("strapHelp.keepAlive.how", "Your phone ends apps it thinks you do not need. Exempt this one from battery saving.")
        case .toggleBluetooth: return CatalogPhrase("strapHelp.toggleBluetooth.how", "Wait ten seconds in between. Other devices connect again by themselves.")
        case .restartPhone: return CatalogPhrase("strapHelp.restartPhone.how", "This also clears connections that got stuck.")
        case .forgetOnPhone:
            switch host {
            case .iPhone: return CatalogPhrase("strapHelp.forgetOnPhone.how.iPhone", "Open Settings, Bluetooth, tap the i beside your strap and choose Forget This Device. If it is not listed, this is done.")
            case .mac: return CatalogPhrase("strapHelp.forgetOnPhone.how.mac", "Open System Settings, Bluetooth, and forget your strap. If it is not listed, this is done.")
            case .android, .androidLocation: return CatalogPhrase("strapHelp.forgetOnPhone.how.android", "Open the Bluetooth settings, tap the gear beside your strap and choose Forget. If it is not listed, this is done.")
            }
        case .pairingMode: return CatalogPhrase("strapHelp.pairingMode.how", "Tap the strap again and again until its lights flash blue. Then connect it here.")
        case .restartStrap: return CatalogPhrase("strapHelp.restartStrap.how", "You find this under Devices. What it has stored is kept.")
        case .unlock: return CatalogPhrase("strapHelp.unlock.how", "Connecting again does not help with this.")
        }
    }

    /// When every step is done and it still does not work.
    public static let nothingHelped = CatalogPhrase("strapHelp.nothingHelped", "None of this helped? Send a report in Settings, under Help. The strap log in it shows what went wrong.")
}
