#if os(iOS)
import SwiftUI
import UIKit

/// What a page says when it could not learn where the wearer is, with the way to change it where there is one.
struct WhereIAmNote: View {
    let answer: WhereIAm.Answer
    /// What works without it ("Choose the place on the map.").
    let instead: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        switch answer {
        case .here:
            EmptyView()
        case .refused:
            ForgeStateLine(.empty(String(localized: "Forge may not see where you are.") + " " + instead, step: (String(localized: "Open Settings"), openSettings)))
        case .notFound:
            ForgeStateLine(.empty(String(localized: "Your location was not found just now.") + " " + instead))
        }
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
    }
}
#endif
