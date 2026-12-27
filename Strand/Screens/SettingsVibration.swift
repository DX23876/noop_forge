#if os(iOS)
import SwiftUI
import StrandDesign

/// Settings › Appearance › Touch: how strongly the phone answers a touch. A choice is felt at once, and "Try it"
/// plays the same few words again. The strap's alarms and buzzes are not touched by it.
struct VibrationChoice: View {
    @AppStorage(StrandHapticLevel.storageKey) private var raw = ""

    var body: some View {
        SettingsFold(icon: SettingsIcon("iphone.radiowaves.left.and.right", hue: .blue), title: "Vibration when you tap", value: Self.name(level)) {
            VStack(alignment: .leading, spacing: NoopMetrics.space3) {
                Text("How this phone answers a touch. Subtle leaves out the small ticks while you drag. The alarms and buzzes of your strap stay as they are.")
                    .settingsCaption()
                SettingsSegments(options: [StrandHapticLevel.off, .subtle, .full].map { ($0, Self.name($0)) },
                                 selection: Binding(get: { level }, set: { raw = $0.rawValue; Self.sample() }))
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text("Vibration when you tap"))
            }
            Button { Self.sample() } label: {
                Text("Try it").frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
            .tint(StrandPalette.accent)
            .disabled(level == .off)
        }
    }

    private var level: StrandHapticLevel { StrandHapticLevel(stored: raw) }

    private static func name(_ level: StrandHapticLevel) -> Text {
        switch level {
        case .off: return Text("Off")
        case .subtle: return Text("Subtle")
        case .full: return Text("Full")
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
