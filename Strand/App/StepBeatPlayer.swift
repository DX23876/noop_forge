#if os(iOS)
import AVFoundation
import Foundation

/// The sound of the beat: one soft click, repeated at the length of a step, beside the music and never instead of it. The
/// sound card keeps the time, so it does not stumble when the app is busy or the screen is locked.
///
/// It stops by itself when nobody asks for it any more: `play` has to be called again and again (the workout does it once a
/// second), so no way of ending a workout can leave it running. A call, an alarm or headphones pulled out stop it at once.
///
/// Analysis migration required: no.
@MainActor
final class StepBeatPlayer {
    private var engine: AVAudioEngine?
    private var node: AVAudioPlayerNode?
    private var playing: Double?
    private var lastAsked = Date.distantPast
    private var retryFrom = Date.distantPast
    private var watch: Task<Void, Never>?
    private var observers: [Task<Void, Never>] = []

    func play(interval: Double) {
        lastAsked = .now
        guard interval.isFinite, interval > 0.2, interval < 2 else { stop(); return }
        if let playing, abs(playing - interval) < 0.001, engine?.isRunning == true { return }
        guard Date.now >= retryFrom else { return }
        silence()
        do { try start(interval) } catch {
            // Something else has the sound (a call). The run goes on without the beat, and it is tried again in a while.
            silence()
            retryFrom = .now.addingTimeInterval(5)
        }
    }

    func stop() {
        guard playing != nil else { return }
        silence()
        // The voice may be speaking through the same session; then this fails, and the voice gives it back itself.
        try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
    }

    private func start(_ interval: Double) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1), let sound = Self.click(interval, format) else { return }
        let engine = AVAudioEngine(), node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        try engine.start()
        node.scheduleBuffer(sound, at: nil, options: .loops)
        node.play()
        self.engine = engine; self.node = node; playing = interval
        observe()
        watch = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                if Date.now.timeIntervalSince(self.lastAsked) > 3 { self.stop(); return }
            }
        }
    }

    private func silence() {
        watch?.cancel(); watch = nil
        node?.stop(); engine?.stop()
        node = nil; engine = nil; playing = nil
    }

    private func observe() {
        guard observers.isEmpty else { return }
        for name in [AVAudioSession.interruptionNotification, AVAudioSession.routeChangeNotification, AVAudioSession.mediaServicesWereResetNotification] {
            observers.append(Task { @MainActor [weak self] in
                for await note in NotificationCenter.default.notifications(named: name) {
                    if name == AVAudioSession.routeChangeNotification,
                       note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt != AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue { continue }
                    if name == AVAudioSession.interruptionNotification,
                       note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt != AVAudioSession.InterruptionType.began.rawValue { continue }
                    guard let self else { return }
                    self.silence()
                    self.retryFrom = .now.addingTimeInterval(5)
                }
            })
        }
    }

    deinit { observers.forEach { $0.cancel() } }

    /// One step long: a short soft tone at its start, silence after it.
    private static func click(_ interval: Double, _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate, frames = AVAudioFrameCount((interval * rate).rounded())
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            out[i] = t < 0.05 ? Float(0.5 * min(1, t / 0.002) * exp(-t * 90) * sin(2 * .pi * 1_050 * t)) : 0
        }
        return buffer
    }
}
#endif
