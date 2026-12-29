import SwiftUI
import StrandCore
import StrandDesign

/// A photographed place at this hour: the light that is passing underneath, the one that is coming through over it. The
/// sky moves on once a minute, which no eye notices.
///
/// Analysis migration required: no. The scene shows the time of day and changes no value.
struct PhotoPlaceView: View {
    let place: String
    /// Whether water and leaves move; the picture holds still otherwise.
    let moving: Bool
    @State private var shown = false
    @State private var marks: UIImage?
    @State private var start = Date()
    @Environment(\.themeScenePage) private var page
    @State private var pictures: [PhotoPlaceLight.Mood: UIImage] = [:]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { time in
            let light = PhotoPlaceLight.at(Self.demoDate ?? page.date ?? time.date)
            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving || !shown)) { frame in
                    ZStack {
                        picture(light.from, in: geo.size)
                        if light.mix > 0 { picture(light.to, in: geo.size).opacity(light.mix) }
                    }
                    .layerEffect(motion(in: geo.size, at: frame.date), maxSampleOffset: CGSize(width: 16, height: 16),
                                 isEnabled: marks != nil && Self.library != nil)
                }
            }
            .task(id: [light.from, light.to]) { await load([light.from, light.to]) }
        }
        .onAppear {
            shown = true
            marks = marks ?? UIImage(contentsOfFile: folder.appendingPathComponent("motion.png").path)
        }
        // A page that is covered or left keeps its picture and stops drawing.
        .onDisappear { shown = false }
    }

    /// `--demo-place-hour 13` shows the place at that hour of today, for a photo round.
    private static let demoDate: Date? = {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "--demo-place-hour"), args.indices.contains(i + 1), let hour = Double(args[i + 1]) else { return nil }
        return Calendar.current.startOfDay(for: Date()).addingTimeInterval(hour * 3600)
        #else
        return nil
        #endif
    }()

    private var folder: URL { Bundle.main.bundleURL.appendingPathComponent(place) }

    @ViewBuilder private func picture(_ mood: PhotoPlaceLight.Mood, in size: CGSize) -> some View {
        if let image = pictures[mood] {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size.width, height: size.height, alignment: .top)
                .clipped()
        }
    }

    /// The painter built ahead of time from `Scenery/photo.metal`.
    private static let library: ShaderLibrary? = {
        #if targetEnvironment(simulator)
        let name = "photo-sim"
        #else
        let name = "photo-ios"
        #endif
        return Bundle.main.url(forResource: name, withExtension: "metallib").map { ShaderLibrary(url: $0) }
    }()

    private func motion(in size: CGSize, at date: Date) -> Shader {
        // An hour's seconds stay exact in the painter's short numbers.
        let seconds = date.timeIntervalSince(start).truncatingRemainder(dividingBy: 3600)
        return Shader(function: ShaderFunction(library: Self.library ?? .default, name: "photoPlace"),
                      arguments: [.float2(size), .float(seconds), .image(Image(uiImage: marks ?? UIImage()))])
    }

    /// Unpacks the two lights away from the main thread and lets go of the ones that have passed.
    private func load(_ moods: [PhotoPlaceLight.Mood]) async {
        let folder = folder, kept = pictures
        let read = await Task.detached(priority: .userInitiated) {
            Set(moods).reduce(into: [PhotoPlaceLight.Mood: UIImage]()) { out, mood in
                out[mood] = kept[mood]
                    ?? UIImage(contentsOfFile: folder.appendingPathComponent("\(mood.rawValue).heic").path)?.preparingForDisplay()
            }
        }.value
        guard !Task.isCancelled else { return }
        pictures = read
    }
}
