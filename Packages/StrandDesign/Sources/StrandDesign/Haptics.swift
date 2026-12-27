import SwiftUI
#if os(watchOS)
import WatchKit
#elseif canImport(UIKit)
import UIKit
#endif

// MARK: - Strand Haptics (the tactile sibling of the Motion tokens)
//
// One tasteful tactile vocabulary shared across the app, mirroring StrandMotion. iOS fires
// the Taptic engine; macOS is a no-op. Keep it SPARSE — confirmations and state landings
// only, never per-keystroke or per-frame. The system already honours the user's
// Settings ▸ Sounds & Haptics master switch.
//
// Six words name what a touch means: `engage`, `tick`, `edge`, `commit`, `success`, `warning` (Android `ForgeHaptic`,
// the same names). `StrandHapticLevel` decides which of them are felt.

/// How much the app vibrates. The level is stored under `storageKey`; full until something sets it.
public enum StrandHapticLevel: String, CaseIterable, Sendable {
    case off
    /// Everything but the ticks of a value being dragged.
    case subtle
    case full

    public static let storageKey = "haptics.level"

    /// The stored level; missing or unknown is full.
    public init(stored raw: String?) { self = raw.flatMap(StrandHapticLevel.init(rawValue:)) ?? .full }

    public static var current: StrandHapticLevel {
        StrandHapticLevel(stored: UserDefaults.standard.string(forKey: storageKey))
    }

    /// Whether `haptic` is felt at this level.
    public func plays(_ haptic: StrandHaptic) -> Bool {
        switch self {
        case .off: return false
        case .subtle: return haptic != .tick
        case .full: return true
        }
    }
}

public enum StrandHaptic: CaseIterable, Sendable {
    case engage      // a hold took: something can now be dragged, moved or read off a chart
    case tick        // a dragged value passed one step; the only one that repeats quickly
    case edge        // the end of a range: it goes no further
    case selection   // segmented-pill / tab switch / toggle — light, frequent-safe
    case light       // a soft tap (alias kept for press-feedback call sites)
    case commit      // a primary action succeeded (save workout, finish interval)
    case success     // a meaningful milestone (bond success, breathe session done)
    case warning     // a soft "not allowed / invalid"

    #if os(watchOS)
    // watchOS has no UIKit feedback generators; the Taptic engine is driven through WatchKit's
    // `WKHapticType`. Map our vocabulary onto the closest watch haptics so the breathing / interval
    // features (which depend on a real tactile cue) actually buzz on the wrist.
    private func fire() {
        let device = WKInterfaceDevice.current()
        switch self {
        case .engage:    device.play(.start)
        case .tick:      device.play(.click)
        case .edge:      device.play(.stop)
        case .selection: device.play(.click)
        case .light:     device.play(.click)
        case .commit:    device.play(.success)
        case .success:   device.play(.success)
        case .warning:   device.play(.failure)
        }
    }
    #elseif canImport(UIKit)
    // Generators are cheap to make; UIKit pools the engine. We don't retain selection
    // generators (tab/pill taps are bursty).
    private func fire() {
        switch self {
        case .engage:    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .tick:      UISelectionFeedbackGenerator().selectionChanged()
        case .edge:      UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.7)
        case .selection: UISelectionFeedbackGenerator().selectionChanged()
        case .light:     UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .commit:    UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
        case .success:   UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning:   UINotificationFeedbackGenerator().notificationOccurred(.warning)
        }
    }
    #endif

    /// Fire this haptic now, if the wearer's level lets it through. No-op on macOS.
    public func play() {
        guard StrandHapticLevel.current.plays(self) else { return }
        cue()
    }

    /// Fires whatever the level: a cue the body waits for (a rest that is over, a phase that changes), which answers no
    /// touch and has a switch of its own.
    public func cue() {
        #if os(watchOS)
        fire()
        #elseif canImport(UIKit)
        fire()
        #endif
    }
}

public extension View {
    /// Declarative haptic fired when `trigger` changes (iOS 17+ `.sensoryFeedback`; no-op
    /// below / on macOS). Use for value-driven landings: score reveal, bond success,
    /// refresh-done — anything where a state change, not a tap, is the cue.
    @ViewBuilder
    func strandHaptic<V: Equatable>(_ haptic: StrandHaptic, trigger: V) -> some View {
        #if os(iOS)
        if #available(iOS 17.0, *) {
            self.sensoryFeedback(trigger: trigger) { _, _ in StrandHapticLevel.current.plays(haptic) ? haptic.sensory : nil }
        } else { self }
        #else
        self
        #endif
    }

    /// A cue (`StrandHaptic.cue`) whose word depends on what `trigger` became; nil is felt as nothing.
    @ViewBuilder
    func strandCue<V: Equatable>(trigger: V, _ haptic: @escaping () -> StrandHaptic?) -> some View {
        #if os(iOS)
        if #available(iOS 17.0, *) {
            self.sensoryFeedback(trigger: trigger) { _, _ in haptic()?.sensory }
        } else { self }
        #else
        self
        #endif
    }
}

#if os(iOS)
@available(iOS 17.0, *)
private extension StrandHaptic {
    var sensory: SensoryFeedback {
        switch self {
        case .engage:    return .impact(weight: .medium)
        case .tick:      return .selection
        case .edge:      return .impact(flexibility: .rigid, intensity: 0.7)
        case .selection: return .selection
        case .light:     return .impact(weight: .light)
        case .commit:    return .impact(weight: .heavy)
        case .success:   return .success
        case .warning:   return .warning
        }
    }
}
#endif
