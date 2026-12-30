#if os(iOS)
import SwiftUI

/// Before the first point goes to Apple: what is sent and what works without it. Asked once; the switch under the map changes the answer.
struct PlanRouteConsent: View {
    let answer: (Bool) -> Void

    var body: some View {
        NavigationStack {
            ForgeConsentPage(title: String(localized: "Let the line follow paths?"),
                             text: String(localized: "Forge can ask Apple Maps for the way between the points you set. Without it you get straight lines."),
                             points: [.init(symbol: "mappin.and.ellipse", text: String(localized: "Apple gets the points of the route you plan and whether you ride or go on foot.")),
                                      .init(symbol: "lock", text: String(localized: "Your name, your workouts and your health data are not sent.")),
                                      .init(symbol: "wifi", text: String(localized: "It needs the internet. Apple sees the address of your connection, as every website does."))],
                             yes: String(localized: "Follow paths"), no: String(localized: "Straight lines"),
                             takenBack: String(localized: "You can change this under the map at any time."),
                             tint: ForgeColor.trainingAccent, onYes: { answer(true) }, onNo: { answer(false) })
        }
    }
}
#endif
