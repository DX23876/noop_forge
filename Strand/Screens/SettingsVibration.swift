#if os(iOS)
import SwiftUI
import StrandDesign

/// Settings › Appearance › Vibration: how strongly the phone answers a touch. A choice is felt at once, and "Try it"
/// plays the same few words again. The strap's alarms and buzzes are not touched by it.
struct VibrationChoice: View {
    @AppStorage(StrandHapticLevel.storageKey) private var raw = ""

    var body: some View {
        SettingsListGroup(title: "Vibration") {
            SettingsChoiceRow(icon: SettingsIcon("iphone.radiowaves.left.and.right", hue: .orange), title: "When you touch something",
                              info: Text("How this phone answers a touch. Subtle leaves out the small ticks while you drag. The alarms and buzzes of your strap stay as they are."),
                              options: [(.off, Text("Off")), (.subtle, Text("Subtle")), (.full, Text("Full"))],
                              selection: Binding(get: { StrandHapticLevel(stored: raw) }, set: { raw = $0.rawValue; Self.sample() })) {
                EmptyView()
            }
            Button { Self.sample() } label: {
                Text("Try it").frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
            }
            .tint(StrandPalette.accent)
            .disabled(StrandHapticLevel(stored: raw) == .off)
        }
    }

    /// A hold that takes, three ticks and a landing: at Subtle the ticks stay out.
    private static func sample() {
        for (delay, haptic) in [(0, StrandHaptic.engage), (180, .tick), (270, .tick), (360, .tick), (560, .commit)] {
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(delay)) { haptic.play() }
        }
    }
}
#endif
