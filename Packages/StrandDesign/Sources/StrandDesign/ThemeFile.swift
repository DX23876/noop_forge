import Foundation

/// A theme file's JSON as the app reads and writes it (`Themes/SCHEMA.md`). The file writes a colour either as one
/// hex string for both appearances or as `{"light", "dark"}`; `Theme` decodes only the second form.
public enum ThemeFile {
    /// Whether `string` is a colour as a theme file writes it (`#RRGGBB` or `#RRGGBBAA`).
    public static func isHexColour(_ string: String) -> Bool {
        guard string.hasPrefix("#") else { return false }
        let digits = string.dropFirst()
        return (digits.count == 6 || digits.count == 8) && digits.allSatisfy(\.isHexDigit)
    }

    /// A theme from a theme file's JSON object, in either colour form; nil when it is not a theme.
    public static func decode(_ object: [String: Any]) -> Theme? {
        let spread = spreadColours(object)
        guard JSONSerialization.isValidJSONObject(spread),
              let data = try? JSONSerialization.data(withJSONObject: spread) else { return nil }
        return try? JSONDecoder().decode(Theme.self, from: data)
    }

    /// A theme from theme file bytes.
    public static func decode(_ data: Data) -> Theme? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return decode(object)
    }

    /// Every single hex string in `value` turned into a `{"light", "dark"}` pair of itself. A pair that is already
    /// written stays as it is.
    public static func spreadColours(_ value: Any) -> Any {
        if let string = value as? String, isHexColour(string) { return ["light": string, "dark": string] }
        if let dictionary = value as? [String: Any] {
            return isColourPair(dictionary) ? dictionary : dictionary.mapValues(spreadColours)
        }
        if let array = value as? [Any] { return array.map(spreadColours) }
        return value
    }

    /// Every `{"light", "dark"}` pair whose two colours are the same written back as one hex string, the way the
    /// bundled theme files are written.
    public static func foldColours(_ value: Any) -> Any {
        if let dictionary = value as? [String: Any] {
            if isColourPair(dictionary), let light = dictionary["light"] as? String,
               let dark = dictionary["dark"] as? String, light.uppercased() == dark.uppercased() {
                return light.uppercased()
            }
            return dictionary.mapValues(foldColours)
        }
        if let array = value as? [Any] { return array.map(foldColours) }
        return value
    }

    private static func isColourPair(_ dictionary: [String: Any]) -> Bool {
        guard dictionary.count == 2,
              let light = dictionary["light"] as? String, let dark = dictionary["dark"] as? String else { return false }
        return isHexColour(light) && isHexColour(dark)
    }
}
