#if DEBUG
import notify
import UIKit

/// For the pictures of the website, debug builds only. `--demo-scroll-steps`: each `notifyutil -p com.noopapp.noopai.demo.scroll` scrolls the page in front 360 pt down.
@MainActor enum DemoScrollSteps {
    static func start() {
        guard CommandLine.arguments.contains("--demo-scroll-steps") else { return }
        var token: Int32 = 0
        notify_register_dispatch("com.noopapp.noopai.demo.scroll", &token, .main) { _ in
            MainActor.assumeIsolated { step() }
        }
    }

    private static func step() {
        let window = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow)
        guard let window else { return }
        var found: [UIScrollView] = []
        func walk(_ view: UIView) {
            if view.isHidden || view.alpha < 0.01 { return }
            if let scroll = view as? UIScrollView, scroll.bounds.width > window.bounds.width * 0.8,
               scroll.bounds.height > window.bounds.height * 0.5,
               scroll.contentSize.height > scroll.bounds.height + 1 { found.append(scroll) }
            view.subviews.forEach(walk)
        }
        walk(window)
        guard let scroll = found.last else { return }   // the last one drawn is the one in front
        let end = scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.height
        let next = min(scroll.contentOffset.y + 360, end)
        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: max(next, scroll.contentOffset.y)), animated: false)
    }
}
#endif
