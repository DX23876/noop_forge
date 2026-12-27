import Foundation

/// What a person can take back from this device while the coach is off: a key they once pasted, or a ChatGPT sign-in.
///
/// The provider page hides with the rest of the coach while it is off, so removing a stored secret must not depend on
/// switching the coach on again. While the coach is on this is empty: the provider page holds the same actions.
public enum CoachStoredAccess: String, CaseIterable, Sendable {
    /// The selected provider is ChatGPT and signed in: it has no pasted key to forget.
    case signOut
    /// The selected provider has a pasted key, a local server's optional key included.
    case forgetKey
    /// Another provider than the selected one still has a key.
    case forgetEveryKey

    /// The Keychain is read only while the coach is off.
    public static func removable(coachOn: Bool, selectedHasKey: @autoclosure () -> Bool, selectedIsChatGPT: Bool,
                                 anotherHasKey: @autoclosure () -> Bool) -> [CoachStoredAccess] {
        guard !coachOn else { return [] }
        var out: [CoachStoredAccess] = []
        if selectedHasKey() { out.append(selectedIsChatGPT ? .signOut : .forgetKey) }
        if anotherHasKey() { out.append(.forgetEveryKey) }
        return out
    }
}
