import Foundation

/// Any server that speaks the OpenAI chat-completions API. That covers most of the ecosystem:
/// Ollama and LM Studio on a Mac (local network, no key), llama.cpp's server, OpenAI, OpenRouter,
/// Groq, Together, Mistral and others.
public struct OpenAICompatibleProvider: LanguageModelProvider {
    public var id: String
    public var displayName: String
    public var locality: ModelLocality
    public var supportsNativeTools: Bool
    public var contextTokens: Int

    public var baseURL: URL
    public var model: String
    public var apiKey: String?
    public var extraHeaders: [String: String]
    var http: HTTPClient

    public init(
        id: String? = nil,
        displayName: String? = nil,
        baseURL: URL,
        model: String,
        apiKey: String? = nil,
        locality: ModelLocality,
        supportsNativeTools: Bool = true,
        contextTokens: Int = 32_000,
        extraHeaders: [String: String] = [:],
        http: HTTPClient = HTTPClient()
    ) {
        self.id = id ?? "openai-compatible.\(baseURL.host() ?? "server").\(model)"
        self.displayName = displayName ?? model
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
        self.locality = locality
        self.supportsNativeTools = supportsNativeTools
        self.contextTokens = contextTokens
        self.extraHeaders = extraHeaders
        self.http = http
    }

    /// Ollama on a Mac on your network, e.g. `http://my-mac.local:11434`.
    public static func ollama(host: URL, model: String, contextTokens: Int = 32_000, http: HTTPClient = HTTPClient()) -> Self {
        .init(id: "ollama.\(model)", displayName: "\(model) (Ollama)", baseURL: host.appending(path: "v1"), model: model,
              locality: .localNetwork, contextTokens: contextTokens, http: http)
    }

    /// LM Studio's server, e.g. `http://my-mac.local:1234`.
    public static func lmStudio(host: URL, model: String, contextTokens: Int = 32_000, http: HTTPClient = HTTPClient()) -> Self {
        .init(id: "lmstudio.\(model)", displayName: "\(model) (LM Studio)", baseURL: host.appending(path: "v1"), model: model,
              locality: .localNetwork, contextTokens: contextTokens, http: http)
    }

    public static func openAI(model: String, apiKey: String, http: HTTPClient = HTTPClient()) -> Self {
        .init(id: "openai.\(model)", displayName: "\(model) (OpenAI)", baseURL: URL(string: "https://api.openai.com/v1")!,
              model: model, apiKey: apiKey, locality: .cloud, contextTokens: 128_000, http: http)
    }

    public static func openRouter(model: String, apiKey: String, http: HTTPClient = HTTPClient()) -> Self {
        .init(id: "openrouter.\(model)", displayName: "\(model) (OpenRouter)", baseURL: URL(string: "https://openrouter.ai/api/v1")!,
              model: model, apiKey: apiKey, locality: .cloud, contextTokens: 128_000, http: http)
    }

    public func respond(to request: ChatRequest) async throws -> ChatResponse {
        var headers = extraHeaders
        if let apiKey, !apiKey.isEmpty { headers["Authorization"] = "Bearer \(apiKey)" }
        let (json, _) = try await http.send(baseURL.appending(path: "chat/completions"), headers: headers, json: body(for: request))
        return try Self.parse(json)
    }

    func body(for request: ChatRequest) -> JSONValue {
        var body: [String: JSONValue] = [
            "model": .string(model),
            "messages": .array(request.messages.map(Self.encode)),
            "temperature": .number(request.temperature),
            "max_tokens": .number(Double(request.maxTokens)),
        ]
        if !request.tools.isEmpty {
            body["tools"] = .array(request.tools.map { tool in
                ["type": "function", "function": ["name": .string(tool.name), "description": .string(tool.description), "parameters": tool.parameters]]
            })
        }
        if request.wantsJSON { body["response_format"] = ["type": "json_object"] }
        return .object(body)
    }

    static func encode(_ message: ChatMessage) -> JSONValue {
        var out: [String: JSONValue] = ["role": .string(message.role.rawValue), "content": .string(message.content)]
        if !message.toolCalls.isEmpty {
            out["tool_calls"] = .array(message.toolCalls.map { call in
                ["id": .string(call.id), "type": "function",
                 "function": ["name": .string(call.name), "arguments": .string(call.arguments.jsonString)]]
            })
        }
        if let id = message.toolCallID { out["tool_call_id"] = .string(id) }
        return .object(out)
    }

    static func parse(_ json: JSONValue) throws -> ChatResponse {
        guard let message = json["choices"]?.array?.first?["message"] else {
            throw ProviderError.badResponse("no choices in \(json.jsonString.prefix(200))")
        }
        let calls: [ToolCall] = (message["tool_calls"]?.array ?? []).compactMap { call in
            guard let function = call["function"], let name = function["name"]?.string else { return nil }
            let arguments: JSONValue = switch function["arguments"] {
            case let .string(text)?: (try? JSONValue.parse(text)) ?? .object([:])
            case let value?: value
            case nil: .object([:])
            }
            return ToolCall(id: call["id"]?.string ?? UUID().uuidString, name: name, arguments: arguments)
        }
        return ChatResponse(message: .assistant(message["content"]?.string ?? "", toolCalls: calls))
    }
}
