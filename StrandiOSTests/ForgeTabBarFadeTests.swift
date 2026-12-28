import StrandDesign
import SwiftUI
import UIKit
import XCTest
@testable import NOOP_Staging

/// A tab's stack under the fade above the tab bar. In the light look, and in a theme with a fade of its own (Lumen), the
/// first tab opened after a start stayed empty: SwiftUI made the stack's controller and never put its page into it.
@MainActor
final class ForgeTabBarFadeTests: XCTestCase {
    private final class Shell: ObservableObject { @Published var tab = 0 }

    private struct Tabs: View {
        @ObservedObject var shell: Shell

        var body: some View {
            TabView(selection: $shell.tab) {
                ForEach(0..<5, id: \.self) { tag in
                    NavigationStack { page(tag).toolbar(.hidden, for: .navigationBar) }
                        .modifier(ForgeTabBarFadeHost(forge: true))
                        .tabItem { Label("Tab \(tag)", systemImage: "circle") }
                        .tag(tag)
                }
            }
        }

        private func page(_ tag: Int) -> some View {
            // The backdrop and scrim every tab's page has: with a plain page the fault did not show.
            ScrollView { Text(verbatim: "Page \(tag)").frame(maxWidth: .infinity, minHeight: 2_000) }
                .background(ForgeBackground(tab: .health))
                .overlay { ForgeStatusBarScrim(tab: .health) }
        }
    }

    func testATabOpenedForTheFirstTimeHasItsPage() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let key = NoopVisualStyle.ForgeColorProfile.storageKey
        let before = UserDefaults.standard.string(forKey: key)
        defer { UserDefaults.standard.set(before, forKey: key) }
        for (profile, style) in [(NoopVisualStyle.ForgeColorProfile.colorful, UIUserInterfaceStyle.light), (.lumen, .dark)] {
            UserDefaults.standard.set(profile.rawValue, forKey: key)
            for tab in [2, 4] {
                let shell = Shell()
                let window = UIWindow(windowScene: scene)
                window.overrideUserInterfaceStyle = style
                window.rootViewController = UIHostingController(rootView: Tabs(shell: shell))
                window.makeKeyAndVisible()
                try await Task.sleep(nanoseconds: 400_000_000)
                shell.tab = tab
                try await Task.sleep(nanoseconds: 600_000_000)
                let shown = stacks(in: window.rootViewController).filter { $0.viewIfLoaded?.window != nil }
                XCTAssertEqual(shown.count, 1, "tab \(tab): one stack is on screen")
                XCTAssertFalse(shown.contains { $0.viewControllers.isEmpty }, "tab \(tab), \(profile.rawValue): the stack is empty")
                window.isHidden = true
            }
        }
    }

    private func stacks(in controller: UIViewController?) -> [UINavigationController] {
        guard let controller else { return [] }
        return ([controller as? UINavigationController].compactMap { $0 }) + controller.children.flatMap { stacks(in: $0) }
    }
}
