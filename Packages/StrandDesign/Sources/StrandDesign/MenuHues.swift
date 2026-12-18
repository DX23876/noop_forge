import SwiftUI

// MARK: - Menu symbol colours by topic (owner decision 2026-12-18)
//
// Every menu row (Settings pages and hubs, the You page, the "More about" lists, the log sheet, About,
// Notifications, Help, the journal's lists) draws its symbol plain, without a tile or disc, in the colour of
// its topic: the same colour for the same topic everywhere, on iOS and Android. No colour appears twice on
// one page; where two rows of one page share a topic, the less central one names a free hue explicitly.
// Destructive rows stay red, score rows keep their score colours. Android mirrors the table in
// `ForgeMenuHues.kt`.

/// What a menu row is about, which decides the colour of its symbol.
public enum MenuTopic: String, CaseIterable, Sendable {
    /// Heart rate, vitals, live, ECG, heart rhythm, blood oxygen.
    case heart
    /// Sleep, alarms, wind-down, time zone and jet lag, quiet hours.
    case sleep
    /// Workouts, strength, cardio, training load, interval plans.
    case training
    /// Nutrition, meals, energy intake, power saving and battery.
    case food
    /// Hydration, Apple Health, data sources, sync and integrations.
    case water
    /// The coach, insights, what Forge learned, intelligence, the lab.
    case coach
    /// Cycle, body, weight, measurements, body photos.
    case body
    /// Strap, watch, ring, devices, connection, general settings, appearance.
    case device
    /// Stress, breathing, mood, mind.
    case mind
    /// Journal, notes, help, about, documentation.
    case journal
    /// Goals, achievements, records, momentum.
    case goals
    /// Only when nothing else fits and the page already uses the free hues.
    case neutral

    /// The hue of the topic.
    public var role: AppleInspiredColorRole {
        switch self {
        case .heart: return .red
        case .sleep: return .indigo
        case .training: return .orange
        case .food: return .green
        case .water: return .teal
        case .coach: return .purple
        case .body: return .pink
        case .device: return .blue
        case .mind: return .mint
        case .journal: return .brown
        case .goals: return .yellow
        case .neutral: return .gray
        }
    }

    /// The colour of the topic, whatever the "App icon colours" switch says.
    public var color: Color { role.color }
}

/// Menu symbol colours honouring the "App icon colours" switch.
public enum MenuHues {
    /// A menu symbol's colour: the hue while the switch is on, the secondary text colour while it is off.
    public static func color(_ role: AppleInspiredColorRole, enabled: Bool) -> Color {
        enabled ? role.color : StrandPalette.textSecondary
    }
}

/// Draws a menu symbol plain in its hue, or in the secondary text colour while the switch is off.
private struct MenuHueModifier: ViewModifier {
    let role: AppleInspiredColorRole
    @AppStorage(AppleInspiredColorsPrefs.enabledKey) private var enabled = AppleInspiredColorsPrefs.defaultEnabled

    func body(content: Content) -> some View {
        content.foregroundStyle(MenuHues.color(role, enabled: enabled))
    }
}

public extension View {
    /// Draws a menu row's symbol in its topic's colour.
    func menuHue(_ topic: MenuTopic) -> some View {
        modifier(MenuHueModifier(role: topic.role))
    }

    /// Draws a menu row's symbol in an explicit hue: the override for the second row of one topic on a page.
    func menuHue(_ role: AppleInspiredColorRole) -> some View {
        modifier(MenuHueModifier(role: role))
    }
}
