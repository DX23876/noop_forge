#if os(iOS)
import BackgroundTasks
import Foundation
import StrandPush
import WhoopStore

/// The iPhone's HTTP for the self-hosted push: no redirects, bounded reads, nothing logged. `wifiOnly` keeps
/// it off cellular and other expensive or constrained networks, as Android's network constraint does.
struct URLSessionPushHTTP: PushHTTP {
    let wifiOnly: Bool

    private static let ackLimit = PushProtocol.maxAckBytes
    private static let inboxLimit = PushInbox.maxResponseBytes

    func get(_ url: String, headers: [String: String]) async -> PushDeliveryOutcome {
        // A GET is the capability request or the inbox; the inbox may be the larger of the two.
        await send(url, method: "GET", headers: headers, body: nil, limit: Self.inboxLimit)
    }

    func post(_ url: String, headers: [String: String], body: Data) async -> PushDeliveryOutcome {
        await send(url, method: "POST", headers: headers, body: body, limit: Self.ackLimit)
    }

    private func send(_ url: String, method: String, headers: [String: String], body: Data?,
                      limit: Int) async -> PushDeliveryOutcome {
        guard let target = URL(string: url) else { return .failed(PushFailure(.localData)) }
        var request = URLRequest(url: target, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 15)
        request.httpMethod = method
        request.httpBody = body
        headers.forEach { request.setValue($0.value, forHTTPHeaderField: $0.key) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = !wifiOnly
        configuration.allowsExpensiveNetworkAccess = !wifiOnly
        configuration.allowsConstrainedNetworkAccess = !wifiOnly
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        let delegate = NoRedirects()
        let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (bytes, response) = try await session.bytes(for: request)
            var data = Data()
            for try await byte in bytes {
                data.append(byte)
                // One byte past the limit is enough for the core to call the answer oversized.
                if data.count > limit { break }
            }
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            return .response(status: status, body: data)
        } catch is CancellationError {
            return .failed(PushFailure(.networkIO))
        } catch let error as URLError {
            return .failed(PushFailure(Self.code(error)))
        } catch {
            return .failed(PushFailure(.networkIO))
        }
    }

    /// The transport failure as a safe category; the URL and the system's message are never kept.
    static func code(_ error: URLError) -> PushFailureCode {
        switch error.code {
        case .cannotFindHost, .dnsLookupFailed: return .dnsLookup
        case .serverCertificateUntrusted, .serverCertificateHasBadDate, .serverCertificateNotYetValid,
             .serverCertificateHasUnknownRoot, .clientCertificateRejected, .clientCertificateRequired:
            return .tlsCertificate
        case .secureConnectionFailed: return .tlsHandshake
        case .timedOut: return .networkTimeout
        case .cannotConnectToHost: return .connectionRefused
        case .notConnectedToInternet, .internationalRoamingOff, .dataNotAllowed, .callIsActive: return .networkUnreachable
        case .networkConnectionLost: return .connectionReset
        default: return .networkIO
        }
    }

    /// A redirect is answered as the 3xx it is; the token never follows it anywhere.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}

/// Runs the self-hosted push on the iPhone: on app open, after a strap sync and from a best-effort background
/// refresh. iOS gives no guaranteed background time, so a closed app may push only when the system grants a
/// refresh; the next open catches up (`docs/PUSH_PROTOCOL.md`, Apple compatibility).
@MainActor
final class SelfHostedPushRunner {
    static let shared = SelfHostedPushRunner()

    /// The store the run reads; set once the app's repository is open.
    var storeProvider: (@MainActor () async -> WhoopStore?)?
    private var running = false

    /// One run, unless push is off, incomplete or already running. Returns whether it ended without a failure.
    @discardableResult
    func runIfReady() async -> Bool {
        guard SelfHostedPushSettingsStore.isReady, !running,
              let endpoint = SelfHostedPushSettingsStore.endpoint,
              let token = SelfHostedPushSettingsStore.token,
              let store = await storeProvider?() else { return true }
        running = true
        defer { running = false }
        SelfHostedPushSettingsStore.recordStarted()
        let http = URLSessionPushHTTP(wifiOnly: SelfHostedPushSettingsStore.wifiOnly)
        let url = endpoint.url
        let report: PushReport
        do {
            report = try await PushClient.push(
                endpoint: endpoint, token: token, sourceId: SelfHostedPushSettingsStore.sourceId(),
                store: UserDefaultsPushStore(), source: WhoopStorePushSource(store: store), http: http,
                today: PushDay.key(Date(), timeZone: .current), timeZone: .current,
                destinationStillCurrent: { SelfHostedPushSettingsStore.endpoint?.url == url })
        } catch {
            // Cancelled, or the destination changed mid-run: the next run starts clean.
            return false
        }
        if let streams = report.capabilities, let version = report.protocolVersion.flatMap(PushVersion.init(rawValue:)) {
            SelfHostedPushSettingsStore.recordCapabilities(streams, offered: version.streams.count, endpoint: endpoint)
        }
        SelfHostedPushSettingsStore.record(report)
        if case .retry = report.outcome {
            return false
        }
        await runInbox(endpoint: endpoint, token: token, http: http)
        if case .continuing = report.outcome { SelfHostedPushBackgroundScheduler.schedule(soon: true) }
        if case .terminal = report.outcome { return false }
        return true
    }

    /// The agent inbox: only with its switch on, only from this endpoint. Food blocks go to the preview queue
    /// (`FoodBlockInbox`); nothing reaches the diary until the wearer confirms it there.
    private func runInbox(endpoint: PushEndpointPolicy.ValidEndpoint, token: String, http: PushHTTP) async {
        let report = await PushInbox.run(enabled: SelfHostedPushSettingsStore.inboxEnabled, endpoint: endpoint,
                                         token: token, http: http, inbox: FoodBlockInbox.shared,
                                         store: UserDefaultsPushStore())
        for line in report.log { NSLog("SelfHostedPush %@", line) }
    }
}

/// Best-effort `BGAppRefreshTask` for the push (pattern of `HealthWritebackBackgroundScheduler`). The date is
/// only an earliest begin; iOS decides whether and when the refresh runs.
@MainActor
enum SelfHostedPushBackgroundScheduler {
    static let taskIdentifier = (Bundle.main.bundleIdentifier ?? "com.noopapp.noop") + ".selfhostedpush"

    /// Register at launch, before the first scene finishes connecting.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            let completion = Completion(task: task)
            let worker = Task { @MainActor in
                schedule()
                let succeeded = await SelfHostedPushRunner.shared.runIfReady()
                guard !Task.isCancelled else { return }
                completion.finish(success: succeeded)
            }
            task.expirationHandler = {
                worker.cancel()
                completion.finish(success: false)
            }
        }
    }

    /// One pending request while push is on; none while it is off.
    static func schedule(soon: Bool = false, now: Date = Date()) {
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: taskIdentifier)
        guard SelfHostedPushSettingsStore.isReady else { return }
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = now.addingTimeInterval(soon ? 15 * 60 : 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private final class Completion: @unchecked Sendable {
        private let task: BGTask
        private let lock = NSLock()
        private var finished = false

        init(task: BGTask) { self.task = task }

        func finish(success: Bool) {
            lock.lock()
            defer { lock.unlock() }
            guard !finished else { return }
            finished = true
            task.setTaskCompleted(success: success)
            task.expirationHandler = nil
        }
    }
}
#endif
