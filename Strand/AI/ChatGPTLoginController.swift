#if canImport(AuthenticationServices) && canImport(Network)
import AuthenticationServices
import Foundation
import Network
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// Sign in with ChatGPT on Apple: a loopback listener on `127.0.0.1` for the length of one attempt, and the system
/// browser sheet (`ASWebAuthenticationSession`), which OpenAI requires instead of a web view.
///
/// The browser lands on `http://127.0.0.1:<port>/auth/callback`. The listener hands that request to
/// `ChatGPTLoginFlow.finish`, which checks it, exchanges the code and stores the sign-in, then answers with a small
/// page that redirects to `noop://chatgpt-signed-in`. That URL is the sheet's callback, so the sheet closes by itself.
@MainActor
final class ChatGPTLoginController: NSObject, ASWebAuthenticationPresentationContextProviding {
    /// The port OpenAI's examples use, tried first; any free port works after that, since only the port may vary.
    static let preferredPort: UInt16 = 1455

    private var listener: NWListener?
    private var webSession: ASWebAuthenticationSession?
    private var continuation: CheckedContinuation<ChatGPTLoginFlow.Outcome, Never>?
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Runs one sign-in to its end: signed in, cancelled, or failed with a reason to show.
    func signIn() async -> ChatGPTLoginFlow.Outcome {
        let port: UInt16
        do {
            port = try await startListener()
        } catch {
            return .failed(String(localized: "Couldn't start the sign-in. Try again."))
        }
        let url = ChatGPTLoginFlow.begin(port: Int(port))
        let outcome = await withCheckedContinuation { (cont: CheckedContinuation<ChatGPTLoginFlow.Outcome, Never>) in
            continuation = cont
            let web = ASWebAuthenticationSession(url: url, callbackURLScheme: ChatGPTLoginFlow.callbackScheme) {
                [weak self] _, error in
                // The sheet closes either through the redirect the callback page sends (the listener has already
                // resolved the attempt) or because the wearer closed it.
                Task { @MainActor in
                    guard let self else { return }
                    if error != nil {
                        ChatGPTLoginFlow.cancel()
                        self.resolve(.cancelled)
                    }
                }
            }
            web.presentationContextProvider = self
            // Keep the browser's ChatGPT session: a wearer already signed in to ChatGPT in Safari is not asked again.
            web.prefersEphemeralWebBrowserSession = false
            webSession = web
            if !web.start() {
                ChatGPTLoginFlow.cancel()
                resolve(.failed(String(localized: "Couldn't open the sign-in page.")))
            }
        }
        stop()
        return outcome
    }

    private func resolve(_ outcome: ChatGPTLoginFlow.Outcome) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(returning: outcome)
    }

    private func stop() {
        listener?.cancel()
        listener = nil
        webSession = nil
    }

    // MARK: Listener

    private func startListener() async throws -> UInt16 {
        do {
            return try await listen(on: NWEndpoint.Port(rawValue: Self.preferredPort)!)
        } catch {
            return try await listen(on: .any)
        }
    }

    /// Listens on `127.0.0.1` only, never on the network, and answers with the port it got.
    private func listen(on port: NWEndpoint.Port) async throws -> UInt16 {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: port)
        parameters.allowLocalEndpointReuse = true
        let listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.serve(connection) }
        }
        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<UInt16, Error>) in
            var resumed = false
            listener.stateUpdateHandler = { state in
                Task { @MainActor in
                    guard !resumed else { return }
                    switch state {
                    case .ready:
                        resumed = true
                        cont.resume(returning: listener.port?.rawValue ?? port.rawValue)
                    case .failed(let error):
                        resumed = true
                        listener.cancel()
                        cont.resume(throwing: error)
                    default:
                        break
                    }
                }
            }
            self.listener = listener
            listener.start(queue: .main)
        }
    }

    /// Reads one request, answers it, closes. Only the callback path is acted on; anything else (a favicon) gets 404.
    private func serve(_ connection: NWConnection) {
        connection.start(queue: .main)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, _ in
            Task { @MainActor in
                guard let self else { connection.cancel(); return }
                let request = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
                let target = Self.requestTarget(request)
                guard let target, ChatGPTLoginFlow.isCallback(target) else {
                    Self.respond(connection, status: "404 Not Found", body: "")
                    return
                }
                let outcome = await ChatGPTLoginFlow.finish(requestTarget: target, session: self.session)
                Self.respond(connection, status: "200 OK", body: ChatGPTLoginFlow.callbackPage(outcome))
                self.resolve(outcome)
            }
        }
    }

    /// The target of an HTTP request line, `GET /auth/callback?… HTTP/1.1`.
    nonisolated static func requestTarget(_ request: String) -> String? {
        guard let line = request.split(separator: "\r\n", maxSplits: 1).first ?? request.split(separator: "\n").first
        else { return nil }
        let parts = line.split(separator: " ")
        guard parts.count >= 2, parts[0] == "GET" else { return nil }
        return String(parts[1])
    }

    private static func respond(_ connection: NWConnection, status: String, body: String) {
        let bytes = Data(body.utf8)
        let head = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(bytes.count)\r\n"
            + "Cache-Control: no-store\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(head.utf8) + bytes, completion: .contentProcessed { _ in connection.cancel() })
    }

    // MARK: ASWebAuthenticationPresentationContextProviding

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            #if os(iOS)
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
            return scene?.keyWindow ?? scene?.windows.first ?? ASPresentationAnchor()
            #else
            return NSApplication.shared.keyWindow ?? NSApplication.shared.windows.first ?? ASPresentationAnchor()
            #endif
        }
    }
}
#endif
