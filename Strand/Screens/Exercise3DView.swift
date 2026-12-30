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

    /// The small picture of the figure for lists, nil where the exercise has none.
    static func still(for exercise: TrainingExercise) -> URL? {
        guard let folder, let name = animation(for: exercise) else { return nil }
        return folder.appendingPathComponent("stills/\(name).webp")
    }

    /// True where the figure shows the whole catalogue, so nothing has to be downloaded to see an exercise.
    static var coversCatalog: Bool { animations.count >= 1000 }

    /// True while only some exercises have a figure, so the library offers to list just those.
    static var isPartial: Bool { !animations.isEmpty && animations.count < 1000 }
}

#if os(iOS)
import WebKit

/// The figure in an exercise's instructions: it plays on its own, a sideways drag turns it, and the
/// button opens it on the whole screen where it can also be tilted and zoomed.
struct Exercise3DCard: View {
    let animation: String
    let title: String
    var height: CGFloat = 340
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var motion = NoopMotionState.shared
    @State private var isLarge = false

    var body: some View {
        Exercise3DFigure(animation: animation, isFree: false,
                         isPlaying: !motion.poseStill(reduceMotion))
            .frame(maxWidth: .infinity)
            .frame(height: height)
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
        // The figure stands before a light wall in either appearance; the buttons on it have to be readable there.
        // Through the environment: a preferred scheme would stay on the page below after closing.
        .environment(\.colorScheme, .light)
    }
}

/// A place on the screen for the figure. There is only one drawing of it in the whole app
/// (`Exercise3DStage`); it moves to whichever place came on the screen last.
private struct Exercise3DFigure: UIViewRepresentable {
    let animation: String
    let isFree: Bool
    let isPlaying: Bool
    var resets = 0

    func makeUIView(context: Context) -> Exercise3DHolder {
        Exercise3DHolder(wish: .init(animation: animation, isFree: isFree, isPlaying: isPlaying, resets: resets))
    }

    func updateUIView(_ view: Exercise3DHolder, context: Context) {
        view.wish = .init(animation: animation, isFree: isFree, isPlaying: isPlaying, resets: resets)
        Exercise3DStage.shared.changed(view)
    }

    static func dismantleUIView(_ view: Exercise3DHolder, coordinator: ()) {
        Exercise3DStage.shared.leave(view)
    }
}

private final class Exercise3DHolder: UIView {
    struct Wish: Equatable {
        var animation: String
        var isFree: Bool
        var isPlaying: Bool
        var resets: Int
    }

    var wish: Wish
    let spinner = UIActivityIndicatorView(style: .medium)
    private var still: UIView?

    init(wish: Wish) {
        self.wish = wish
        super.init(frame: .zero)
        backgroundColor = UIColor(StrandPalette.surfaceRaised)
        spinner.hidesWhenStopped = true
        addSubview(spinner)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        spinner.center = CGPoint(x: bounds.midX, y: bounds.midY)
    }

    // A page that is covered by another one leaves the window and comes back to it later.
    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil { Exercise3DStage.shared.leave(self) } else { Exercise3DStage.shared.enter(self) }
    }

    /// Takes the drawing in; it stays hidden until it shows this place's exercise.
    func take(_ figure: UIView) {
        still?.removeFromSuperview()
        still = nil
        figure.frame = bounds
        figure.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        insertSubview(figure, belowSubview: spinner)
    }

    /// Keeps a picture of the figure while the drawing itself moves on, so a closing page does not go blank.
    func give(_ figure: UIView) {
        guard figure.superview === self, window != nil, figure.alpha > 0,
              let picture = figure.snapshotView(afterScreenUpdates: false) else { return }
        picture.frame = bounds
        insertSubview(picture, belowSubview: spinner)
        still = picture
    }
}

/// The one drawing of the figure: a web view that can reach nothing but the app's own `Exercise3D` folder.
/// It is kept while exercises are looked at, so only the first one has to be prepared, and two pages never
/// draw at the same time.
@MainActor
final class Exercise3DStage: NSObject {
    static let shared = Exercise3DStage()
    private static let scheme = "forge3d"

    private var view: WKWebView?
    private var isReady = false
    private weak var holder: Exercise3DHolder?
    private var sent: Exercise3DHolder.Wish?
    private var open: Set<ObjectIdentifier> = []
    private var release: Task<Void, Never>?

    private override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self, selector: #selector(memoryIsShort), name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
    }

    /// Prepares the figure before an exercise is opened.
    func warm() {
        guard Exercise3DCatalog.folder != nil, view == nil else { return }
        makeView()
        releaseLater()
    }

    fileprivate func enter(_ new: Exercise3DHolder) {
        release?.cancel()
        if view == nil { makeView() }
        guard let view else { return }
        if holder !== new {
            holder?.give(view)
            holder = new
            new.take(view)
            sent = nil
        }
        send()
    }

    fileprivate func changed(_ place: Exercise3DHolder) {
        if place === holder { send() }
    }

    fileprivate func leave(_ place: Exercise3DHolder) {
        guard place === holder else { return }
        holder = nil
        sent = nil
        view?.removeFromSuperview()
        if isReady { run("forge.sleep(true)") }
        releaseLater()
    }

    private func releaseLater() {
        release?.cancel()
        release = Task { [weak self] in
            try? await Task.sleep(for: .seconds(120))
            guard !Task.isCancelled else { return }
            self?.memoryIsShort()
        }
    }

    @objc private func memoryIsShort() {
        guard holder == nil else { return }
        discard()
    }

    private func discard() {
        view?.stopLoading()
        view?.removeFromSuperview()
        view = nil
        isReady = false
        sent = nil
        open = []
    }

    private func makeView() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(self, forURLScheme: Self.scheme)
        configuration.userContentController.add(self, name: Self.scheme)
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 360, height: 300), configuration: configuration)
        view.navigationDelegate = self
        view.scrollView.isScrollEnabled = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.isOpaque = false
        view.backgroundColor = .clear
        #if DEBUG
        view.isInspectable = true
        #endif
        self.view = view
        if let url = URL(string: "\(Self.scheme)://app/index.html") { view.load(URLRequest(url: url)) }
    }

    /// Tells the page what the current place wants, only what is new to it.
    private func send() {
        guard let holder, let view else { return }
        let wish = holder.wish, old = sent
        if old?.animation != wish.animation {
            view.alpha = 0
            holder.spinner.startAnimating()
        }
        guard isReady, wish != old else { return }
        sent = wish
        if old == nil { run("forge.sleep(false)") }
        if old?.isPlaying != wish.isPlaying { run("forge.play(\(wish.isPlaying))") }
        if old?.animation != wish.animation || old?.isFree != wish.isFree {
            run("forge.show('\(wish.animation)', \(wish.isFree))")
        } else if old?.resets != wish.resets {
            run("forge.reset()")
        }
    }

    private func run(_ script: String) { view?.evaluateJavaScript(script) }

    private func received(_ kind: String, _ detail: String) {
        switch kind {
        case "ready":
            isReady = true
            if holder == nil { run("forge.sleep(true)") } else { send() }
        case "shown" where detail == holder?.wish.animation:
            holder?.spinner.stopAnimating()
            view?.alpha = 1
        case "failed":
            holder?.spinner.stopAnimating()
            if !isReady { discard() }
        default: break
        }
        #if DEBUG
        print("Exercise3D \(kind) \(detail)")
        #endif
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

extension Exercise3DStage: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.webView === view, let body = message.body as? [String: String], let kind = body["kind"] else { return }
        received(kind, body["detail"] ?? "")
    }
}

extension Exercise3DStage: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        action.request.url?.scheme == Self.scheme ? .allow : .cancel
    }

    // The system may end the web process of a page in the background; draw the figure again when it is needed.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        guard webView === view else { return }
        let place = holder
        holder = nil
        discard()
        if let place { enter(place) }
    }
}

extension Exercise3DStage: WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        let id = ObjectIdentifier(task)
        guard let url = task.request.url, let folder = Exercise3DCatalog.folder?.standardizedFileURL else {
            return task.didFailWithError(URLError(.fileDoesNotExist))
        }
        let file = folder.appendingPathComponent(url.path).standardizedFileURL
        guard file.path.hasPrefix(folder.path + "/") else {
            return task.didFailWithError(URLError(.noPermissionsToReadFile))
        }
        open.insert(id)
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
}
#endif
