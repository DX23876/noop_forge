import Foundation

/// What a person can take back from this device while the coach is off: every key they once pasted, each on its own, and
/// a ChatGPT sign-in.
///
/// The provider page hides with the rest of the coach while it is off, so removing a stored secret must not depend on
/// switching the coach on again, nor on which provider happens to be selected. While the coach is on this is empty: the
/// provider page holds the same actions.
public enum CoachStoredAccess: Hashable, Sendable {
    /// One provider's pasted key, a local server's optional key included. `owner` is the provider's raw value.
    case forgetKey(owner: String)
    /// A ChatGPT sign-in, whichever provider is selected: it has no pasted key to forget and is revoked at OpenAI.
    case signOut
    /// Every pasted key at once, offered once there is more than one. A ChatGPT sign-in is not a key and stays.
    case forgetEveryKey

    /// `keyOwners` are the providers with a pasted key, ChatGPT left out. The Keychain is read only while the coach is off.
    public static func removable(coachOn: Bool, keyOwners: @autoclosure () -> [String],
                                 signedInToChatGPT: @autoclosure () -> Bool) -> [CoachStoredAccess] {
        guard !coachOn else { return [] }
        let owners = keyOwners()
        return owners.map { .forgetKey(owner: $0) } + (signedInToChatGPT() ? [.signOut] : [])
            + (owners.count > 1 ? [.forgetEveryKey] : [])
    }
}
