#if os(iOS)
import SwiftUI

/// The doses due now, to tick right in the plus. Package W10, shown on top of the plus (W9). Draws nothing while the medication
/// plan is off (`ExtraSwitches`) or its page is locked and not opened.
///
/// Empty until its package fills it; an empty view takes no room on the page that holds it.
///
/// Analysis migration required: no.
struct DueDoses: View {
    var body: some View {
        EmptyView()
    }
}
#endif
