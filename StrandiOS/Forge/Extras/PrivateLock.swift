#if os(iOS)
import LocalAuthentication
import SwiftUI
import UIKit

/// What can be locked. The first three are locked until the wearer takes the lock off; the cycle and the health records
/// had none, so there it is only offered.
enum PrivateArea: String, CaseIterable, Identifiable {
    case sober, medication, bodyScan, cycle, healthRecords
    var id: String { rawValue }

    var key: String { "lock." + rawValue }
    var lockedByDefault: Bool { [.sober, .medication, .bodyScan].contains(self) }

    var page: AppPages.ID {
        switch self {
        case .sober: return .sober
        case .medication: return .medication
        case .bodyScan: return .bodyScan
        case .cycle: return .cycle
        case .healthRecords: return .healthRecords
        }
    }
}

/// The lock of the private pages: the phone's own check (Face ID, Touch ID, or the phone's code), once per area until the
/// app leaves the screen, and a cover over everything in the app switcher while a private page is open.
///
/// The settings stay on this phone and are not in a backup: a new phone locks again by itself.
///
/// Analysis migration required: no. Presentation only.
@MainActor
final class PrivateLock: ObservableObject {
    static let shared = PrivateLock()

    enum Outcome { case opened, refused, noCode }

    /// Opened since the app came to the front.
    @Published private(set) var opened: Set<PrivateArea> = []
    @Published private(set) var locked: Set<PrivateArea> = PrivateLock.read()
    /// How many private pages are on screen now.
    private var showing = 0
    private var cover: UIWindow?

    private init() {
        #if DEBUG
        // The photo tools cannot answer the phone's check: the demo opens the pages, `--demo-locked` shows the lock.
        let args = CommandLine.arguments
        if args.contains("--demo-seed") || args.contains("--demo-data"), !args.contains("--demo-locked") {
            opened = Set(PrivateArea.allCases)
        }
        #endif
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivateLock.shared.opened = [] }
        }
        // Before the picture for the app switcher is taken.
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivateLock.shared.raiseCover() }
        }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { PrivateLock.shared.cover = nil }
        }
    }

    func isOpen(_ area: PrivateArea) -> Bool { !locked.contains(area) || opened.contains(area) }

    /// The phone's own check. A phone without a code cannot check anything and says so.
    func open(_ area: PrivateArea) async -> Outcome {
        let outcome = await check()
        if outcome == .opened { opened.insert(area) }
        return outcome
    }

    /// Without the check, by the button on a phone that has no code.
    func openUnchecked(_ area: PrivateArea) { opened.insert(area) }

    /// Putting a lock on needs nothing but a phone that can open it again; without a code it stays off and the page says why.
    /// Taking it off needs the check, else anybody holding the phone could do it.
    func setLocked(_ on: Bool, _ area: PrivateArea) async -> Outcome {
        if on, !LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) { return .noCode }
        var outcome = Outcome.opened
        if !on, !opened.contains(area) { outcome = await check() }
        // Without a code there is nothing to check, so there a lock can go.
        guard outcome != .refused else { return .refused }
        UserDefaults.standard.set(on, forKey: area.key)
        locked = Self.read()
        // Locked just now: the next visit asks.
        if on { opened.remove(area) }
        return outcome
    }

    func showed() { showing += 1 }
    func hid() { showing = max(0, showing - 1) }

    private func check() async -> Outcome {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.passcodeNotSet.rawValue ? .noCode : .refused
        }
        let passed = try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Open your private pages"))
        return passed == true ? .opened : .refused
    }

    private static func read() -> Set<PrivateArea> {
        Set(PrivateArea.allCases.filter { UserDefaults.standard.object(forKey: $0.key) as? Bool ?? $0.lockedByDefault })
    }

    /// A window over everything, sheets included.
    private func raiseCover() {
        guard showing > 0, cover == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .background })
        else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.rootViewController = UIHostingController(rootView: PrivateCover())
        window.isHidden = false
        cover = window
    }
}

/// What the app switcher sees in place of a private page.
private struct PrivateCover: View {
    var body: some View {
        ZStack {
            ForgeColor.canvas.ignoresSafeArea()
            Image(systemName: "lock.fill").font(.system(.largeTitle, weight: .semibold)).foregroundStyle(ForgeColor.secondary)
        }
        .accessibilityHidden(true)
    }
}
#endif
