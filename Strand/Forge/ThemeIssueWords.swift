#if os(iOS)
import Foundation
import StrandCore

/// A theme check's issue in plain words: which part of the theme it is about, by the name the editor gives that part,
/// and what it means for the wearer. No key names; the only numbers are a contrast that is too low and the one it needs.
enum ThemeIssueWords {
    static func text(for issue: ThemeIssue, in object: [String: Any]?) -> String {
        let path = normalisedPath(issue.path)
        let part = partName(path)
        let first = issue.args.first ?? ""
        switch issue.code {
        case "notJSON", "tooDeep":
            return notReadable
        case "wrongType" where path.isEmpty:
            return notATheme
        case "tooLarge":
            return String(localized: "This file is too large to be a theme.")
        case "wrongSchema":
            return String(localized: "This theme was made for another version of the app.")
        case "missingKey":
            return String(localized: "\(part) is missing from the file.")
        case "badHex":
            return String(localized: "\(part) is not a colour the app can read.")
        case "badId":
            return String(localized: "The file's internal name for the theme is not valid.")
        case "reservedId":
            return String(localized: "Another theme here already uses the file's internal name for the theme.")
        case "nameEmpty":
            return String(localized: "The theme needs a name.")
        case "nameTooLong":
            return String(localized: "The name is too long.")
        case "familyName":
            return String(localized: "A font name in this file could not be read.")
        case "accentPair":
            return String(localized: "The accent needs a second colour for the text on it.")
        case "outOfRange":
            return String(localized: "\(part) was outside what the app can draw and was adjusted.")
        case "unknownKey":
            return String(localized: "The file has parts this app does not know. They are kept but not used.")
        case "duplicateKey":
            return String(localized: "Part of the file is written twice. The last one is used.")
        case "unknownFont":
            let family = first.isEmpty ? (value(at: path, in: object) as? String ?? "") : first
            if family.isEmpty {
                return String(localized: "A font of this theme is not on this phone. A built-in font is used instead.")
            }
            return String(localized: "The font \(family) is not on this phone. A built-in font is used instead.")
        case "lowContrast":
            // Args: the appearance, the fill the text sits on, the ratio, the floor and a colour that passes.
            let fill = issue.args.count > 1 ? issue.args[1] : ""
            let what: String
            switch fill {
            case "canvas": what = String(localized: "\(part) is hard to read on the background.")
            case "surface", "surfaceTop", "surfaceBottom", "inset", "surfaceUnderGlass":
                what = String(localized: "\(part) is hard to read on the cards.")
            case "accent": what = String(localized: "\(part) is hard to read on the accent colour.")
            default: what = String(localized: "\(part) is hard to read.")
            }
            let fix = issue.args.count > 4 && !issue.args[4].isEmpty ? String(localized: "Try the colour \(issue.args[4]).") : nil
            return [what, measured(issue.args), fix].compactMap { $0 }.joined(separator: " ")
        case "stagesTooClose":
            return [String(localized: "Two neighbouring sleep stages look too much alike."), measured(issue.args),
                    String(localized: "Make one lighter or darker, or give the stages heights or patterns of their own.")]
                .compactMap { $0 }.joined(separator: " ")
        case "unknownBackground":
            return String(localized: "This app does not have the background this theme names. The page stays plain.")
        case "scriptFallbackUncovered", "scriptUncovered":
            return String(localized: "The font \(first) lacks letters some languages of the app need. Those words show in another font.")
        default:
            // wrongType, unknownValue, skyFrames, skyHours and any code added later.
            return issue.severity == .error ? String(localized: "\(part) could not be read.")
                                            : String(localized: "Check \(part).")
        }
    }

    /// The contrast a check measured and the one it wants, in the appearance it looked at.
    private static func measured(_ args: [String]) -> String? {
        guard args.count > 3 else { return nil }
        return args[0] == "dark" ? String(localized: "The contrast in dark mode is \(args[2]) and should be at least \(args[3]).")
                                 : String(localized: "The contrast in light mode is \(args[2]) and should be at least \(args[3]).")
    }

    /// A file that is not JSON at all (or nested past what the check reads).
    static var notReadable: String {
        String(localized: "This file cannot be read. A theme file is a text file whose name ends in .json.")
    }

    /// A file that is JSON but does not hold a theme the app can draw.
    static var notATheme: String {
        String(localized: "This file can be read, but it does not hold a theme.")
    }

    /// The part of the theme a path points into, by the names the editor uses. A colour's `light` or `dark` half is
    /// named by its colour.
    static func partName(_ path: String) -> String {
        let keys = path.split(separator: ".").map(String.init).filter { $0 != "light" && $0 != "dark" }
        let last = keys.last ?? ""
        let group = keys.first ?? ""
        switch group {
        case "name", "id": return String(localized: "The name")
        case "scheme": return String(localized: "Light or dark")
        case "fonts": return String(localized: "A font")
        case "radii": return String(localized: "Corner rounding")
        case "spacing": return String(localized: "Page margin")
        case "pageGlow": return String(localized: "Page glow")
        case "sectionLabel": return String(localized: "Section labels")
        case "card": return String(localized: "The card edge")
        case "ring": return String(localized: "The rings")
        case "scene": return String(localized: "The sky")
        case "scriptFallbacks": return String(localized: "A font")
        case "typography": return String(localized: "Text sizes")
        case "tabBar": return String(localized: "The tab bar")
        case "washes": return String(localized: "Page colours")
        case "charts": return String(localized: "Chart colours")
        case "sleepStages": return String(localized: "Sleep stages")
        case "rating": return String(localized: "Rating colours")
        case "header": return String(localized: "Text sizes")
        case "night": return String(localized: "The sky")
        case "background": return String(localized: "Background")
        case "controls": return String(localized: "Buttons and icons")
        case "chrome": return String(localized: "Highlights and shadows")
        case "palette":
            let second = keys.count > 1 ? keys[1] : ""
            if second == "areas" { return String(localized: "Area colours") }
            if second == "status" { return String(localized: "Warning colours") }
            if second == "chartRange" || last.hasPrefix("metric") { return String(localized: "Chart colours") }
        default: break
        }
        if last.hasPrefix("charge") || last == "chargeLine" { return String(localized: "Charge") }
        if last.hasPrefix("effort") || last == "ringEffort" { return String(localized: "Effort") }
        if last.hasPrefix("rest") || last == "ringRest" { return String(localized: "Rest") }
        switch last {
        case "canvas": return String(localized: "Background")
        case "surface", "surfaceTop", "surfaceBottom", "inset": return String(localized: "Card")
        case "border", "borderHighlight", "divider": return String(localized: "The card edge")
        case "accent", "onAccent", "onAccentFixed": return String(localized: "Accent colour")
        case "primaryText": return String(localized: "Main text")
        case "secondaryText": return String(localized: "Second text")
        case "tertiaryText": return String(localized: "Quiet text")
        default: return String(localized: "A part of the theme")
        }
    }

    /// A path as dots between keys, without list positions (`scene.sky[2].hour` is `scene.sky.hour`).
    static func normalisedPath(_ raw: String) -> String {
        let separators = CharacterSet(charactersIn: "[]")
        return raw.components(separatedBy: separators).flatMap { $0.split(separator: ".").map(String.init) }
            .filter { !$0.isEmpty && Int($0) == nil }
            .joined(separator: ".")
    }

    /// The value at a dotted path in a theme file's object.
    static func value(at path: String, in object: [String: Any]?) -> Any? {
        var current: Any? = object
        for key in path.split(separator: ".") {
            current = (current as? [String: Any])?[String(key)]
        }
        return current
    }
}
#endif
