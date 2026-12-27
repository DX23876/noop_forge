import Foundation

/// What of round B can already be opened. Every feature has a page or a place before it has content, so that the packages
/// can be built side by side; until its content is there, no list shows it, no search finds it and Extras does not offer it.
///
/// Each package keeps its own words in its own file beside this one (`PageReadyWays.swift`) and turns them to `true` in the
/// commit that fills the page. Nothing else has to change: the lists, the search and Extras of both phones read these.
/// The photo tools open a page by its route whether it is ready or not.
///
/// Analysis migration required: no.
enum PageReady {}
