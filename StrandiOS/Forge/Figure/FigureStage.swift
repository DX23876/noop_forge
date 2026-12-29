#if os(iOS)
import AVFoundation
import SwiftUI
import UIKit
import StrandCore

/// What the figure does now. A new `turn` plays the same thing again (a tap).
struct FigureAct: Equatable {
    enum What: Equatable { case stand, enter, gesture, leave }
    var what: What
    var turn = 0
}

/// Where the figure stands: its soles on the lower edge, its body in the middle. It walks out over the edges, takes no
/// touch and says nothing to a screen reader. A video runs only while it moves; then the still picture stands there.
struct FigureStage: UIViewRepresentable {
    static let height: CGFloat = 164

    let person: Figure.Person
    let pose: Figure.Pose
    let outfit: Figure.Outfit?
    /// The picture it stands in (`Figure.Person.still`).
    let still: String
    let act: FigureAct
    /// False with Reduce Motion or in Low Power Mode, and for a figure without clips: it only appears and goes.
    let moves: Bool
    let onDone: (FigureAct) -> Void

    static func dismantleUIView(_ view: FigureStageView, coordinator: ()) { view.stop() }

    func makeUIView(context: Context) -> FigureStageView { FigureStageView() }

    func updateUIView(_ view: FigureStageView, context: Context) {
        view.onDone = onDone
        view.show(person, pose, outfit, still, act, moves: moves)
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

    private let still = UIImageView()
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

    func show(_ person: Figure.Person, _ pose: Figure.Pose, _ outfit: Figure.Outfit?, _ picture: String, _ act: FigureAct, moves: Bool) {
        if person != self.person {
            self.person = person
            clips = FigureClips.load(person)
        }
        if picture != self.picture || still.image == nil {
            self.picture = picture
            // One gesture fades into the next.
            if still.image != nil, still.alpha > 0, window != nil {
                let fade = CATransition()
                fade.type = .fade
                fade.duration = 0.25
                still.layer.add(fade, forKey: "picture")
            }
            still.image = UIImage(named: picture)
            layStill()
        }
        guard act != self.act else { return }
        self.act = act
        switch act.what {
        case .stand: if now == nil { fade(to: 1, animated: true) }
        case .enter:
            let way = person.entering(pose, outfit)
            run(way, arrives: true, moves: moves, needs: Array(way.prefix(2)))
        case .gesture: run([pose.gesture], arrives: false, moves: moves && outfit == nil, needs: [pose.gesture])
        case .leave:
            let way = person.leaving(pose, outfit)
            run(way, arrives: false, moves: moves, needs: way)
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        now?.end(); upcoming?.end()
        now = nil; upcoming = nil
        queue = []
    }

    // MARK: Playing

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
        let scale = clips.book.pixelsPerPoint, c = now.clip
        let x = Double(bounds.midX) + from + c.moved(played(now)) - Double(c.anchor) / scale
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
        let scale = CGFloat(still.image?.cgImage?.height ?? Int(size.height)) / 3 / size.height
        let w = size.width * scale, h = size.height * scale
        still.bounds.size = CGSize(width: w, height: h)
        still.center = CGPoint(x: bounds.midX, y: bounds.maxY - h / 2)
    }

    /// Videos stop when the app leaves the screen and do not go on by themselves.
    @objc private func leftScreen() { if now != nil || upcoming != nil { finish(animated: false) } }
}
#endif
