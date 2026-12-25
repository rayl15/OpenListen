import Foundation

/// Where a model runs. Ordered by how far your words travel: the router never sends a task further
/// than its privacy setting allows.
public enum ModelLocality: Int, Sendable, Codable, Comparable, CaseIterable {
    /// On this iPhone (Apple Foundation Models, MLX). Nothing leaves the phone.
    case onDevice = 0
    /// A machine you run on your own network (Ollama, LM Studio, llama.cpp server on a Mac).
    case localNetwork = 1
    /// A third-party API (OpenAI, Anthropic, OpenRouter, Groq...). Words leave your network.
    case cloud = 2

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var label: String {
        switch self {
        case .onDevice: "On this iPhone"
        case .localNetwork: "On your network"
        case .cloud: "Cloud"
        }
    }
}

public enum ChatRole: String, Sendable, Codable {
    case system, user, assistant, tool
}

public struct ToolCall: Sendable, Hashable, Codable {
    public var id: String
    public var name: String
    public var arguments: JSONValue

    public init(id: String = "call_" + UUID().uuidString.prefix(8).lowercased(), name: String, arguments: JSONValue) {
        self.id = id
        self.name = name
        self.arguments = arguments
    }
}

public struct ChatMessage: Sendable, Hashable, Codable {
    public var role: ChatRole
    public var content: String
    /// Calls the assistant asked for (assistant messages only).
    public var toolCalls: [ToolCall]
    /// Which call this message answers (tool messages only).
    public var toolCallID: String?
    /// The tool's name (tool messages only). Prompted tool calling shows it to the model.
    public var toolName: String?

    public init(role: ChatRole, content: String, toolCalls: [ToolCall] = [], toolCallID: String? = nil, toolName: String? = nil) {
        self.role = role
        self.content = content
        self.toolCalls = toolCalls
        self.toolCallID = toolCallID
        self.toolName = toolName
    }

    public static func system(_ text: String) -> Self { .init(role: .system, content: text) }
    public static func user(_ text: String) -> Self { .init(role: .user, content: text) }
    public static func assistant(_ text: String, toolCalls: [ToolCall] = []) -> Self {
        .init(role: .assistant, content: text, toolCalls: toolCalls)
    }
    public static func tool(_ result: String, for call: ToolCall) -> Self {
        .init(role: .tool, content: result, toolCallID: call.id, toolName: call.name)
    }
}

/// A tool as the model sees it: a name, what it does, and a JSON Schema for its arguments.
public struct ToolSpec: Sendable, Hashable {
    public var name: String
    public var description: String
    public var parameters: JSONValue

    public init(name: String, description: String, parameters: JSONValue = Schema.object([:])) {
        self.name = name
        self.description = description
        self.parameters = parameters
    }
}

public struct ChatRequest: Sendable {
    public var messages: [ChatMessage]
    public var tools: [ToolSpec]
    public var temperature: Double
    public var maxTokens: Int
    /// Ask for a single JSON object as the answer (structured extraction).
    public var wantsJSON: Bool

    public init(messages: [ChatMessage], tools: [ToolSpec] = [], temperature: Double = 0.2, maxTokens: Int = 1024, wantsJSON: Bool = false) {
        self.messages = messages
        self.tools = tools
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.wantsJSON = wantsJSON
    }
}

public struct ChatResponse: Sendable {
    public var message: ChatMessage

    public init(message: ChatMessage) {
        self.message = message
    }

    public var text: String { message.content }
    public var toolCalls: [ToolCall] { message.toolCalls }
}

/// A language model OpenListen can talk to. Implementations: `AppleOnDeviceProvider`,
/// `OpenAICompatibleProvider` (OpenAI, Ollama, LM Studio, llama.cpp, OpenRouter, Groq...),
/// `AnthropicProvider`. Wrap one without native tool calling in `PromptedToolsProvider`.
public protocol LanguageModelProvider: Sendable {
    /// Stable id for settings, such as "apple.on-device" or "ollama.qwen3:8b".
    var id: String { get }
    var displayName: String { get }
    var locality: ModelLocality { get }
    /// Whether the provider understands `ChatRequest.tools` natively.
    var supportsNativeTools: Bool { get }
    /// Rough room for input, in tokens. Summaries chunk transcripts to fit.
    var contextTokens: Int { get }

    func respond(to request: ChatRequest) async throws -> ChatResponse
}

public enum ProviderError: Error, LocalizedError, Sendable, Equatable {
    case unavailable(String)
    case http(status: Int, body: String)
    case badResponse(String)
    case notAllowed(String)
    case contextTooLong

    public var errorDescription: String? {
        switch self {
        case let .unavailable(why): "The model isn't available: \(why)"
        case let .http(status, body): "The model's server answered \(status): \(body.prefix(300))"
        case let .badResponse(why): "The model's answer couldn't be read: \(why)"
        case let .notAllowed(why): why
        case .contextTooLong: "That was too long for the model."
        }
    }
}
