import Foundation

/// Reads a spoken sentence into log intents. Deterministic: the same sentence, locale and context always
/// give the same reading.
public enum UtteranceParser {
    public static func parse(_ text: String, locale: String, context: UtteranceContext = .init()) -> UtteranceParse {
        .none
    }
}
