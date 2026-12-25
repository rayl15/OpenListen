import Foundation

/// Gives tool calling to a model that has none (Apple's on-device model, many small local models):
/// the tools are described in the instructions and the model answers with JSON, which this turns back
/// into `ToolCall`s. Providers with native tools pass straight through.
public struct PromptedToolsProvider: LanguageModelProvider {
    public var base: any LanguageModelProvider

    public init(_ base: any LanguageModelProvider) {
        self.base = base
    }

    public var id: String { base.id }
    public var displayName: String { base.displayName }
    public var locality: ModelLocality { base.locality }
    public var supportsNativeTools: Bool { true }
    public var contextTokens: Int { base.contextTokens }

    public func respond(to request: ChatRequest) async throws -> ChatResponse {
        if base.supportsNativeTools || request.tools.isEmpty { return try await base.respond(to: request) }
        var prompted = request
        prompted.tools = []
        prompted.wantsJSON = true
        prompted.messages = Self.rewrite(request.messages, tools: request.tools)
        let response = try await base.respond(to: prompted)
        return Self.interpret(response.text, afterToolResults: request.messages.contains { $0.role == .tool })
    }

    static func rewrite(_ messages: [ChatMessage], tools: [ToolSpec]) -> [ChatMessage] {
        let catalog = tools.map { "- \($0.name): \($0.description)\n  arguments: \($0.parameters.jsonString)" }.joined(separator: "\n")
        let protocolText = """
            You can use these tools:
            \(catalog)

            Reply with exactly one JSON object and nothing else:
            - to use a tool: {"tool": "<tool name>", "arguments": {...}}
            - when you're done: {"answer": "<what to tell the user>"}
            """
        var out: [ChatMessage] = []
        var addedProtocol = false
        for message in messages {
            switch message.role {
            case .system where !addedProtocol:
                out.append(.system(message.content + "\n\n" + protocolText))
                addedProtocol = true
            case .assistant where !message.toolCalls.isEmpty:
                let call = message.toolCalls[0]
                out.append(.assistant(JSONValue.object(["tool": .string(call.name), "arguments": call.arguments]).jsonString))
            case .tool:
                out.append(.user("Result of \(message.toolName ?? "the tool"): \(message.content)"))
            default:
                out.append(message)
            }
        }
        if !addedProtocol { out.insert(.system(protocolText), at: 0) }
        return out
    }

    /// Small models bend the format: a tool call with a summary of its "result" tacked on, `"query": """`
    /// for an empty string, or broken JSON around a good answer. None of that should reach the user raw.
    static func interpret(_ text: String, afterToolResults: Bool = false) -> ChatResponse {
        // Repair first: in broken JSON the extractor would settle for an inner object and miss the call.
        guard let object = JSONValue.extractObject(from: repaired(text)) ?? JSONValue.extractObject(from: text) else {
            if let answer = answerField(in: text) { return ChatResponse(message: .assistant(answer)) }
            return ChatResponse(message: .assistant(text))
        }
        let answer = spoken(object)
        if let name = object["tool"]?.string, !name.isEmpty {
            // Once real results are in, a call that comes with its own summary is the model reporting back.
            if afterToolResults, let answer { return ChatResponse(message: .assistant(answer)) }
            return ChatResponse(message: .assistant("", toolCalls: [ToolCall(name: name, arguments: object["arguments"] ?? .object([:]))]))
        }
        return ChatResponse(message: .assistant(answer ?? text))
    }

    static let answerKeys = ["answer", "result", "response", "summary", "text", "message"]

    /// The words meant for the user in a reply object, however deep: {"result": {"summary": "..."}}.
    static func spoken(_ value: JSONValue, depth: Int = 0) -> String? {
        if let text = value.string { return text.isEmpty ? nil : text }
        guard depth < 3 else { return nil }
        for key in answerKeys {
            if let inner = value[key], let text = spoken(inner, depth: depth + 1) { return text }
        }
        return nil
    }

    /// Fixes the slips small models make most: `"""` for an empty string.
    static func repaired(_ text: String) -> String {
        text.replacingOccurrences(of: #":\s*"""(?=\s*[,}])"#, with: #": """#, options: .regularExpression)
    }

    /// The "answer" (or "result") string out of JSON too broken to parse.
    static func answerField(in text: String) -> String? {
        guard text.contains("{"),
              let match = text.range(of: #""(answer|result|response)"\s*:\s*"((?:[^"\\]|\\.)*)""#, options: .regularExpression)
        else { return nil }
        let field = String(text[match])
        guard let colon = field.firstIndex(of: ":") else { return nil }
        let literal = field[field.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        return (try? JSONDecoder().decode(String.self, from: Data(literal.utf8))).flatMap { $0.isEmpty ? nil : $0 }
    }
}
