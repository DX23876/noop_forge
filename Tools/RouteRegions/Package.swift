// swift-tools-version:5.9
import PackageDescription

// RouteRegions: makes the region files the app finds loops in, and measures the search on them. Runs on a computer, never on a phone.
//
// The search and the file format are in `Packages/StrandTraining` (folder `Loops`). No map data lives in this repository: the README says how to
// fetch a region.
let package = Package(
    name: "routeregions",
    platforms: [.macOS(.v13)],
    products: [.library(name: "RegionBuild", targets: ["RegionBuild"])],
    dependencies: [.package(path: "../../Packages/StrandTraining")],
    targets: [
        .target(name: "RegionBuild", dependencies: ["StrandTraining"], swiftSettings: [.unsafeFlags(["-O"])]),
        .executableTarget(name: "routeregions-cli", dependencies: ["RegionBuild", "StrandTraining"]),
        .testTarget(name: "RegionBuildTests", dependencies: ["RegionBuild", "StrandTraining"]),
    ]
)
