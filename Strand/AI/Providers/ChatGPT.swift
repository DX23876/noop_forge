import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import StrandCore
import StrandAnalytics

/// The coach on the wearer's own ChatGPT plan (Sign in with ChatGPT), over the Responses API.
///
/// The `key` every provider method receives is the stored sign-in, not a bearer token: `resolvedKey` hands the
/// slot's contents through unchanged. This client asks `ChatGPTTokenBroker` for a fresh access token on every
/// request instead, so a token that expired between two questions is refreshed without the engine knowing.
///
/// Every request streams, as plan usage requires, and the non-streaming `send` collects the stream. Tools run in
/// the same five-round loop as the other providers, with the Responses shapes: a call arrives as a
/// `function_call` output item and its answer goes back as a `function_call_output` input item.
struct ChatGPTClient: AIProviderClient, ToolCallingClient, StreamingToolClient {
    var readsImages: Bool { true }
    static var maxToolRounds: Int { 5 }   // mirrors AnthropicTools.maxToolRounds

    // MARK: AIProviderClient

    func send(key: String, model: String, systemPrompt: String,
              messages: [(role: ChatMessage.Role, content: String)], session: URLSession) async throws -> String {
        let round = try await streamRound(model: model, instructions: systemPrompt, input: Self.input(messages),
                                          tools: [], session: session, onDelta: { _ in })
        return round.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func stream(key: String, model: String, systemPrompt: String,
                messages: [(role: ChatMessage.Role, content: String)], session: URLSession,
                onDelta: (String) -> Void) async throws {
        _ = try await streamRound(model: model, instructions: systemPrompt, input: Self.input(messages), tools: [],
                                  session: session, onDelta: { onDelta($0) })
    }

    func sendWithImage(key: String, model: String, systemPrompt: String, text: String, imageBase64: String,
                       mimeType: String, session: URLSession) async throws -> String {
        let input: [ChatGPTResponses.InputItem] = [
            .userWithImage(text: text, imageDataURL: "data:\(mimeType);base64,\(imageBase64)"),
        ]
        let round = try await streamRound(model: model, instructions: systemPrompt, input: input, tools: [],
                                          session: session, onDelta: { _ in })
        return round.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func fetchModels(key: String, session: URLSession) async throws -> [String] {
        var req = URLRequest(url: ChatGPTSignIn.modelsEndpoint)
        req.httpMethod = "GET"
        req.setValue("Bearer \(try await ChatGPTTokenBroker.shared.accessToken(session: session))",
                     forHTTPHeaderField: "Authorization")
        let data: Data
        let response: URLResponse
        do { (data, response) = try await session.data(for: req) } catch { throw coachTransportError(error) }
        try Self.check(response, body: data)
        let models = ChatGPTSignIn.modelSlugs(fromModelsResponse: data)
        if !models.isEmpty { ChatGPTAccount.knownModels = models }
        return models
    }

    // MARK: Tools

    func sendWithTools(key: String, model: String, systemPrompt: String,
                       messages: [(role: ChatMessage.Role, content: String)], tools: [CoachTool],
                       runTool: (String, [String: Any]) async -> String, session: URLSession) async throws
        -> CoachToolReply {
        try await toolLoop(model: model, systemPrompt: systemPrompt, messages: messages, tools: tools,
                           runTool: runTool, session: session, onDelta: { _ in })
    }

    func streamWithTools(key: String, model: String, systemPrompt: String,
                         messages: [(role: ChatMessage.Role, content: String)], tools: [CoachTool],
                         runTool: (String, [String: Any]) async -> String, onDelta: @MainActor (String) -> Void,
                         session: URLSession) async throws -> CoachToolReply {
        try await toolLoop(model: model, systemPrompt: systemPrompt, messages: messages, tools: tools,
                           runTool: runTool, session: session, onDelta: { await onDelta($0) })
    }

    private func toolLoop(model: String, systemPrompt: String, messages: [(role: ChatMessage.Role, content: String)],
                          tools: [CoachTool], runTool: (String, [String: Any]) async -> String,
                          session: URLSession, onDelta: (String) async -> Void) async throws -> CoachToolReply {
        var input = Self.input(messages)
        let specs = tools.map { ChatGPTResponses.Tool(name: $0.rawValue, description: $0.description,
                                                      parameters: $0.inputSchema) }
        var fullText = ""
        var calledTools: [String] = []
        for _ in 0..<Self.maxToolRounds {
            let round = try await streamRound(model: model, instructions: systemPrompt, input: input, tools: specs,
                                              session: session) { delta in
                fullText += delta
                await onDelta(delta)
            }
            guard !round.calls.isEmpty else {
                if fullText.isEmpty, round.sawReasoning {
                    let note = OpenAIClient.reasoningWithoutAnswerNote
                    fullText += note
                    await onDelta(note)
                }
                return CoachToolReply(text: fullText, toolsUsed: calledTools)
            }
            for call in round.calls {
                input.append(.functionCall(callID: call.callID, name: call.name, arguments: call.arguments))
                let args = (try? JSONSerialization.jsonObject(with: Data(call.arguments.utf8))) as? [String: Any] ?? [:]
                let output = await runTool(call.name, args)
                calledTools.append(call.name)
                input.append(.functionOutput(callID: call.callID, output: output))
            }
        }
        // Round cap reached mid-tool-use: one last round without tools, with the gathered results folded into a
        // closing turn, the same reduction the other providers use (`OpenAIClient.closingWire`).
        _ = try await streamRound(model: model, instructions: systemPrompt, input: Self.closingInput(input),
                                  tools: [], session: session) { delta in
            fullText += delta
            await onDelta(delta)
        }
        return CoachToolReply(text: fullText, toolsUsed: calledTools)
    }

    // MARK: One streamed round

    struct Call: Equatable { let callID: String; let name: String; let arguments: String }

    struct Round {
        var text = ""
        var calls: [Call] = []
        var sawReasoning = false
    }

    private func streamRound(model: String, instructions: String, input: [ChatGPTResponses.InputItem],
                             tools: [ChatGPTResponses.Tool], session: URLSession,
                             onDelta: (String) async -> Void) async throws -> Round {
        guard !model.trimmingCharacters(in: .whitespaces).isEmpty else { throw AICoachError.noModel }
        var req = URLRequest(url: ChatGPTSignIn.responsesEndpoint)
        req.httpMethod = "POST"
        req.setValue("Bearer \(try await ChatGPTTokenBroker.shared.accessToken(session: session))",
                     forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        req.httpBody = ChatGPTResponses.requestBody(model: model, instructions: instructions, input: input,
                                                    tools: tools)

        let bytes: CoachByteStream
        let response: URLResponse
        do { (bytes, response) = try await session.coachBytes(for: req) } catch { throw coachTransportError(error) }
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            var raw = ""
            for try await line in bytes.lines { raw += line }
            try Self.check(response, body: Data(raw.utf8))
        }

        var round = Round()
        for try await line in bytes.lines {
            guard let payload = SseDeltas.dataPayload(fromLine: line), payload != "[DONE]" else { continue }
            switch ChatGPTResponses.event(fromPayload: payload) {
            case .textDelta(let delta):
                guard !delta.isEmpty else { continue }
                round.text += delta
                await onDelta(delta)
            case .functionCall(let callID, let name, let arguments):
                round.calls.append(Call(callID: callID, name: name, arguments: arguments))
            case .reasoning:
                round.sawReasoning = true
            case .completed(let usage):
                if let usage {
                    await CoachUsageLog.recordFromProvider(CoachUsageLog.Round(
                        inputTokens: usage.inputTokens, cacheReadTokens: usage.cachedTokens, cacheWriteTokens: 0,
                        outputTokens: usage.outputTokens))
                }
                return round
            case .failed(let code, let message):
                if let code, let refusal = ChatGPTSignIn.PlanRefusal(rawValue: code) {
                    throw AICoachError.chatGPTPlan(refusal)
                }
                throw AICoachError.server(500, message.isEmpty ? (code ?? "") : message)
            case .incomplete(let reason):
                // What streamed so far stays visible; say why it stopped rather than pass it off as complete.
                let note = "\n\n*" + String(localized: "The reply stopped early") + (reason.map { " (\($0))" } ?? "") + ".*"
                round.text += note
                await onDelta(note)
                return round
            case .other:
                continue
            }
        }
        // The stream ended without `response.completed`: the connection was cut mid-reply.
        throw AICoachError.network("The reply was cut off mid-stream — what streamed so far may be incomplete.")
    }

    // MARK: Pure (no network, unit-tested)

    /// The engine's transcript as Responses input. The system prompt goes to `instructions`, never into `input`.
    static func input(_ messages: [(role: ChatMessage.Role, content: String)]) -> [ChatGPTResponses.InputItem] {
        messages.compactMap { m in
            switch m.role.rawValue {
            case "assistant": return .assistant(m.content)
            case "user": return .user(m.content)
            default: return nil
            }
        }
    }

    /// The tool-free closing input: the plain turns, then one user turn carrying what the tools returned.
    static func closingInput(_ input: [ChatGPTResponses.InputItem]) -> [ChatGPTResponses.InputItem] {
        var out: [ChatGPTResponses.InputItem] = []
        var gathered: [String] = []
        for item in input {
            switch item {
            case .functionOutput(_, let output): if !output.isEmpty { gathered.append(output) }
            case .functionCall: continue
            default: out.append(item)
            }
        }
        var closing = "Answer now using the data gathered above. Do not request more tools."
        if !gathered.isEmpty {
            closing = "Data gathered by the tools so far:\n\n" + gathered.joined(separator: "\n\n") + "\n\n" + closing
        }
        out.append(.user(closing))
        return out
    }

    /// Maps a non-2xx answer: plan refusals first (they arrive as 400, 403, 429 or 503), then the usual statuses.
    static func check(_ response: URLResponse, body: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw AICoachError.network("no HTTP response") }
        guard !(200...299).contains(http.statusCode) else { return }
        if let refusal = ChatGPTSignIn.planRefusal(in: body) { throw AICoachError.chatGPTPlan(refusal) }
        switch http.statusCode {
        case 401: throw AICoachError.chatGPTSignInAgain
        case 429: throw AICoachError.rateLimited(retryAfter: retryAfterSeconds(http))
        default:
            let detail = providerErrorMessage(from: body)
            throw AICoachError.server(http.statusCode, detail.isEmpty ? (String(data: body, encoding: .utf8) ?? "") : detail)
        }
    }
}
