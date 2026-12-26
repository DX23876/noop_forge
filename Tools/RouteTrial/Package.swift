// swift-tools-version:5.9
import PackageDescription

// RouteTrial: can a phone find a loop that fits today's training, from open map data and without network?
//
// A trial, not a feature. Nothing in `Packages/` or in either app depends on it, and no map data lives in this repository:
// the README says how to fetch a region. The result is in `docs/fork/handoff/core-year-routes.md`.
let package = Package(
    name: "routetrial",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RouteTrial", targets: ["RouteTrial"])],
    dependencies: [
        // Only for the plan's own words: which session is on today. The way network and the search need nothing.
        .package(path: "../../Packages/StrandTraining"),
    ],
    targets: [
        .target(name: "RouteTrial", swiftSettings: [.unsafeFlags(["-O"])]),
        .target(name: "RoutePlan", dependencies: ["RouteTrial", "StrandTraining"]),
        .executableTarget(name: "routetrial-cli", dependencies: ["RouteTrial", "RoutePlan"]),
        .testTarget(name: "RouteTrialTests", dependencies: ["RouteTrial", "RoutePlan"]),
    ]
)
