import SwiftUI
import MetalKit
import StrandCore
import StrandDesign

/// The Tarn theme's place behind a page: the painter the background slot calls, and what the app tells it.
///
/// Analysis migration required: no. The scene shows stored values and changes none.
@MainActor
enum TarnScene {
    /// What the pages know that the place shows as weather. Without a recovery there is cloud on the summit, never
    /// mist.
    final class Weather {
        var recovery: Double?
        /// The nights learned so far; the caller leaves the default once the app knows the wearer.
        var nightsLearned = 30
    }

    static let weather = Weather()

    static let painter = ThemeLandscapeScene.Painter(
        live: { id, paused in AnyView(TarnView(place: id, paused: paused)) },
        still: { id in AnyView(TarnStill(place: id)) })

    /// The width the place is painted for; a wider screen shows the same picture larger.
    static let width: CGFloat = 440

    /// Where the lake meets the far shore, in points from the top of the unraised picture.
    static var shore: CGFloat { 450 * max(1, UIScreen.main.bounds.width / width) }

    private static var ways: [String: [CGPoint]] = [:]

    /// The place's trail up the mountain, in the picture's own points.
    static func way(_ place: String) -> [CGPoint] {
        if let known = ways[place] { return known }
        let file = Bundle.main.bundleURL.appendingPathComponent("\(place)/place.json")
        let marks = (try? Data(contentsOf: file)).flatMap(TarnPlace.decode)?.way ?? []
        let points = TarnPlace.trail(marks).map { CGPoint(x: $0[0], y: $0[1]) }
        ways[place] = points
        return points
    }

    private static var renderers: [String: Task<TarnRenderer?, Never>] = [:]

    /// Unpacks the place once, away from the main thread; two pages that ask at the same time wait for the same one.
    static func renderer(_ place: String) async -> TarnRenderer? {
        if let running = renderers[place] { return await running.value }
        let folder = Bundle.main.bundleURL.appendingPathComponent(place)
        #if targetEnvironment(simulator)
        let name = "tarn-sim"
        #else
        let name = "tarn-ios"
        #endif
        guard let library = Bundle.main.url(forResource: name, withExtension: "metallib") else { return nil }
        let unpacking = Task<TarnRenderer?, Never>.detached(priority: .userInitiated) { TarnRenderer(folder: folder, library: library) }
        renderers[place] = unpacking
        let made = await unpacking.value
        // Unpacked in vain, the next page tries again.
        if made == nil { renderers[place] = nil }
        return made
    }
}

/// The bundled picture for the hour, for a phone that keeps the place still and until the painter is ready. It looks once
/// a minute whether the hour or the recovery asks for another one, and unpacks it away from the main thread.
private struct TarnStill: View {
    let place: String
    @Environment(\.themeScenePage) private var page
    @State private var shown: UIImage?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { time in
            let file: String = path(at: page.date ?? time.date)
            GeometryReader { geo in
                if let image = PlacePictures.known(file) ?? shown {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .clipped()
                }
            }
            .task(id: file) {
                let read = await Task.detached(priority: .userInitiated) { PlacePictures.picture(file) }.value
                if let read, !Task.isCancelled { shown = read }
            }
        }
    }

    private func path(at date: Date) -> String {
        let name = TarnPlace.still(date: date, recovery: TarnScene.weather.recovery)
        return Bundle.main.bundleURL.appendingPathComponent("\(place)/stills/\(name).heic").path
    }
}

/// The moving place: the still underneath until the first live picture is there.
private struct TarnView: View {
    let place: String
    let paused: Bool
    @State private var renderer: TarnRenderer?
    @State private var shown = false
    @Environment(\.themeScenePage) private var page

    var body: some View {
        ZStack {
            TarnStill(place: place)
            if let renderer {
                TarnMetalView(renderer: renderer, paused: paused || !shown, page: page)
            }
        }
        .task { renderer = await TarnScene.renderer(place) }
        .onAppear { shown = true }
        // A page that is covered or left keeps its picture and stops drawing.
        .onDisappear { shown = false }
    }
}

private struct TarnMetalView: UIViewRepresentable {
    let renderer: TarnRenderer
    let paused: Bool
    let page: ThemeScenePage

    func makeCoordinator() -> Painter { Painter(renderer, page: page) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: renderer.device)
        view.colorPixelFormat = TarnRenderer.format
        view.framebufferOnly = true
        view.preferredFramesPerSecond = 30
        view.autoResizeDrawable = false
        view.isUserInteractionEnabled = false
        view.isOpaque = false
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        (view.layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        view.delegate = context.coordinator
        view.isPaused = paused
        return view
    }

    func updateUIView(_ view: MTKView, context: Context) {
        context.coordinator.page = page
        if view.isPaused, !paused { context.coordinator.resume() }
        view.isPaused = paused
    }

    @MainActor final class Painter: NSObject, MTKViewDelegate {
        private let renderer: TarnRenderer
        /// Another hour paints the sky and the shore anew with the next picture.
        var page: ThemeScenePage { didSet { if page != oldValue { frame = 0 } } }
        private var frame = 0
        private var time = 40.0
        private var last = CACurrentMediaTime()

        init(_ renderer: TarnRenderer, page: ThemeScenePage) { self.renderer = renderer; self.page = page }

        /// The renderer is shared by the tabs, so another one's shore may be the last it painted.
        func resume() { frame = 0 }

        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { frame = 0 }

        func draw(in view: MTKView) {
            guard view.bounds.width > 1 else { return }
            let width = min(view.bounds.width, TarnScene.width)
            let height = (view.bounds.height * width / view.bounds.width).rounded()
            // Drawn a little under the screen's sharpness: water and air carry no fine edges.
            let size = CGSize(width: (width * 2.4).rounded(), height: (height * 2.4).rounded())
            if view.drawableSize != size { view.drawableSize = size; frame = 0 }

            let now = CACurrentMediaTime()
            time += min(0.1, now - last)
            last = now
            guard let drawable = view.currentDrawable, let buffer = renderer.queue.makeCommandBuffer() else { return }
            var uniforms = renderer.place.moment(date: page.date ?? Date(), recovery: TarnScene.weather.recovery,
                                                 nightsLearned: TarnScene.weather.nightsLearned,
                                                 width: Float(width), height: Float(height), scale: 2.4,
                                                 time: Float(time))
            if page.quietWater { uniforms.extra = 1 }
            // Sky and shore three times a second, the water thirty.
            renderer.encode(buffer, uniforms: uniforms, to: drawable.texture, keepLand: frame % 10 != 0)
            frame += 1
            buffer.present(drawable)
            buffer.commit()
        }
    }
}
