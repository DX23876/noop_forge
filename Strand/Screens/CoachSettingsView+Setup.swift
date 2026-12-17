// The Coach setup before a key and its actions, split out of CoachSettingsView.swift.
// Members are internal so the rest of CoachSettingsView reaches them.

import SwiftUI
import StrandDesign
import StrandCore
import SemanticMemory

extension CoachSettingsView {
    // MARK: - Setup (no key yet)

    /// True when the user disconnected from the current (cloud) provider but its key is STILL in the
    /// Keychain (#P4 4.3: disconnect never deletes it) — the setup card then offers a one-tap Reconnect
    /// instead of asking them to paste the same key again.
    var canReconnectWithoutKey: Bool {
        coach.provider != .custom && coach.hasKey && !coach.isConfigured
    }

    var setupCard: some View {
        StrandCard(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    Image(systemName: canReconnectWithoutKey ? "key.fill" : "sparkles")
                        .foregroundStyle(StrandPalette.accent)
                        .accessibilityHidden(true)
                    Text(canReconnectWithoutKey ? "Reconnect to \(coach.provider.displayName)" : "Connect a provider")
                        .font(StrandFont.headline)
                        .foregroundStyle(StrandPalette.textPrimary)
                }

                if canReconnectWithoutKey {
                    Text("You disconnected, but your key is still saved locally — reconnect without re-entering it, or pick a different provider below.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    NoopButton("Reconnect", systemImage: "link", kind: .primary) { coach.reconnect() }
                } else {
                    Text("Coach uses your own API key. Pick a provider, paste a key, and choose a model. Your key is stored securely in the Keychain and never leaves \(Platform.deviceNounPhrase) except as the request you make.")
                        .font(StrandFont.subhead)
                        .foregroundStyle(StrandPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                providerConfigFields
            }
        }
    }

    /// Provider / server-URL / model / key controls. Shared by `setupCard` (not yet connected) and the
    /// "Connection & model" hub subpage (once connected) — before the hub, once `isConfigured` was true
    /// the only path back to these controls was `disconnectRow`, i.e. disconnecting first. Same fields,
    /// same actions, just reachable from a second place now.
    @ViewBuilder
    var providerConfigFields: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Provider").strandOverline()
            // .menu, not .segmented: "Custom (OpenAI-compatible)" alongside three other labels doesn't
            // fit a 4-way segmented control on iPhone width without truncating. Same style CoachGoalView
            // already uses for its own multi-option picker.
            Picker("Provider", selection: $coach.provider) {
                ForEach(AIProvider.allCases) { p in
                    Text(p.displayName).tag(p)
                }
            }
            .pickerStyle(.menu)
            .appleInspiredTint("coach")
            .accessibilityLabel("Provider")
        }

        if coach.provider == .custom {
            VStack(alignment: .leading, spacing: 6) {
                Text("Server URL").strandOverline()
                TextField("http://localhost:11434/v1", text: $coach.customBaseURL)
                    .textFieldStyle(.plain)
                    .font(SettingsRowFont.title)
                    .foregroundStyle(StrandPalette.textPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous)
                        .strokeBorder(StrandPalette.hairline, lineWidth: 1))
                    .disableAutocorrection(true)
                    .accessibilityLabel("Server URL")
                Text("Any OpenAI-compatible server: Ollama, LM Studio, llama.cpp, or your own gateway. Stays on your network; nothing leaves \(Platform.deviceNounPhrase).")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if coach.provider == .chatGPT {
            chatGPTAccountSection
            if coach.chatGPTAccountLabel != nil { modelSelector }
        } else {
            apiKeyFields
        }
    }

    /// Model, key and the save or connect button: every provider except ChatGPT, which signs in instead.
    @ViewBuilder
    var apiKeyFields: some View {
        modelSelector

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(coach.provider == .custom ? "API key (optional)" : "API key").strandOverline()
                // Distinguishes "empty" from "a key is saved, just not shown here" (#P4 5.1) — the
                // field itself always starts blank (the stored key is never loaded back into it).
                if coach.hasKey && keyDraft.isEmpty {
                    Label("Saved", systemImage: "checkmark.circle.fill")
                        .font(StrandFont.caption)
                        .foregroundStyle(StrandPalette.statusPositive.legibleText)
                }
            }
            HStack(spacing: 6) {
                Group {
                    if keyDraftVisible {
                        TextField(coach.provider == .custom
                                  ? "Only if your server requires one"
                                  : "Paste your \(coach.provider.displayName) API key", text: $keyDraft)
                            .disableAutocorrection(true)
                            #if os(iOS)
                            .textInputAutocapitalization(.never)
                            #endif
                    } else {
                        SecureField(coach.provider == .custom
                                    ? "Only if your server requires one"
                                    : "Paste your \(coach.provider.displayName) API key", text: $keyDraft)
                    }
                }
                .textFieldStyle(.plain)
                .font(SettingsRowFont.title)
                .foregroundStyle(StrandPalette.textPrimary)
                .onSubmit { coach.provider == .custom ? connectCustom() : saveKey() }
                .accessibilityLabel("API key")

                // Show/hide toggle (#P4 5.1) — only ever reveals what's currently being TYPED; the
                // already-saved key is never re-loaded into this field, so there's nothing to leak.
                if !keyDraft.isEmpty {
                    Button {
                        keyDraftVisible.toggle()
                    } label: {
                        Image(systemName: keyDraftVisible ? "eye.slash" : "eye")
                            .foregroundStyle(StrandPalette.textTertiary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(keyDraftVisible ? "Hide key" : "Show key")
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous)
                .strokeBorder(StrandPalette.hairline, lineWidth: 1))
            apiKeyHelpRow
        }

        HStack {
            if coach.provider == .custom {
                NoopButton("Connect", systemImage: "link", kind: .primary, action: connectCustom)
                    .disabled(coach.customBaseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } else {
                NoopButton("Save key", systemImage: "key.fill", kind: .primary, action: saveKey)
                    .disabled(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Spacer()
        }
    }

    /// Sign in with ChatGPT: the button before, the account, "Manage usage" and Sign out after. The sign-in runs in
    /// the system browser sheet; NOOP never sees the password.
    @ViewBuilder
    var chatGPTAccountSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ChatGPT account").strandOverline()
            if let account = coach.chatGPTAccountLabel {
                Label("Signed in as \(account)", systemImage: "checkmark.circle.fill")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.statusPositive.legibleText)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Replies count against your ChatGPT plan's limits. You can cap how much NOOP may use.")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Link(destination: ChatGPTSignIn.usageSettingsURL) {
                        Label("Manage usage", systemImage: "gauge.with.dots.needle.33percent")
                            .font(StrandFont.subhead)
                            .foregroundStyle(StrandPalette.accent)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        Task { await coach.signOutOfChatGPT() }
                    } label: {
                        Label("Sign out", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(StrandFont.subhead)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(StrandPalette.statusCritical)
                    .accessibilityHint("Signs NOOP out of your ChatGPT account. Your conversations stay.")
                }
            } else {
                Text("Use an eligible ChatGPT Plus or Pro plan instead of an API key. You sign in on OpenAI's own page, so NOOP never sees your password.")
                    .font(StrandFont.subhead)
                    .foregroundStyle(StrandPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    ChatGPTContinueButton(signingIn: chatGPTLogin != nil, action: signInWithChatGPT)
                    Spacer()
                }
            }
            if let chatGPTSignInError {
                Label(chatGPTSignInError, systemImage: "exclamationmark.triangle.fill")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.statusCritical)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .alert("You're using your ChatGPT plan", isPresented: $showChatGPTWelcome) {
            Button("Got it") { chatGPTWelcomed = true }
        } message: {
            Text("The coach now runs on your ChatGPT plan. Its replies count toward your plan's limits, and you can set a cap for NOOP under Manage usage.")
        }
    }

    func signInWithChatGPT() {
        chatGPTSignInError = nil
        let controller = ChatGPTLoginController()
        chatGPTLogin = controller
        Task { @MainActor in
            let outcome = await controller.signIn()
            chatGPTLogin = nil
            switch outcome {
            case .signedIn:
                await coach.chatGPTSignedIn()
                if !chatGPTWelcomed { showChatGPTWelcome = true }
            case .cancelled:
                break
            case .failed(let why):
                chatGPTSignInError = why
            }
        }
    }

    /// A first-time, non-technical user hits a wall at paste-your-API-key with no idea where one comes
    /// from. One static link to the provider's own key page — no telemetry, no in-app browser, just
    /// `Link` opening the system browser. Nothing to show for Custom: a self-hosted server has no key
    /// vendor of its own.
    @ViewBuilder
    var apiKeyHelpRow: some View {
        if let url = apiKeyHelpURL {
            Link(destination: url) {
                HStack(spacing: 6) {
                    Image(systemName: "questionmark.circle")
                        .accessibilityHidden(true)
                    Text("Don't have a key? Get one from \(coach.provider.displayName).")
                        .font(StrandFont.footnote)
                        .multilineTextAlignment(.leading)
                }
                .foregroundStyle(StrandPalette.accent)
            }
        }
    }

    var apiKeyHelpURL: URL? {
        switch coach.provider {
        case .openAI:     return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic:  return URL(string: "https://console.anthropic.com/settings/keys")
        case .gemini:     return URL(string: "https://aistudio.google.com/apikey")
        case .openRouter: return URL(string: "https://openrouter.ai/keys")
        case .custom, .chatGPT: return nil
        }
    }

    /// Above this many entries an inline `.menu` Picker stops being usable — today only OpenRouter's
    /// 300+ catalogue crosses it, but the switch below is a plain count check, not a provider name, so
    /// any provider whose live list grows past this threshold gets the searchable sheet automatically.
    static let searchableModelThreshold = 50

    var modelSelector: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Coaching model").strandOverline()
                Spacer()
                Button {
                    Task { await coach.refreshModels() }
                } label: {
                    Label("Refresh models", systemImage: "arrow.clockwise")
                        .font(StrandFont.footnote)
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.plain)
                .foregroundStyle(StrandPalette.accent)
                // Custom is deliberately keyless for local servers (Ollama, LM Studio) — a base URL is
                // enough to list models there.
                .disabled(!coach.hasKey && coach.provider != .custom)
                .help("Fetch the available models from \(coach.provider.displayName) using your saved key")
                .accessibilityLabel("Refresh models from provider")
            }

            if coach.availableModels.count > Self.searchableModelThreshold {
                searchableModelButton
            } else {
                Picker("Model", selection: modelPickerSelection) {
                    ForEach(coach.availableModels, id: \.self) { m in
                        Text(m).tag(m)
                    }
                    Divider()
                    Text("Custom…").tag(customModelTag)
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize()
                .accessibilityLabel("Model")

                if isCustomModelSelected {
                    HStack(spacing: 8) {
                        TextField("Enter a model id", text: $customModelDraft)
                            .textFieldStyle(.plain)
                            .font(SettingsRowFont.title)
                            .foregroundStyle(StrandPalette.textPrimary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous)
                                .strokeBorder(StrandPalette.hairline, lineWidth: 1))
                            .onSubmit(applyCustomModel)
                            .accessibilityLabel("Custom model id")

                        Button("Use", action: applyCustomModel)
                            .buttonStyle(NoopButtonStyle(.secondary))
                            .disabled(customModelDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                            .accessibilityLabel("Use custom model")
                    }
                }
            }
        }
    }

    /// Opens the searchable sheet. Free-text entry lives IN the sheet (typing an unmatched query offers
    /// it directly), so this path skips the inline picker's separate "Custom…" tag/TextField dance —
    /// one way to type an id, not two.
    var searchableModelButton: some View {
        Button { modelSearchTarget = .chat } label: {
            HStack {
                Text(coach.model.isEmpty ? "Choose a model" : coach.model)
                    .font(StrandFont.body)
                    .foregroundStyle(coach.model.isEmpty ? StrandPalette.textTertiary : StrandPalette.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Image(systemName: "chevron.up.chevron.down")
                    .font(StrandFont.footnote)
                    .foregroundStyle(StrandPalette.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(StrandPalette.surfaceInset, in: RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: CoachRadius.field, style: .continuous)
                .strokeBorder(StrandPalette.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(coach.model.isEmpty
                            ? "Model not set. Opens a searchable list of \(coach.availableModels.count) models."
                            : "Model: \(coach.model). Opens a searchable list of \(coach.availableModels.count) models.")
    }

    /// Whether the model field should read as "Custom…" — either the user explicitly picked that tag,
    /// or `coach.model` isn't (yet) one of `availableModels`. The latter covers the moment right after
    /// switching to a provider whose model list starts empty (Custom, and briefly any provider before
    /// `refreshModels()` returns): the engine resets `model` to `""` and `availableModels` to `[]`
    /// together, so this always agrees with what the Picker can actually show — no tag ever goes
    /// unmatched, and the free-text field appears without the user first having to find "Custom…" in a
    /// menu that had nothing else to show.
    var isCustomModelSelected: Bool {
        customModel || !coach.availableModels.contains(coach.model)
    }

    var modelPickerSelection: Binding<String> {
        Binding(
            get: { isCustomModelSelected ? customModelTag : coach.model },
            set: { newValue in
                if newValue == customModelTag {
                    customModel = true
                    if customModelDraft.isEmpty { customModelDraft = coach.model }
                } else {
                    customModel = false
                    coach.model = newValue
                }
            }
        )
    }

    var privacyFootnote: some View {
        Label {
            Text(coach.provider == .custom
                 ? "Coach talks only to the server URL you set. Point it at a local model (Ollama, LM Studio, llama.cpp) to keep everything on your own machine. Data sharing is a separate, off-by-default choice you make after connecting, under Privacy & data."
                 : "This is the only feature that leaves \(Platform.deviceNounPhrase), and only once you turn it on. Sending a summary of your metrics to \(coach.provider.displayName) using your own key is a separate, off-by-default choice under Privacy & data, once you're connected.")
                .font(StrandFont.footnote)
                .foregroundStyle(StrandPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "lock.shield")
                .foregroundStyle(StrandPalette.textTertiary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Actions

    func applyCustomModel() {
        let trimmed = customModelDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        coach.setCustomModel(trimmed)
        customModel = false
    }

    func saveKey() {
        let trimmed = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        coach.setKey(trimmed)
        keyDraft = ""
    }

    func connectCustom() {
        let trimmed = keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            coach.setKey(trimmed)
            keyDraft = ""
        }
        coach.connectCustom()
    }
}
