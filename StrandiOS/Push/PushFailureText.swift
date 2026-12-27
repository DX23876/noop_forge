import Foundation
import StrandPush

/// What a failed self-hosted push says: the cause and what to check, one set of words for both phones (core op
/// `push.failureText`). Until 2026-12-27 the iPhone said "could not be reached" for eight causes Android named.
///
/// Built from a category, an HTTP status and a checked receiver code only; never an address, a body or a system message.
///
/// Analysis migration required: no. Presentation only.
enum PushFailureText {
    static func text(_ failure: PushFailure) -> String {
        let text = cause(failure)
        return failure.receiverCode.map { "\(text) (\($0))" } ?? text
    }

    private static func cause(_ failure: PushFailure) -> String {
        /// The status the receiver sent, or the usual one of the category when a stored failure has none.
        func status(_ usual: Int) -> Int { failure.httpStatus ?? usual }
        switch failure.code {
        case .dnsLookup: return String(localized: "DNS lookup failed. Check the endpoint hostname and DNS configuration.")
        case .tlsCertificate:
            return String(localized: "TLS certificate validation failed. Check the hostname, certificate chain, and expiry.")
        case .tlsHandshake:
            return String(localized: "TLS handshake failed. Check the reverse proxy, TLS versions, and cipher configuration.")
        case .networkTimeout:
            return String(localized: "Network timeout before the request completed. Check reachability and proxy timeouts.")
        case .connectionRefused:
            return String(localized: "Connection refused. Confirm the receiver is running and the proxy or backend port is listening.")
        case .networkUnreachable:
            return String(localized: "The network route is unavailable. Check Wi-Fi, routing, and firewall rules.")
        case .connectionReset:
            return String(localized: "The connection was reset. Check receiver or proxy restarts and connection timeouts.")
        case .networkIO: return String(localized: "Network I/O failed before a durable acknowledgement was received.")
        case .httpAuth:
            return String(localized: "HTTP \(status(401)): Authentication rejected. Check the bearer token and proxy Authorization forwarding.")
        case .httpNotFound:
            return String(localized: "HTTP \(status(404)): Endpoint path not found. Check the complete URL and reverse-proxy route.")
        case .httpTimeout:
            return String(localized: "HTTP \(status(408)): The receiver or proxy timed out processing the request.")
        case .httpTooLarge:
            return String(localized: "HTTP \(status(413)): Request too large. Align receiver and reverse-proxy body limits with protocol 1.0.")
        case .httpMediaType:
            return String(localized: "HTTP \(status(415)): The receiver rejected both gzip and identity NDJSON uploads.")
        case .httpProtocolRejected:
            return String(localized: "HTTP \(status(422)): The receiver rejected the protocol batch. Check its v1 schema, stream allowlist, and logs.")
        case .httpRateLimit:
            return String(localized: "HTTP \(status(429)): Receiver rate limit reached. Automatic retry uses backoff.")
        case .httpServer:
            return String(localized: "HTTP \(status(500)): Receiver or reverse-proxy server error. Check server logs and health.")
        case .httpClient:
            return String(localized: "HTTP \(status(400)): Unexpected client error. Check endpoint and reverse-proxy configuration.")
        case .capabilitiesInvalid: return String(localized: "The capability response is malformed or not protocol 1.0.")
        case .ackInvalid:
            return String(localized: "The receiver acknowledgement is malformed or does not match the submitted batch. The cursor was not advanced.")
        case .inboxInvalid: return String(localized: "The receiver's inbox answer could not be read.")
        case .localData:
            return String(localized: "A local record exceeds protocol limits or cannot be encoded exactly. No cursor was advanced.")
        case .localDatabase: return String(localized: "The local database or push-progress state could not be read or saved.")
        case .localDayTooLarge: return String(localized: "One day holds more entries than a push can carry.")
        }
    }
}
