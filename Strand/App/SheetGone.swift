import Foundation
#if os(iOS)
import UIKit
#endif

/// Waits until the sheet a start came from has really gone. A page presented while another one still closes is refused by the system
/// without a word: the workout ran and its page never opened. A fixed pause was too short on a busy phone.
@MainActor
enum SheetGone {
    static func wait() async {
        // The sheet takes a moment to begin closing.
        try? await Task.sleep(for: .milliseconds(450))
        #if os(iOS)
        // At most four seconds: a page that stays open on purpose must not hold the workout back for ever.
        for _ in 0..<71 where covered { try? await Task.sleep(for: .milliseconds(50)) }
        #endif
    }

    #if os(iOS)
    private static var covered: Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        let root = (scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first)?.rootViewController
        return root?.presentedViewController != nil
    }
    #endif
}
