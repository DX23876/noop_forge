import SwiftUI
import StrandDesign
import StrandTraining

/// The exercises that have a turnable 3D figure in the app bundle (`Exercise3D/`, iPhone only so far).
/// Exercises are found by the same media id the downloaded media pack uses, so nothing about a stored
/// exercise, routine or workout changes when a figure is added or taken away.
enum Exercise3DCatalog {
    static let folder: URL? = Bundle.main.url(forResource: "Exercise3D", withExtension: nil)

    private static let animations: [String: String] = {
        guard let folder, let data = try? Data(contentsOf: folder.appendingPathComponent("index.json")) else { return [:] }
        return (try? JSONDecoder().decode([String: String].self, from: data)) ?? [:]
    }()

    static func animation(for exercise: TrainingExercise) -> String? {
        exercise.mediaId.flatMap { animations[$0] }
    }

    /// Asked for by the licences of the figure (CC BY-SA 4.0, CC BY 4.0). Names, so not translated.
    static let credit = "3D: Écorché (github.com/Charleeh/ecorche), CC BY-SA 4.0, modified. BodyParts3D © DBCLS, CC BY 4.0. Z-Anatomy, CC BY-SA 4.0. MakeHuman."
}

#if os(iOS)
import WebKit

/// The figure in an exercise's instructions: it plays on its own, a sideways drag turns it, and the
/// button opens it on the whole screen where it can also be tilted and zoomed.
struct Exercise3DCard: View {
    let animation: String
    let title: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var isLarge = false

    var body: some View {
        VStack(alignment: .leading, spacing: NoopMetrics.space2) {
            Exercise3DFigure(animation: animation, isFree: false,
                             isPlaying: !motion.poseStill(reduceMotion) && !isLarge)
                .frame(maxWidth: .infinity)
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: NoopMetrics.groupedRadius, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    Button { isLarge = true } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(StrandFont.subhead.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(.regularMaterial, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(NoopMetrics.space2)
                    .accessibilityLabel(Text("Zoom in"))
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "Exercise demonstration for \(title)"))
            Text(verbatim: Exercise3DCatalog.credit)
                .font(StrandFont.footnote).foregroundStyle(StrandPalette.textTertiary)
        }
        .fullScreenCover(isPresented: $isLarge) {
            Exercise3DScreen(animation: animation, title: title, startsPlaying: !motion.poseStill(reduceMotion))
        }
    }
}

private struct Exercise3DScreen: View {
    let animation: String
    let title: String
    @State private var isPlaying: Bool
    @State private var resets = 0
    @Environment(\.dismiss) private var dismiss

    init(animation: String, title: String, startsPlaying: Bool) {
        self.animation = animation
        self.title = title
        _isPlaying = State(initialValue: startsPlaying)
    }

    var body: some View {
        NavigationStack {
            Exercise3DFigure(animation: animation, isFree: true, isPlaying: isPlaying, resets: resets)
                .ignoresSafeArea(edges: .bottom)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button(isPlaying ? "Pause" : "Resume", systemImage: isPlaying ? "pause.fill" : "play.fill") {
                            isPlaying.toggle()
                        }
                        Spacer()
                        Button("Reset", systemImage: "arrow.counterclockwise") { resets += 1 }
                    }
                }
        }
    }
}

/// Draws the figure in a web view that can reach nothing but the app's own `Exercise3D` folder.
private struct Exercise3DFigure: UIViewRepresentable {
    let animation: String
    let isFree: Bool
    let isPlaying: Bool
    var resets = 0

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(context.coordinator, forURLScheme: Coordinator.scheme)
        configuration.userContentController.add(MessageRelay(target: context.coordinator), name: Coordinator.scheme)
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.scrollView.isScrollEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false
        view.backgroundColor = UIColor(StrandPalette.surfaceRaised)
        #if DEBUG
        view.isInspectable = true
        #endif
        var page = URLComponents()
        page.scheme = Coordinator.scheme
        page.host = "app"
        page.path = "/index.html"
        page.fragment = "move=\(animation)&free=\(isFree ? 1 : 0)&play=\(isPlaying ? 1 : 0)"
        if let url = page.url { view.load(URLRequest(url: url)) }
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.apply(isPlaying: isPlaying, resets: resets, to: view)
    }

    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.configuration.userContentController.removeScriptMessageHandler(forName: Coordinator.scheme)
    }

    @MainActor
    final class Coordinator: NSObject, WKNavigationDelegate, WKURLSchemeHandler {
        static let scheme = "forge3d"
        private var isReady = false
        private var wanted = (isPlaying: true, resets: 0)
        private var applied: (isPlaying: Bool, resets: Int)?
        private var open: Set<ObjectIdentifier> = []

        func apply(isPlaying: Bool, resets: Int, to view: WKWebView) {
            wanted = (isPlaying, resets)
            send(to: view)
        }

        private func send(to view: WKWebView) {
            guard isReady else { return }
            if applied?.isPlaying != wanted.isPlaying { view.evaluateJavaScript("forge.play(\(wanted.isPlaying))") }
            if let applied, applied.resets != wanted.resets { view.evaluateJavaScript("forge.reset()") }
            applied = wanted
        }

        func received(_ message: WKScriptMessage) {
            guard let body = message.body as? [String: String], let kind = body["kind"] else { return }
            if kind == "ready", let view = message.webView {
                isReady = true
                applied = (wanted.isPlaying, wanted.resets)
                view.evaluateJavaScript("forge.play(\(wanted.isPlaying))")
            }
            #if DEBUG
            print("Exercise3D \(kind) \(body["detail"] ?? "")")
            #endif
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            action.request.url?.scheme == Self.scheme ? .allow : .cancel
        }

        // The system may end the web process of a page in the background; draw the figure again then.
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            isReady = false
            webView.reload()
        }

        func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
            let id = ObjectIdentifier(task)
            open.insert(id)
            guard let url = task.request.url, let folder = Exercise3DCatalog.folder?.standardizedFileURL else {
                return task.didFailWithError(URLError(.fileDoesNotExist))
            }
            let file = folder.appendingPathComponent(url.path).standardizedFileURL
            guard file.path.hasPrefix(folder.path + "/") else {
                return task.didFailWithError(URLError(.noPermissionsToReadFile))
            }
            Task {
                let data = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: file, options: .mappedIfSafe) }.value
                guard open.remove(id) != nil else { return }
                guard let data, let answer = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: [
                    "Content-Type": Self.contentType(file.pathExtension), "Content-Length": String(data.count),
                    "Access-Control-Allow-Origin": "*",
                ]) else { return task.didFailWithError(URLError(.fileDoesNotExist)) }
                task.didReceive(answer)
                task.didReceive(data)
                task.didFinish()
            }
        }

        func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
            open.remove(ObjectIdentifier(task))
        }

        private static func contentType(_ fileExtension: String) -> String {
            switch fileExtension {
            case "html": "text/html; charset=utf-8"
            case "js": "text/javascript; charset=utf-8"
            case "json": "application/json"
            default: "application/octet-stream"
            }
        }
    }

    /// The content controller keeps its handler alive; this one does not keep the coordinator alive.
    private final class MessageRelay: NSObject, WKScriptMessageHandler {
        weak var target: Coordinator?
        init(target: Coordinator) { self.target = target }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            target?.received(message)
        }
    }
}
#endif
