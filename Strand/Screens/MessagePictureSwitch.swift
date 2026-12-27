import SwiftUI
import StrandDesign

/// "With a picture" for the message of the morning and the weekly review (`MessagePicture`), among the alerts. Off until it is turned on:
/// a notification is seen on the lock screen, by others too.
///
/// Analysis migration required: no.
struct MessagePictureSwitch: View {
    @AppStorage(MessagePicture.key) private var isOn = false

    var body: some View {
        if PageReady.figure {
            Toggle(isOn: $isOn) {
                SettingsRowLabel(icon: SettingsIcon("photo", hue: .cyan), title: Text("With a picture"),
                                 caption: Text("The morning summary shows your night and the weekly review your week. The picture can be seen on the lock screen."))
            }
            .toggleStyle(.switch)
            .tint(ThemeControlChrome.controlTint(StrandPalette.chargeColor))
        }
    }
}
