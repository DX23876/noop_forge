#if os(iOS)
import SwiftUI
import StrandDesign
import StrandAnalytics

/// What each AgeLess measure is, why it matters and what moves it, in everyday words. Every figure is the one the
/// study behind that measure's curve reports (see `HealthspanEngine`); nothing here is computed. The words are shared
/// with Android (`HealthspanText`); the pictures are the iPhone's.
enum ForgeDriverExplainer {
    struct Picture { let main: String; let accentA: String; let accentB: String }

    static func picture(_ c: HealthspanEngine.Component) -> Picture {
        switch c {
        case .sleepDuration: return Picture(main: "moon.zzz.fill", accentA: "bed.double.fill", accentB: "sparkle")
        case .sleepConsistency: return Picture(main: "clock.fill", accentA: "moon.stars.fill", accentB: "sparkle")
        case .dailySteps: return Picture(main: "figure.walk", accentA: "shoeprints.fill", accentB: "sparkle")
        case .zone13: return Picture(main: "figure.run", accentA: "heart.fill", accentB: "sparkle")
        case .zone45: return Picture(main: "bolt.heart.fill", accentA: "flame.fill", accentB: "sparkle")
        case .strength: return Picture(main: "dumbbell.fill", accentA: "figure.strengthtraining.traditional", accentB: "sparkle")
        case .vo2max: return Picture(main: "lungs.fill", accentA: "wind", accentB: "sparkle")
        case .restingHR: return Picture(main: "heart.fill", accentA: "waveform.path.ecg", accentB: "sparkle")
        case .leanMass: return Picture(main: "figure.arms.open", accentA: "scalemass.fill", accentB: "sparkle")
        }
    }

    static func fact(_ c: HealthspanEngine.Component) -> String { HealthspanText.fact(c) }

    static func why(_ c: HealthspanEngine.Component) -> String { HealthspanText.why(c) }

    static func how(_ c: HealthspanEngine.Component) -> String { HealthspanText.how(c) }

    static func motivation(helping: Bool) -> String { HealthspanText.motivation(helping: helping) }
}
#endif
