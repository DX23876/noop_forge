// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "StrandDesign",
    // The package carries its OWN string catalog (Sources/StrandDesign/Resources/Localizable.xcstrings).
    // defaultLocalization is what makes SPM build the localized resource bundle at all; every
    // String(localized:) in the package passes `bundle: .module` so lookups hit that catalog instead of
    // silently falling back to the host app's main bundle (where package-only keys do not exist).
    defaultLocalization: "en",
    platforms: [.macOS(.v13), .iOS(.v16), .watchOS(.v10)],
    products: [.library(name: "StrandDesign", targets: ["StrandDesign"])],
    dependencies: [],
    targets: [
        // Fonts are copied as a folder, so each family keeps its own directory and its own OFL.txt (processing
        // flattens the bundle and refuses two files of one name). Everything else is processed as before.
        .target(name: "StrandDesign", resources: [
            .process("Resources/Localizable.xcstrings"),
            .process("Resources/MuscleMapPaths.json"),
            .process("Resources/MuscleMapPaths.LICENSE"),
            .copy("Resources/Fonts"),
            // The scenes' places, one file each, which Android reads as a byte copy (Tools/gen_themes.py).
            .copy("Resources/Scenes"),
        ]),
        .testTarget(name: "StrandDesignTests", dependencies: ["StrandDesign"]),
    ]
)
