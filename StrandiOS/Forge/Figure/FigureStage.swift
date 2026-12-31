#if os(iOS)
import AVFoundation
import SwiftUI
import UIKit
import StrandCore

/// What the figure does now. A new `turn` plays again (a tap); a gesture brings its scene from the core, and so does the way out after one.
struct FigureAct: Equatable {
    enum What: Equatable { case stand, enter, gesture, leave }
    var what: What
    var turn = 0
    var scene: Figure.Scene?
}

/// Where the figure stands: its soles on the lower edge, its body in the middle. It walks out over the edges, takes no
/// touch and says nothing to a screen reader. Videos carry it in and out and show its gestures where it has them; without one a gesture
/// is a few pictures with a small movement (`Figure.Scene`). Then the still picture stands there and nothing runs.
struct FigureStage: UIViewRepresentable {
    static let height: CGFloat = 164

    let person: Figure.Person
    let outfit: Figure.Outfit?
    /// The picture it stands in (`Figure.Person.still`, or that of the last scene).
    let still: String
    let act: FigureAct
    /// False with Reduce Motion, in Low Power Mode and out of sight: it only changes its picture.
    let moves: Bool
    var tall: CGFloat = FigureStage.height
    let onDone: (FigureAct) -> Void

    static func dismantleUIView(_ view: FigureStageView, coordinator: ()) { view.stop() }

    func makeUIView(context: Context) -> FigureStageView { FigureStageView() }

    func updateUIView(_ view: FigureStageView, context: Context) {
        view.onDone = onDone
        view.tall = tall
        view.show(person, outfit, still, act, moves: moves)
    }
}

final class FigureStageView: UIView {
    var onDone: (FigureAct) -> Void = { _ in }

    /// One clip with its own player, prepared before it is its turn, so there is no gap between two.
    private final class Running {
        let clip: FigureClips.Clip
        let player: AVPlayer
        let layer: AVPlayerLayer

        init(_ clip: FigureClips.Clip, _ url: URL) {
            self.clip = clip
            let item = AVPlayerItem(url: url)
            player = AVPlayer(playerItem: item)
            player.isMuted = true
            player.actionAtItemEnd = .pause
            player.allowsExternalPlayback = false
            player.preventsDisplaySleepDuringVideoPlayback = false
            layer = AVPlayerLayer(player: player)
            // Without an alpha format the empty parts of the picture are drawn black.
            layer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            layer.opacity = 0
        }

        func end() { player.pause(); layer.removeFromSuperlayer() }
    }

    var tall: CGFloat = FigureStage.height { didSet { if tall != oldValue { layStill(); place() } } }

    private let still = UIImageView()
    /// The scene that runs, and one that waits until the view is on the screen.
    private var playing: Task<Void, Never>?
    private var waiting: Figure.Scene?
    /// The picture it stands in when nothing plays.
    private var rest: String?
    private var person: Figure.Person?
    private var picture: String?
    private var act: FigureAct?
    private var clips: FigureClips?
    private var now: Running?
    private var upcoming: Running?
    private var queue: [FigureClips.Clip] = []
    /// Where the clip that runs began, in points from the place the figure stands at.
    private var from: Double = 0
    private var link: CADisplayLink?
    /// The last moment something moved: a clip that cannot be played must not leave an empty place.
    private var alive = Date.distantPast
    private static let patience: TimeInterval = 1.5

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        still.contentMode = .scaleAspectFit
        still.alpha = 0
        addSubview(still)
        NotificationCenter.default.addObserver(self, selector: #selector(leftScreen), name: UIApplication.willResignActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        layStill()
        place()
    }

    override func willMove(toWindow window: UIWindow?) {
        super.willMove(toWindow: window)
        if window == nil { finish(animated: false) }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard window != nil, let scene = waiting else { return }
        waiting = nil
        play(scene)
    }

    func show(_ person: Figure.Person, _ outfit: Figure.Outfit?, _ picture: String, _ act: FigureAct, moves: Bool) {
        if person != self.person {
            self.person = person
            clips = FigureClips.load(person)
        }
        rest = picture
        if playing == nil { set(picture) } else if !moves { settle() }
        // Out of sight a gesture stops; a way in or out ends by itself.
        if !moves, act == self.act, act.what == .gesture, now != nil || upcoming != nil { finish(animated: false) }
        guard act != self.act else { return }
        self.act = act
        switch act.what {
        case .stand:
            settle()
            if now == nil { fade(to: 1, animated: true) }
        case .enter:
            let way = person.entering(outfit)
            run(way, arrives: true, moves: moves, needs: way)
        case .gesture:
            stop()
            fade(to: 1, animated: still.alpha == 0)
            guard moves, let scene = act.scene else { onDone(act); return }
            if window == nil { waiting = scene } else { play(scene) }
        case .leave:
            let way = person.leaving(outfit, after: act.scene)
            run(way, arrives: false, moves: moves, needs: way)
        }
    }

    func stop() {
        settle()
        waiting = nil
        link?.invalidate()
        link = nil
        now?.end(); upcoming?.end()
        now = nil; upcoming = nil
        queue = []
    }

    // MARK: Gestures

    private func play(_ scene: Figure.Scene) {
        playing?.cancel()
        let clip = [scene.gesture.rawValue]
        // A demo photo has no steps and stays the picture it is.
        if !scene.steps.isEmpty, clips?.has(clip) == true { return run(clip, arrives: false, moves: true, needs: clip) }
        playing = Task { @MainActor [weak self] in
            for step in scene.steps {
                guard let self, !Task.isCancelled else { return }
                self.take(step)
                try? await Task.sleep(for: .milliseconds(step.ms))
            }
            guard !Task.isCancelled, let self else { return }
            self.settle()
            if let act = self.act { self.onDone(act) }
        }
    }

    private func take(_ step: Figure.Step) {
        let quick: Double = min(0.3, Double(step.ms) / 1_000 * 0.4)
        set(step.picture, over: quick)
        // Up and down with the size of the figure, leaning about its soles.
        let half: CGFloat = still.bounds.height / 2
        let up: CGFloat = CGFloat(step.lift) * tall / FigureStage.height
        let angle: CGFloat = CGFloat(step.lean) * .pi / 180
        let stance = CGAffineTransform(translationX: 0, y: half - up).rotated(by: angle).translatedBy(x: 0, y: -half)
        UIView.animate(withDuration: min(0.5, Double(step.ms) / 1_000 * 0.8), delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
            self.still.transform = stance
        }
    }

    /// Upright again in the picture it stays in.
    private func settle() {
        playing?.cancel()
        playing = nil
        if still.transform != .identity { still.transform = .identity }
        rest.map { set($0) }
    }

    private func set(_ picture: String, over seconds: Double = 0.25) {
        guard picture != self.picture || still.image == nil else { return }
        self.picture = picture
        // One picture fades into the next.
        if still.image != nil, still.alpha > 0, window != nil {
            let fade = CATransition()
            fade.type = .fade
            fade.duration = seconds
            still.layer.add(fade, forKey: "picture")
        }
        still.image = UIImage(named: picture)
        layStill()
    }

    // MARK: Walking

    private func run(_ names: [String], arrives: Bool, moves: Bool, needs: [String]) {
        stop()
        guard moves, let clips, clips.has(needs) else {
            finish(animated: true)
            return
        }
        queue = clips.clips(names)
        from = arrives ? -FigureClips.way(queue) : 0
        alive = Date()
        prepare()
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    private func prepare() {
        guard upcoming == nil, let clips, let clip = queue.first else { return }
        queue.removeFirst()
        let running = Running(clip, clips.url(clip))
        // A layer without a size may never have a first picture to show.
        running.layer.frame.size = CGSize(width: Double(clip.width) / clips.book.pixelsPerPoint, height: Double(clip.height) / clips.book.pixelsPerPoint)
        layer.addSublayer(running.layer)
        upcoming = running
    }

    @objc private func tick() {
        if let now {
            place()
            if now.player.currentItem?.status == .failed { return finish(animated: true) }
            if played(now) < Double(now.clip.frames) - 0.5 {
                if now.player.rate > 0 { alive = Date() }
            } else if upcoming == nil {
                return finish(animated: false)
            }
        }
        let over = now.map { played($0) >= Double($0.clip.frames) - 0.5 } ?? true
        if over, let upcoming, upcoming.layer.isReadyForDisplay { change(to: upcoming) }
        if Date().timeIntervalSince(alive) > Self.patience { finish(animated: true) }
    }

    /// The next clip takes the place at the very spot the last one reached.
    private func change(to next: Running) {
        if let now { from += now.clip.way.last ?? 0 }
        let old = now
        now = next
        upcoming = nil
        alive = Date()
        place()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        next.layer.opacity = 1
        still.alpha = 0
        CATransaction.commit()
        old?.end()
        next.player.play()
        prepare()
    }

    private func played(_ running: Running) -> Double {
        let seconds = running.player.currentTime().seconds
        return seconds.isFinite ? seconds * (clips?.book.framesPerSecond ?? 30) : 0
    }

    private func place() {
        guard let now, let clips else { return }
        let c = now.clip
        // The clips are drawn for a figure 164 points high; at the other places it is smaller.
        let size = Double(tall / FigureStage.height), scale = clips.book.pixelsPerPoint / size
        let moved = (from + c.moved(played(now))) * size
        let x = Double(bounds.midX) + moved - Double(c.anchor) / scale
        let y = Double(bounds.maxY) - Double(c.floor) / scale
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        now.layer.frame = CGRect(x: x, y: y, width: Double(c.width) / scale, height: Double(c.height) / scale)
        CATransaction.commit()
    }

    /// Standing again, or gone: the still says which.
    private func finish(animated: Bool) {
        let gone = act?.what == .leave, walked = now != nil
        stop()
        // The picture lies exactly where the clip ended, so nothing has to fade over; who walked off is off the page.
        fade(to: gone ? 0 : 1, animated: animated && !walked)
        guard let act, act.what != .stand else { return }
        let done = onDone
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated && !walked ? 0.25 : 0)) { done(act) }
    }

    private func fade(to alpha: CGFloat, animated: Bool) {
        guard animated else { still.alpha = alpha; return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState]) { self.still.alpha = alpha }
    }

    private func layStill() {
        guard let size = still.image?.size, size.height > 0 else { return }
        // The pictures are three pixels a point for a figure 164 points high, whatever scale the catalogue gives them.
        let pixels = CGFloat(still.image?.cgImage?.height ?? Int(size.height))
        let scale: CGFloat = pixels / 3 / size.height * tall / FigureStage.height
        let w = size.width * scale, h = size.height * scale
        still.bounds.size = CGSize(width: w, height: h)
        still.center = CGPoint(x: bounds.midX, y: bounds.maxY - h / 2)
    }

    /// Everything stops when the app leaves the screen and does not go on by itself.
    @objc private func leftScreen() { if now != nil || upcoming != nil || playing != nil { finish(animated: false) } }
}
#endif
