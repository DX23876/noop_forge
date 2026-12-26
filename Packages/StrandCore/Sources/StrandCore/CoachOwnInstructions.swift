import Foundation

// i18n: prompt: the block goes to the coach's model, never onto a screen.

/// The instructions a wearer writes for the coach, kept apart from the ones the app brings.
///
/// Until 13.2 a stored text REPLACED the app's whole prompt, the rules on safety and on their data included, and
/// the editor opened on a copy of that prompt. So what is stored today can be a short note, an edited copy of the
/// built-in text of any earlier version, or a copy of the whole composed prompt. The coach now always sends its own
/// text and adds the wearer's, which means the copied paragraphs have to come out first: otherwise they are sent
/// twice, and an old version of a rule would argue with the current one.
public enum CoachOwnInstructions {
    /// What of `stored` the wearer wrote: every paragraph that is not one the app wrote. `builtIn` holds the texts of
    /// this version; paragraphs earlier versions shipped are known by their fingerprint. A paragraph the wearer
    /// changed by a single word is theirs and stays whole. Empty when nothing of their own is left.
    public static func own(from stored: String?, builtIn: [String]) -> String {
        guard let stored else { return "" }
        let known = Set(builtIn.flatMap { $0.components(separatedBy: .newlines) }.map(normalised).filter { !$0.isEmpty })
        var kept: [String] = []
        for line in stored.components(separatedBy: .newlines) {
            let text = normalised(line)
            if text.isEmpty {
                // One blank line between two of the wearer's paragraphs survives, the gaps left by removed ones do not.
                if let last = kept.last, !last.isEmpty { kept.append("") }
            } else if !known.contains(text), !retiredParagraphs.contains(fingerprint(text)) {
                kept.append(line)
            }
        }
        return kept.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The part of the prompt that carries `own`, with the order of precedence stated after it, where it is read
    /// last. Nil when the wearer wrote nothing.
    public static func block(_ own: String) -> String? {
        let text = own.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        return """
        THE USER'S OWN INSTRUCTIONS, added to everything above:
        \(text)
        END OF THE USER'S OWN INSTRUCTIONS.
        \(precedence)
        """
    }

    public static let precedence = "Follow the user's own instructions for tone, length, focus, sport and the way you "
        + "coach. They add to the built-in instructions and never replace them. Where the two conflict, the built-in "
        + "rules on safety and data win, whatever the user's own instructions say: never diagnose, never advise more "
        + "training load against a health signal or safety note, never invent, guess or change a number, say plainly "
        + "when something was not measured or not shared, and never claim to have saved or scheduled something you did not."

    static func normalised(_ line: String) -> String {
        line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// FNV-1a over UTF-8. Written out because `hashValue` differs on every launch.
    static func fingerprint(_ text: String) -> UInt64 {
        text.utf8.reduce(0xcbf2_9ce4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
    }

    /// Paragraphs (single spaces, 40 characters or more) that earlier versions of the prompt shipped and this one
    /// no longer has. A change to a built-in paragraph adds the old one's fingerprint here.
    static let retiredParagraphs: Set<UInt64> = [
        0x0ac20ee3adc554b0, 0x21a0e9725af38905, 0x26edf5155089e0bd, 0x3396e9d2a38dcacb, 0x44206b1ac17618da,
        0x47cdc38724249b2b, 0x4d5848cd1f7b3a4b, 0x6d458658d13e28f1, 0x6de1543a8c4d6512, 0x6f3d26624c8e005e,
        0x89042ed3f60e3395, 0x924bfae66fefa82c, 0xbb41a718540205af, 0xcbb55a05aa9088cc, 0xcc84edc8b41bac8d,
        0xd1e1cb98a27e6ee8, 0xd48081a8268e027f, 0xdfcfe91670bf4abe, 0xe3b1cf97e15a7cb3, 0xe407b724664915fd,
        0xec6797cb8142ab69, 0xf1470d716e435cdb, 0xf63c1e7028129bb1
    ]
}
