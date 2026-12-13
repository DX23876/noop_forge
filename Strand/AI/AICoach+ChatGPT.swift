import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import StrandCore

/// Sign in with ChatGPT in the engine's terms: what the settings show, and what happens after a sign-in and a
/// sign-out. The sign-in itself runs in `ChatGPTLoginController` (Apple) or `ChatGPTLogin.kt` (Android).
extension AICoachEngine {
    /// "Signed in as …", or nil when this installation holds no ChatGPT sign-in.
    var chatGPTAccountLabel: String? { ChatGPTAccount.stored?.accountLabel }

    /// After a successful sign-in: the coach runs on the plan from now on, with the plan's own model list.
    func chatGPTSignedIn() async {
        provider = .chatGPT
        explicitlyDisconnected = false
        clearError()
        await adoptChatGPTModel()
        objectWillChange.send()
    }

    /// Loads the plan's models and keeps the chosen one if the plan still offers it, otherwise takes the recommended
    /// one (`ChatGPTSignIn.recommendedChatModel`): the newest general GPT model, not simply the first listed.
    /// Leaves `model` empty when the list could not be loaded (the refresh's error says why) or came back empty;
    /// `send` then stops instead of asking anyway.
    func adoptChatGPTModel() async {
        await refreshModels()
        if model.trimmingCharacters(in: .whitespaces).isEmpty || !availableModels.contains(model),
           let pick = ChatGPTSignIn.recommendedChatModel(in: availableModels) {
            model = pick
        }
    }

    /// Revokes the sign-in at OpenAI and forgets it here. The conversation history stays, as with any provider.
    func signOutOfChatGPT() async {
        await ChatGPTAccount.signOut(session: .shared)
        if provider == .chatGPT { disconnect() }
        objectWillChange.send()
    }
}
