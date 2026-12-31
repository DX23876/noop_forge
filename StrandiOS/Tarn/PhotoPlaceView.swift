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
    /// The seconds it has moved so far, kept while it is held, and when it last began to.
    @State private var moved: TimeInterval = 0
    @State private var since = Date()
    @Environment(\.themeScenePage) private var page
    @State private var pictures: [PhotoPlaceLight.Mood: UIImage] = [:]

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { time in
            let light = PhotoPlaceLight.at(Self.demoDate ?? page.date ?? time.date)
            GeometryReader { geo in
                // Held, the picture stands with no clock behind it: a paused timeline costs more drawing than a running one.
                if runs {
                    TimelineView(.animation(minimumInterval: 1 / 30)) { frame in
                        view(light, in: geo.size, at: moved + max(0, frame.date.timeIntervalSince(since)))
                    }
                } else {
                    view(light, in: geo.size, at: moved)
                }
            }
            .task(id: [light.from, light.to]) { await load([light.from, light.to]) }
        }
        .onAppear { shown = true }
        .task {
            guard marks == nil else { return }
            let file = folder.appendingPathComponent("motion.png").path
            marks = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: file)?.preparingForDisplay() }.value
        }
        // A page that is covered or left keeps its picture and stops drawing.
        .onDisappear { shown = false }
        .onChange(of: runs) { _, nowRuns in
            if nowRuns { since = Date() } else { moved += max(0, Date().timeIntervalSince(since)) }
        }
    }

    private var runs: Bool { moving && shown }

    /// The place `seconds` into its movement; one that never moved is the plain picture.
    private func view(_ light: PhotoPlaceLight, in size: CGSize, at seconds: TimeInterval) -> some View {
        ZStack {
            picture(light.from, in: size)
            if light.mix > 0 { picture(light.to, in: size).opacity(light.mix) }
        }
        .layerEffect(motion(in: size, at: seconds), maxSampleOffset: CGSize(width: 16, height: 16),
                     isEnabled: seconds > 0 && marks != nil && Self.library != nil)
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

    private func motion(in size: CGSize, at time: TimeInterval) -> Shader {
        // An hour's seconds stay exact in the painter's short numbers.
        let seconds = time.truncatingRemainder(dividingBy: 3600)
        return Shader(function: ShaderFunction(library: Self.library ?? .default, name: "photoPlace"),
                      arguments: [.float2(size), .float(seconds), .image(Image(uiImage: marks ?? UIImage()))])
    }

    /// Unpacks the two lights away from the main thread and lets go of the ones that have passed.
    private func load(_ moods: [PhotoPlaceLight.Mood]) async {
        let folder = folder
        let read = await Task.detached(priority: .userInitiated) {
            Set(moods).reduce(into: [PhotoPlaceLight.Mood: UIImage]()) { out, mood in
                out[mood] = PlacePictures.picture(folder.appendingPathComponent("\(mood.rawValue).heic").path)
            }
        }.value
        guard !Task.isCancelled else { return }
        pictures = read
    }
}

/// The unpacked pictures of the places, one copy for all pages that stand on them: each takes about 14 MB. The system
/// takes them back when memory runs short.
enum PlacePictures {
    private static let kept: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 4
        return cache
    }()

    /// The picture when it is unpacked already.
    static func known(_ path: String) -> UIImage? { kept.object(forKey: path as NSString) }

    static func picture(_ path: String) -> UIImage? {
        if let known = kept.object(forKey: path as NSString) { return known }
        guard let read = UIImage(contentsOfFile: path)?.preparingForDisplay() else { return nil }
        kept.setObject(read, forKey: path as NSString)
        return read
    }
}
