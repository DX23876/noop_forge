import SwiftUI

// MARK: - The background slot
//
// A theme names what a page stands on by one word of a closed list (`background` in `Themes/SCHEMA.md`): nothing, a
// gradient, or a scene the app ships. The file is data: it can never bring code, a picture or an address, and a name
// this app does not know draws nothing. The slot only draws; which page shows it is the page's decision.
//
// Analysis migration required: no. Themes change how the app looks, never a stored value.

/// What a theme's background names.
public enum ThemeBackdropKind: Hashable, Sendable {
    case none
    case gradient
    /// A scene of `ThemeSceneRegistry`.
    case scene(String)

    /// The kind `name` stands for; anything the app does not ship is `none`.
    public init(_ name: String?) {
        switch name {
        case "gradient": self = .gradient
        case let name? where name.hasPrefix("scene:"):
            let id = String(name.dropFirst("scene:".count))
            self = ThemeSceneRegistry.scene(id: id) == nil ? .none : .scene(id)
        default: self = .none
        }
    }

    /// The active theme's background; none in the shipped design.
    public static var active: ThemeBackdropKind { NoopVisualStyle.skin == .forge ? ThemeStore.current.background : .none }

    /// The scene behind the kind, nil for the two others.
    public var scene: ThemeSceneDefinition? {
        guard case let .scene(id) = self else { return nil }
        return ThemeSceneRegistry.scene(id: id)
    }
}

/// Where a scene's light comes from.
public enum ThemeLightSide: String, Sendable {
    case left, top, right

    /// Where a card's lit rim starts.
    public var unitPoint: UnitPoint {
        switch self {
        case .left: return .leading
        case .top: return .top
        case .right: return .trailing
        }
    }
}

/// One scene the app ships: a view that may move, a softened still for cards to stand on (and for every phone and
/// setting that does not show the moving one), and its light.
public struct ThemeSceneDefinition: Sendable {
    public let id: String
    public let light: ThemeColorPair
    public let lightSide: ThemeLightSide
    /// Whether this device can draw the moving view.
    let isSupported: @Sendable () -> Bool
    /// The moving view; told whether to hold its picture.
    let live: @MainActor @Sendable (_ paused: Bool) -> AnyView
    let still: @MainActor @Sendable () -> AnyView

    /// The softened still, for a card that shows the page through itself.
    @MainActor public func stillView() -> AnyView { still() }
}

/// The scenes the app ships, by the ids `Tools/gen_themes.py` lists (`BACKGROUND_SCENES`).
public enum ThemeSceneRegistry {
    public static let all: [ThemeSceneDefinition] = [ThemeTestScene.definition]

    public static func scene(id: String) -> ThemeSceneDefinition? { all.first { $0.id == id } }
}

/// What a scene shows right now.
public enum ThemeSceneDrawing: Hashable, Sendable {
    /// The view, moving.
    case live
    /// The view, holding its picture.
    case paused
    /// The still.
    case still

    /// Reduce Motion, Low Power Mode and a phone that cannot draw the view always show the still. Otherwise the view
    /// moves while the app is in front and nobody scrolls, and holds its picture meanwhile.
    public static func resolve(supported: Bool, reduceMotion: Bool, lowPower: Bool, inFront: Bool,
                               scrolling: Bool) -> ThemeSceneDrawing {
        guard supported, !reduceMotion, !lowPower else { return .still }
        return inFront && !scrolling ? .live : .paused
    }
}

private struct ThemeSceneScrollingKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// Set by a page while it scrolls, so the scene behind it holds still.
    var themeSceneScrolling: Bool {
        get { self[ThemeSceneScrollingKey.self] }
        set { self[ThemeSceneScrollingKey.self] = newValue }
    }
}

/// The background slot: fills its room with what `kind` names, over the theme's canvas, which the page keeps drawing.
/// `none` draws nothing.
public struct ThemeBackdrop: View {
    private let kind: ThemeBackdropKind

    public init(_ kind: ThemeBackdropKind = .active) { self.kind = kind }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.drawsStill) private var drawsStill
    @Environment(\.themeSceneScrolling) private var scrolling
    @State private var lowPower = ThemeBackdrop.lowPowerNow

    public var body: some View {
        content
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
                .receive(on: DispatchQueue.main)) { _ in lowPower = ThemeBackdrop.lowPowerNow }
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .none: EmptyView()
        case .gradient:
            LinearGradient(colors: [tone.opacity(0.14), tone.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6))
        case .scene:
            if let scene = kind.scene {
                switch drawing(of: scene) {
                case .live: scene.live(false)
                case .paused: scene.live(true)
                case .still: scene.still()
                }
            }
        }
    }

    private var tone: Color { (ThemeStore.current.colors.accent ?? ThemeStore.current.colors.charge).color }

    private func drawing(of scene: ThemeSceneDefinition) -> ThemeSceneDrawing {
        .resolve(supported: scene.isSupported(), reduceMotion: reduceMotion || drawsStill, lowPower: lowPower,
                 inFront: scenePhase == .active, scrolling: scrolling)
    }

    private static var lowPowerNow: Bool { ProcessInfo.processInfo.isLowPowerModeEnabled }
}

/// The scene that proves the slot: two tones and a light from the left that breathes slowly. Not a design.
enum ThemeTestScene {
    static let sky = ThemeColorPair(light: "#DCE8F5", dark: "#101A2C")
    static let ground = ThemeColorPair(light: "#F3EFE6", dark: "#0A0F18")
    static let light = ThemeColorPair(light: "#FFD9A0", dark: "#F2B872")

    static let definition = ThemeSceneDefinition(
        id: "test", light: light, lightSide: .left, isSupported: { true },
        live: { paused in AnyView(LiveView(paused: paused)) },
        still: { AnyView(Picture(glow: 0.5).blur(radius: 24, opaque: true)) })

    struct Picture: View {
        /// How far the light has opened, 0 to 1.
        let glow: Double

        var body: some View {
            GeometryReader { geo in
                LinearGradient(colors: [sky.color, ground.color], startPoint: .top, endPoint: .bottom)
                    .overlay {
                        RadialGradient(colors: [light.color.opacity(0.35 + 0.15 * glow), light.color.opacity(0)],
                                       center: UnitPoint(x: 0, y: 0.25), startRadius: 0,
                                       endRadius: max(geo.size.width, 1) * (0.8 + 0.1 * glow))
                    }
            }
        }
    }

    struct LiveView: View {
        let paused: Bool

        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / 15, paused: paused)) { context in
                Picture(glow: ThemeTestScene.glow(at: context.date.timeIntervalSinceReferenceDate))
            }
        }
    }

    /// One slow breath in twelve seconds.
    static func glow(at seconds: Double) -> Double { 0.5 + 0.5 * sin(seconds * 2 * .pi / 12) }
}
