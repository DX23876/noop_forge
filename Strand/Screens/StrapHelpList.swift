import SwiftUI

/// The list to tick off when the strap does not connect (`strap.help`, `strap.helpTick`). Package W11. The iPhone shows it
/// as a page of its own (`ForgeRoute.strapHelp`), from the strap warning, Strap health and Help.
///
/// Empty until its package fills it: `PageReady.strapHelp` keeps it out of the search until then.
///
/// Analysis migration required: no.
struct StrapHelpList: View {
    var body: some View { EmptyView() }
}
