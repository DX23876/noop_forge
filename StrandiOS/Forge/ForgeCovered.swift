#if os(iOS)
import SwiftUI
import UIKit

// Analysis migration required: no. Nothing is shown; it only says whether a sheet lies over the page.

/// Tells a moving picture that a sheet or a full-screen page lies over it. SwiftUI keeps the page behind a sheet as it
/// was and says nothing to it, so a place went on drawing for as long as somebody read the settings.
private struct CoveredProbe: UIViewControllerRepresentable {
    @Binding var covered: Bool

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.isUserInteractionEnabled = false
        controller.view.backgroundColor = .clear
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.coordinator.watch(controller) { if covered != $0 { covered = $0 } }
    }

    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Watch) { coordinator.stop() }

    func makeCoordinator() -> Watch { Watch() }

    @MainActor final class Watch {
        private var timer: Timer?
        private var tell: (Bool) -> Void = { _ in }

        /// UIKit reports no presentation to the page underneath; once a second is asked for next to nothing.
        func watch(_ controller: UIViewController, _ tell: @escaping (Bool) -> Void) {
            self.tell = tell
            guard timer == nil else { return }
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self, weak controller] _ in
                MainActor.assumeIsolated { self?.tell(controller?.presentedViewController != nil) }
            }
            timer.tolerance = 0.5
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        }

        func stop() { timer?.invalidate(); timer = nil }
    }
}

extension View {
    /// `covered` is true while a sheet or a full-screen page lies over this view.
    func forgeCovered(_ covered: Binding<Bool>) -> some View {
        background(CoveredProbe(covered: covered).frame(width: 0, height: 0).accessibilityHidden(true))
    }
}
#endif
