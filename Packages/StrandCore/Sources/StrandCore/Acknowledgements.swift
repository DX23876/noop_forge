import Foundation

/// Who and what NOOP Forge credits, declared once for every platform.
///
/// The Acknowledgements screen of the Apple apps (`AcknowledgementsView`) and the Android one read this one list,
/// so the fork's credit rule holds on both from one place: when the fork adopts someone's work, they are added to
/// `contributors` below (and to `ATTRIBUTION.md`), and both platforms show them. Handles and summaries are not
/// translated, like the third-party entries. Keep the lists in step with `docs/fork/THIRD_PARTY_NOTICES.md`,
/// `NOTICE` and `ATTRIBUTION.md` by hand when a source is added, removed or its rights status changes.
public enum Acknowledgements {

    /// A person or project whose work was taken in directly: `handle` and a short `work` summary.
    public struct Contributor: Equatable, Sendable {
        public let handle: String
        public let work: String
        public init(handle: String, work: String) { self.handle = handle; self.work = work }
    }

    /// Third-party content used under its own licence: a title, what it is used for and an optional link.
    public struct Entry: Equatable, Sendable {
        public let title: String
        public let detail: String
        public let link: String?
        public init(title: String, detail: String, link: String? = nil) {
            self.title = title; self.detail = detail; self.link = link
        }
    }

    /// A library, model or ported code whose licence asks for its text to travel with every copy. `resource` names
    /// the verbatim text (`<resource>.txt`) shipped with the app. `appleOnly` and `androidOnly` mark what only one side
    /// contains, so neither claims a dependency it does not have.
    public struct BundledLicense: Equatable, Sendable {
        public let title: String
        public let detail: String
        public let link: String
        public let licenseName: String
        public let resource: String
        public let appleOnly: Bool
        public let androidOnly: Bool
        public init(title: String, detail: String, link: String, licenseName: String, resource: String,
                    appleOnly: Bool = false, androidOnly: Bool = false) {
            self.title = title; self.detail = detail; self.link = link
            self.licenseName = licenseName; self.resource = resource; self.appleOnly = appleOnly; self.androidOnly = androidOnly
        }
        /// "MIT · GRDB-LICENSE.txt": the licence and the bundled file, never translated.
        public var fileLabel: String { licenseName + " · " + resource + ".txt" }
    }

    /// A theme whose look follows another project's design: the theme's name, the project, its author's handle,
    /// a link and the project's licence. Names are not translated; each screen puts them into its own localised
    /// sentence ("The <theme> look is based on <project> by <handle>.").
    public struct ThemeCredit: Equatable, Sendable {
        public let theme: String
        public let project: String
        public let handle: String
        public let link: String
        public let licenseName: String
        public init(theme: String, project: String, handle: String, link: String, licenseName: String) {
            self.theme = theme; self.project = project; self.handle = handle
            self.link = link; self.licenseName = licenseName
        }
    }

    /// The themes whose look is credited to another project, as `ATTRIBUTION.md` lists them.
    public static let themeCredits: [ThemeCredit] = [
        ThemeCredit(theme: "Lumen", project: "Aura", handle: "@gdorgian", link: "https://github.com/gdorgian/aura",
                    licenseName: "PolyForm Noncommercial 1.0.0"),
    ]

    /// Where the full list of adopted work, with sources, is kept.
    public static let attributionURL = "https://github.com/DX23876/noop_forge/blob/main/ATTRIBUTION.md"

    /// The content entries that come before the exercise provider's own credit line.
    public static let contentEntries: [Entry] = [
        Entry(title: "MuscleMap body geometry",
              detail: "Used for the Exercise Library's muscle picker. melihcolpan / repository contributors, MIT licence.",
              link: "https://github.com/melihcolpan/MuscleMap"),
        Entry(title: "react-native-body-highlighter body geometry",
              detail: "Used for the Strength screen's muscle load map. Copyright (c) 2022 ELABBASSI Hicham, MIT licence.",
              link: "https://github.com/HichamELBSI/react-native-body-highlighter"),
        Entry(title: "ExerciseDB v1 exercise data",
              detail: "Exercise names, body parts, equipment, targets, muscle groups and instructions via hasaneyldrm/exercises-dataset. MIT licence.",
              link: "https://github.com/hasaneyldrm/exercises-dataset"),
    ]

    /// The turnable 3D figure of the exercises, credited here once instead of under every figure. The licences ask for the
    /// names, the links and that it was changed. The iPhone app and Android contain it, the Mac does not.
    public static let figureEntry = Entry(
        title: "3D exercise figure",
        // i18n: ignore licence credit, names and licence titles as the licences ask for them
        detail: "Écorché by Charleeh, CC BY-SA 4.0, modified: posed, animated and coloured for NOOP; the modified figure is under the same licence. It builds on BodyParts3D, © The Database Center for Life Science, CC BY 4.0, on Z-Anatomy, CC BY-SA 4.0, and on MakeHuman.",
        link: "https://github.com/Charleeh/ecorche")

    /// The note on exercise media, which comes after the licences.
    public static let mediaEntry = Entry(
        title: "Exercise media (images and animations)",
        detail: "© Gym visual — gymvisual.com. Not licensed to NOOP: cloning the exercises-dataset repository is not a licence to its media. NOOP never bundles these files; downloading them is an explicit, disclosed, opt-in action, and the credit line appears under every animation.")

    /// The people credited in ATTRIBUTION.md ("NOOP Forge: work adopted from other people"). Add to it when the fork
    /// adopts someone's work.
    public static let contributors: [Contributor] = [
        Contributor(handle: "@UtkuDenizAltiok", work: "Deleted-nights list, sync reminder, SDNN guard, wind-down sleep need, skin temperature once and in your unit, translations"),
        Contributor(handle: "@ayiskakov", work: "Offload data-loss fixes, Bluetooth power-off teardown, deep-sleep onset hold, delete versus re-score, trained sleep-stage model (Lab)"),
        Contributor(handle: "@kavemang", work: "Sleep marks through Shortcuts, DST tests, gravity witness, workout edits shown before the rescore"),
        Contributor(handle: "@Iskrata", work: "Absolute skin temperature on import, beat-to-beat intervals and nightly vitals in Apple Health"),
        Contributor(handle: "@gdorgian", work: "Liquid clocks stand down when still, a short last sleep stretch is kept, the Lumen theme's look and Today cards"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@mohamedchnafy-ds", work: "Weekly sets per muscle (idea), recent naps for the coach"),
        Contributor(handle: "@JohanStefanes", work: "5/MG one-shot buzz without RUN_ALARM"),
        Contributor(handle: "@christophersarmiento", work: "Strap model stamped only after a scan accepts it"),
        Contributor(handle: "@goodgord", work: "No sleep merge across a data gap"),
        Contributor(handle: "@spidervirus", work: "No startup zero heart rate"),
        Contributor(handle: "@rome6", work: "Health Connect import runner, steps without swims and rides, Effort of confirmed activities, food search fallback, AgeLess with Health Connect workouts, an Android start without waiting on the main thread, Today opening on its last figures, AgeLess with the exact age, \"No by default\" for journal entries, edit and delete for every workout on Android"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@59n", work: "One HRV value per night when the history is rebuilt in Apple Health, 5/MG history chunks kept until they arrive whole (finding, gosling)"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@sondrealf", work: "The whole day's heart rate as a Today card, an Apple Health sync that no longer hangs on an unanswered query"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@pilleuspulcher-blip", work: "Widgets that show today's Rest and Effort"),
        Contributor(handle: "@magnetarQ", work: "WHOOP 4.0 strap condition report, R11 lanes, per-second fields, beatless heart rate kept out of scores, Linux package tests, the v24 @68 and @70 fields documented, the @79, @86 and wear detector decodes, the HRV dacf1 line, the day boundary across daylight-saving changes, a faster daily analysis, unread days kept, restores swapped in one step, the Deep Timeline by calendar day, faster strap history storage, WHOOP 4.0 readings named for what they are, workout files that replace their old readings, the body clock at the right hour, the WHOOP 4.0 battery record, Deep Timeline tracks by device, the refused alarm warning on Android, strap history bounded by what the WHOOP 4.0 still holds, a problem report without a crash, pages that stay open after a restart, zoom in the Deep Timeline, blood oxygen on the WHOOP 4.0 as an experimental value"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@PelaGB17", work: "A 5.0/MG without a clock reading no longer shown as 1970"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@myUdav4iik", work: "Pages that update only when a setting they show has changed"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@stradichenko", work: "A test that the own server's answer never holds up the screen on Android"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@aa-phan", work: "A WHOOP MG recognised by its own model number on iPhone and Mac"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@vkashyap13", work: "Workout suggestions refresh after a strap sync, one Rest score per night, clearer answers to a found workout"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@vishk23", work: "5.0/MG blood oxygen readings kept for good, one vocabulary for sleep stages"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@Partixel", work: "Android notifications on the wrist, quiet hours that end at waking, the WHOOP 4.0 buzz count, quiet hours across time zones"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@cmiami", work: "Coach model lists from one shared catalogue, OpenAI through the Responses API"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@platypus45", work: "Indoor rides of the Training Studio's session library (Domestique)"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@jandroav", work: "Volume limits per kind of run (idea, vtrain)"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@garvit-pandia", work: "Calm me on Android that ends on time and slows its pace"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@xdozh", work: "Setting a WHOOP 4.0's clock step by step and reading it back (design)"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@jmwhelan", work: "Weight goals that start at a typed weight or on an earlier day"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@fadkeprasad", work: "Power-saving cadence for automatic syncs"),
        Contributor(handle: "@paradix86", work: "Italian WHOOP exports"),
        Contributor(handle: "@msff", work: "Mac menu-bar redraws"),
        Contributor(handle: "@andynilson", work: "Charge and Effort translations, day labels west of UTC, the signed optical base of the 5.0/MG"),  // i18n: ignore credit summaries are not translated
        Contributor(handle: "@matthiasthomas", work: "Sleep efficiency, Explore ranges, Rest in What works"),
        Contributor(handle: "@andremiliano", work: "Trends report on the phone"),
        Contributor(handle: "@newideas99", work: "Cheaper strap clock readout"),
        Contributor(handle: "@CreasyBear", work: "Gaps in an ECG placed by the strap's clock, beats on the strip and the comparison of readings (ideas)"),
        Contributor(handle: "@shajidahmed", work: "Config read-back check"),
        Contributor(handle: "@abhilashvadnala", work: "Day cycle on an early bedtime"),
        Contributor(handle: "@reinmaker", work: "Split-night consistency"),
        Contributor(handle: "@Billytheking954", work: "Restore rollback through the WAL"),
        Contributor(handle: "@J-Gur", work: "Health Connect permissions"),
        Contributor(handle: "@rntcruz23", work: "Connect failure message"),
        Contributor(handle: "@bartmuskala", work: "Maximum heart rate resolver"),
        Contributor(handle: "bogaczcyprien-svg, aansun, denismanulov", work: "Respiratory-rate grid, off-wrist sleep cut, an offload data-loss path"),
        Contributor(handle: "Pilleus", work: "German wording corrected across both catalogues"),
        Contributor(handle: "meta1971, OpenStrap", work: "5/MG SET_CLOCK sub-seconds, MG ECG reading"),
    ]

    /// Libraries, models and ported code inside the app whose licence asks for its text to travel with every copy.
    /// Each text ships verbatim with the app (`Strand/Resources/ThirdParty/`; the Android build packs the same
    /// folder as assets) and opens from its row.
    public static let bundledLicenses: [BundledLicense] = [
        BundledLicense(title: "GRDB.swift", detail: "SQLite database layer. Copyright (C) 2015-2024 Gwendal Roué.",
                       link: "https://github.com/groue/GRDB.swift", licenseName: "MIT", resource: "GRDB-LICENSE"),
        BundledLicense(title: "ZIPFoundation", detail: "Reads export archives during import. Copyright (c) 2017-2025 Thomas Zoechling.",
                       link: "https://github.com/weichsel/ZIPFoundation", licenseName: "MIT", resource: "ZIPFoundation-LICENSE"),
        BundledLicense(title: "MarkdownUI", detail: "Renders the coach's replies. Copyright (c) 2020 Guillermo Gonzalez.",
                       link: "https://github.com/gonzalezreal/swift-markdown-ui", licenseName: "MIT", resource: "MarkdownUI-LICENSE",
                       appleOnly: true),
        BundledLicense(title: "Swift Crypto", detail: "Cryptographic primitives. Copyright Apple Inc. and the Swift project authors.",
                       link: "https://github.com/apple/swift-crypto", licenseName: "Apache 2.0", resource: "SwiftCrypto-LICENSE"),
        BundledLicense(title: "llama.cpp", detail: "On-device inference for the coach's memory index (iPhone). Copyright (c) 2023-2026 The ggml authors.",
                       link: "https://github.com/ggml-org/llama.cpp", licenseName: "MIT", resource: "llama.cpp-LICENSE",
                       appleOnly: true),
        BundledLicense(title: "nomic-embed-text-v2-moe", detail: "On-device text embedding model for the coach's memory index (iPhone). Nomic AI.",
                       link: "https://huggingface.co/nomic-ai/nomic-embed-text-v2-moe", licenseName: "Apache 2.0",
                       resource: "nomic-embed-text-v2-moe-LICENSE", appleOnly: true),
        BundledLicense(title: "OpenStrap", detail: "The WHOOP MG ECG reading flow, ported from release v0.10.0. Copyright (c) 2026 OpenStrap.",
                       link: "https://github.com/OpenStrap/edge", licenseName: "MIT", resource: "OpenStrap-LICENSE"),
        BundledLicense(title: "Domestique", detail: "Indoor ride structures of the Training Studio, chosen and rewritten. Copyright 2026 Domestique Contributors.",  // i18n: ignore licence rows are not translated
                       link: "https://github.com/platypus45/domestique", licenseName: "Apache 2.0", resource: "Domestique-LICENSE"),
        BundledLicense(title: "three.js", detail: "Draws the turnable exercise figure. Copyright 2010-2024 Three.js Authors.",  // i18n: ignore licence rows are not translated
                       link: "https://github.com/mrdoob/three.js", licenseName: "MIT", resource: "three.js-LICENSE"),
        BundledLicense(title: "pythermalcomfort", detail: "The formulas of the heat reading. Copyright (c) 2019 Federico Tartarini.",  // i18n: ignore licence rows are not translated
                       link: "https://github.com/pythermalcomfort/pythermalcomfort", licenseName: "MIT", resource: "pythermalcomfort-LICENSE"),
        BundledLicense(title: "Tesseract", detail: "Reads labels, plans and lab reports from a photo, with its language files.",  // i18n: ignore licence rows are not translated
                       link: "https://github.com/tesseract-ocr/tesseract", licenseName: "Apache 2.0", resource: "Tesseract-LICENSE",
                       androidOnly: true),
    ]
}
