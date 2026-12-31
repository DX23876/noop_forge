#if os(iOS)
import Foundation
import StrandCore

/// The clips of one figure as `Tools/figure_clips.py` writes them: a folder with `clips.json` and one `<name>.mov` each
/// (HEVC with alpha). A figure without a folder has none and shows its still.
///
/// Analysis migration required: no.
struct FigureClips {
    struct Clip: Decodable, Equatable {
        let name: String
        let frames: Int
        /// Pixels of the clip's own picture, and where in it the figure stands: its middle and its soles.
        let width: Int, height: Int, anchor: Int, floor: Int
        /// How far it has moved since the first frame, in points; one value more than frames.
        let way: [Double]

        /// Where it is after `frame` frames, between two values where the screen is faster than the clip.
        func moved(_ frame: Double) -> Double {
            guard let last = way.last else { return 0 }
            let f = max(0, frame), i = Int(f)
            guard i + 1 < way.count else { return last }
            return way[i] + (way[i + 1] - way[i]) * (f - Double(i))
        }
    }

    struct Book: Decodable { let pixelsPerPoint: Double, framesPerSecond: Double, clips: [Clip] }

    let book: Book
    let folder: URL

    /// The named clips in order; one the figure does not have is left out.
    func clips(_ names: [String]) -> [Clip] { names.compactMap { name in book.clips.first { $0.name == name } } }
    func url(_ clip: Clip) -> URL { folder.appendingPathComponent(clip.name + ".mov") }

    /// Whether he can walk: without the whole way the still comes and goes by itself.
    func has(_ names: [String]) -> Bool { !names.isEmpty && clips(names).count == names.count }

    /// How far all of them carry the figure together.
    static func way(_ clips: [Clip]) -> Double { clips.reduce(0) { $0 + ($1.way.last ?? 0) } }

    static func load(_ person: Figure.Person) -> FigureClips? {
        guard let folder = folder(person), let data = try? Data(contentsOf: folder.appendingPathComponent("clips.json")),
              let book = try? JSONDecoder().decode(Book.self, from: data), book.pixelsPerPoint > 0, book.framesPerSecond > 0 else { return nil }
        return FigureClips(book: book, folder: folder)
    }

    /// The app's own folder `figure/<who>` (`FigureClips/figure`). A debug build looks first where `--figure-clips <folder>`
    /// says, with one folder per figure in it, so clips can be seen in the simulator without being part of the app.
    private static func folder(_ person: Figure.Person) -> URL? {
        #if DEBUG
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--figure-clips"), i + 1 < args.count {
            return URL(fileURLWithPath: args[i + 1], isDirectory: true).appendingPathComponent(person.rawValue, isDirectory: true)
        }
        #endif
        return Bundle.main.resourceURL?.appendingPathComponent("figure/\(person.rawValue)", isDirectory: true)
    }
}
#endif
