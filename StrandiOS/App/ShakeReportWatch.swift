import StrandCore
import SwiftUI
import UIKit

/// Shaking the phone offers the problem report, with a picture of the page that was open. The picture is taken before
/// anything covers that page and thrown away unless the wearer says yes; nothing leaves the phone from here. When a
/// shake may ask at all is the core's rule (`ShakeReport.offers`).
@MainActor
final class ShakeReportWatch {
    static let shared = ShakeReportWatch()

    private weak var app: AppModel?
    /// One model for every shake, so a half-written report is still there after the page was closed.
    private let report = ProjectReportModel()
    private weak var page: UIViewController?
    private var lastOffer: Date?
    private var isTyping = false

    private init() {}

    func start(app: AppModel) {
        guard self.app == nil else { return }
        self.app = app
        let centre = NotificationCenter.default
        centre.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isTyping = true }
        }
        centre.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.isTyping = false }
        }
    }

    fileprivate func shaken() {
        guard let app else { return }
        let since: Double? = lastOffer.map { (at: Date) -> Double in Date().timeIntervalSince(at) }
        guard ShakeReport.offers(isOn: ShakeReport.isOn(),
                                 workoutRunning: app.session.hasLiveSession || app.liveSessionActive,
                                 reportOpen: page?.presentingViewController != nil, isTyping: isTyping,
                                 secondsSinceLast: since),
              // A question that is already open is answered first.
              let top = Self.top(), !(top is UIAlertController) else { return }
        lastOffer = Date()
        let picture = DisplayScreenshot.capturePNG().flatMap { (png: Data) -> Data? in ReportProblemView.scaled(png) }
        let ask = UIAlertController(
            title: String(localized: "Report a problem?"),
            message: String(localized: "A picture of this page, the version and your log can go with it. You see each part first and can leave it out."),
            preferredStyle: .alert)
        ask.addAction(UIAlertAction(title: String(localized: "Not now"), style: .cancel))
        let yes = UIAlertAction(title: String(localized: "Report a problem"), style: .default) { [weak self] _ in
            MainActor.assumeIsolated { self?.open(picture: picture) }
        }
        ask.addAction(yes)
        ask.preferredAction = yes
        top.present(ask, animated: true)
    }

    private func open(picture: Data?) {
        guard let app, let top = Self.top() else { return }
        report.handedPicture = picture
        // The last report may have gone without questions back, and then neither picture nor log is offered.
        report.wantsThread = true
        report.attachLog = true
        let host = UIHostingController(rootView: ShakeReportPage(model: report)
            .environmentObject(app)
            .environmentObject(app.live)
            .environmentObject(app.repo)
            .environment(\.locale, AppLanguage.activeLocale)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1))
        // The app's own light or dark, which a page opened beside SwiftUI does not inherit.
        host.overrideUserInterfaceStyle = top.traitCollection.userInterfaceStyle
        page = host
        top.present(host, animated: true)
    }

    /// The page in front, past everything that is just closing.
    private static func top() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }),
              var front = (scene.keyWindow ?? scene.windows.first)?.rootViewController else { return nil }
        while let next = front.presentedViewController, !next.isBeingDismissed { front = next }
        return front
    }
}

/// The report form as a page of its own, with the way to close it.
private struct ShakeReportPage: View {
    @ObservedObject var model: ProjectReportModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReportProblemView(model: model)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
    }
}

extension UIWindow {
    /// A shake travels up from the first responder and ends here, whatever page is open.
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { ShakeReportWatch.shared.shaken() }
    }
}
