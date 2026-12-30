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
    /// A scene the app ships, by its id (`ThemeSceneData`).
    case scene(String)

    /// The kind `name` stands for; anything the app does not ship is `none`.
    public init(_ name: String?) {
        switch name {
        case "gradient": self = .gradient
        case let name? where name.hasPrefix("scene:") && ThemeDefaults.backgrounds.contains(name):
            self = .scene(String(name.dropFirst("scene:".count)))
        default: self = .none
        }
    }

    /// The active theme's background; none in the shipped design.
    public static var active: ThemeBackdropKind { NoopVisualStyle.skin == .forge ? ThemeStore.current.background : .none }

    /// The scene behind the kind, nil for the two others.
    public var scene: ThemeSceneData? {
        guard case let .scene(id) = self else { return nil }
        return ThemeSceneData.all[id]
    }
}

/// Where a scene's light comes from.
public enum ThemeLightSide: String, Codable, Sendable {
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

/// One scene the app ships: the renderer that draws it, its light, and the data of its place. The file
/// (`Resources/Scenes/<id>.json`) is the one Android reads too, so a place looks alike on both phones, and several scenes
/// can share a renderer. `Tools/gen_themes.py` checks every file against what its renderer reads.
public struct ThemeSceneData: Decodable, Hashable, Sendable {
    public struct Light: Decodable, Hashable, Sendable {
        public let color: ThemeColorPair
        public let side: ThemeLightSide
    }

    struct Place: Decodable, Hashable, Sendable {
        let colors: [String: ThemeColorPair]
        let numbers: [String: Double]
    }

    public let id: String
    public let renderer: String
    /// The light's colour and side, for a card that stands in it.
    public let light: Light
    let place: Place

    /// A place's colour by name; clear when the file lacks it (the generator refuses such a file).
    func color(_ name: String) -> Color { place.colors[name]?.color ?? .clear }
    func number(_ name: String) -> Double { place.numbers[name] ?? 0 }

    /// The softened still, for a card that shows the page through itself.
    @MainActor @ViewBuilder public func stillView() -> some View { ThemeSceneRenderer.named(renderer)?.still(self) }

    /// Every scene of `ThemeDefaults.backgrounds`, by id, read once from the package's bundle.
    static let all: [String: ThemeSceneData] = {
        guard let folder = Bundle.module.url(forResource: "Scenes", withExtension: nil) else { return [:] }
        return ThemeDefaults.backgrounds.filter { $0.hasPrefix("scene:") }.reduce(into: [:]) { out, name in
            let id = String(name.dropFirst("scene:".count))
            guard let data = try? Data(contentsOf: folder.appendingPathComponent("\(id).json")) else { return }
            out[id] = try? JSONDecoder().decode(ThemeSceneData.self, from: data)
        }
    }()
}

/// How a kind of scene is drawn, for any place: a view that may move (told whether to hold its picture) and a softened
/// still. Android has the same renderers under the same names (`ThemeDefaults.sceneRenderers`).
struct ThemeSceneRenderer: Sendable {
    let name: String
    /// The values of a place it reads.
    let needs: [String]
    /// Whether this device can draw the moving view.
    let isSupported: @Sendable () -> Bool
    let live: @MainActor @Sendable (_ scene: ThemeSceneData, _ paused: Bool) -> AnyView
    let still: @MainActor @Sendable (_ scene: ThemeSceneData) -> AnyView

    static let all: [ThemeSceneRenderer] = [ThemeGlowScene.renderer, ThemeLandscapeScene.renderer, ThemePhotoScene.renderer]

    static func named(_ name: String) -> ThemeSceneRenderer? { all.first { $0.name == name } }
}

/// A baked landscape with a moving sky and water (`Scenery/<id>`). Its painter needs the platform's graphics library and
/// the place's maps, which only the phone app carries: it hands the painter over at launch, and everywhere else the
/// scene draws nothing over the theme's canvas.
public enum ThemeLandscapeScene {
    public struct Painter: Sendable {
        public let live: @MainActor @Sendable (_ id: String, _ paused: Bool) -> AnyView
        public let still: @MainActor @Sendable (_ id: String) -> AnyView
        public init(live: @escaping @MainActor @Sendable (String, Bool) -> AnyView,
                    still: @escaping @MainActor @Sendable (String) -> AnyView) {
            self.live = live
            self.still = still
        }
    }

    @MainActor public static var painter: Painter?

    static let renderer = ThemeSceneRenderer(
        name: "landscape",
        needs: [],
        isSupported: { true },
        live: { scene, paused in painter?.live(scene.id, paused) ?? AnyView(EmptyView()) },
        still: { scene in painter?.still(scene.id) ?? AnyView(EmptyView()) })
}

/// One view photographed in six lights (`Scenery/<id>`), mixed by the time of day; water runs and leaves sway
/// where its marks say so. The pictures lie in the phone app, which
/// hands the painter over at launch; the canvas over the sky keeps the page's title and figures readable.
public enum ThemePhotoScene {
    @MainActor public static var painter: (@MainActor @Sendable (_ id: String, _ moving: Bool) -> AnyView)?

    static let renderer = ThemeSceneRenderer(
        name: "photo",
        needs: ["scrim"],
        isSupported: { true },
        live: { scene, paused in picture(scene, moving: !paused) },
        still: { scene in picture(scene, moving: false) })

    @MainActor private static func picture(_ scene: ThemeSceneData, moving: Bool) -> AnyView {
        guard let painter else { return AnyView(EmptyView()) }
        return AnyView(painter(scene.id, moving).overlay { Veil(strength: scene.number("scrim")) })
    }

    /// The canvas over the picture. A page with its figures all the way down gets it all the way down, for they would
    /// stand on lit walls and water. Today keeps the middle clear and runs out dark below, where its first card stands.
    private struct Veil: View {
        let strength: Double
        @Environment(\.themeScenePage) private var page

        var body: some View {
            let canvas = ThemeStore.current.colors.canvas.color
            let steps: [(Double, Double)] = page.quietWater ? [(0, strength), (0.44, max(strength, 0.6)), (0.62, 0.68)]
                : [(0, strength), (0.44, strength * 0.85), (0.56, 0), (0.68, 0.66), (1, 0.8)]
            LinearGradient(stops: steps.map { Gradient.Stop(color: canvas.opacity($0.1), location: $0.0) }, startPoint: .top, endPoint: .bottom)
        }
    }
}

/// What a scene shows right now.
public enum ThemeSceneDrawing: Hashable, Sendable {
    /// The view, moving.
    case live
    /// The view, holding its picture.
    case paused
    /// The still.
    case still

    /// Reduce Motion, the app's own quiet motion, Low Power Mode and a phone that cannot draw the view always show the still. Otherwise the view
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

/// What a page asks of the place behind it.
public struct ThemeScenePage: Hashable, Sendable {
    /// The moment the sky shows; nil for now.
    public var date: Date?
    /// Whether something is drawn on the water, which then lies calm; a photographed place lies darker for it.
    public var quietWater: Bool

    public init(date: Date? = nil, quietWater: Bool = false) {
        self.date = date
        self.quietWater = quietWater
    }
}

private struct ThemeScenePageKey: EnvironmentKey {
    static let defaultValue = ThemeScenePage()
}

public extension EnvironmentValues {
    /// Set by a page that shows its place at another hour or draws on its water.
    var themeScenePage: ThemeScenePage {
        get { self[ThemeScenePageKey.self] }
        set { self[ThemeScenePageKey.self] = newValue }
    }

    /// Set where nobody sees the scene move, as under a page scrolled over it, so it holds still.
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
    @ObservedObject private var motion = NoopMotionState.shared

    public var body: some View {
        content
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var content: some View {
        switch kind {
        case .none: EmptyView()
        case .gradient:
            LinearGradient(colors: [tone.opacity(0.14), tone.opacity(0)], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.6))
        case .scene:
            if let scene = kind.scene, let renderer = ThemeSceneRenderer.named(scene.renderer) {
                // One branch for moving and held: a second one would start the view anew at every scroll.
                let drawing = self.drawing(with: renderer)
                if drawing == .still { renderer.still(scene) } else { renderer.live(scene, drawing == .paused) }
            }
        }
    }

    private var tone: Color { (ThemeStore.current.colors.accent ?? ThemeStore.current.colors.charge).color }

    private func drawing(with renderer: ThemeSceneRenderer) -> ThemeSceneDrawing {
        .resolve(supported: renderer.isSupported(), reduceMotion: motion.poseStill(reduceMotion) || drawsStill, lowPower: motion.isLowPower,
                 inFront: scenePhase == .active, scrolling: scrolling)
    }
}

/// The renderer that proves the slot: two tones and one light that breathes slowly. Not a design.
enum ThemeGlowScene {
    static let renderer = ThemeSceneRenderer(
        name: "glow",
        needs: ["sky", "ground", "lightX", "lightY", "reach", "reachBreath", "strength", "strengthBreath", "breathSeconds", "stillBlur"],
        isSupported: { true },
        live: { scene, paused in AnyView(LiveView(scene: scene, paused: paused)) },
        still: { scene in AnyView(Picture(scene: scene, glow: 0.5).blur(radius: scene.number("stillBlur"), opaque: true)) })

    struct Picture: View {
        let scene: ThemeSceneData
        /// How far the light has opened, 0 to 1.
        let glow: Double

        var body: some View {
            let light = scene.light.color.color
            GeometryReader { geo in
                LinearGradient(colors: [scene.color("sky"), scene.color("ground")], startPoint: .top, endPoint: .bottom)
                    .overlay {
                        RadialGradient(colors: [light.opacity(scene.number("strength") + scene.number("strengthBreath") * glow), light.opacity(0)],
                                       center: UnitPoint(x: scene.number("lightX"), y: scene.number("lightY")), startRadius: 0,
                                       endRadius: max(geo.size.width, 1) * (scene.number("reach") + scene.number("reachBreath") * glow))
                    }
            }
        }
    }

    /// Moving, the light follows a clock; held, the picture stands with no clock behind it (a paused timeline still costs
    /// drawing work). The time it moved is kept, so it goes on where it stopped.
    struct LiveView: View {
        let scene: ThemeSceneData
        let paused: Bool
        @State private var moved: TimeInterval = 0
        @State private var since = Date()

        var body: some View {
            Group {
                if paused {
                    picture(at: moved)
                } else {
                    TimelineView(.animation(minimumInterval: 1 / 15)) { context in
                        picture(at: moved + max(0, context.date.timeIntervalSince(since)))
                    }
                }
            }
            .onChangeCompat(of: paused) { nowPaused in
                if nowPaused { moved += max(0, Date().timeIntervalSince(since)) } else { since = Date() }
            }
        }

        private func picture(at seconds: TimeInterval) -> Picture {
            Picture(scene: scene, glow: ThemeGlowScene.glow(at: seconds, breath: scene.number("breathSeconds")))
        }
    }

    /// One slow breath in `breath` seconds.
    static func glow(at seconds: Double, breath: Double) -> Double { 0.5 + 0.5 * sin(seconds * 2 * .pi / max(breath, 1)) }
}
