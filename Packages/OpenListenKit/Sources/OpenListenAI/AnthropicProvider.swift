import Foundation

/// Claude through Anthropic's Messages API. Cloud: only used for tasks whose privacy setting allows it.
public struct AnthropicProvider: LanguageModelProvider {
    public var id: String { "anthropic.\(model)" }
    public var displayName: String { "\(model) (Anthropic)" }
    public var locality: ModelLocality { .cloud }
    public var supportsNativeTools: Bool { true }
    public var contextTokens: Int

    public var model: String
    public var apiKey: String
    public var baseURL: URL
    var http: HTTPClient

    public init(model: String = "claude-sonnet-5-6", apiKey: String, contextTokens: Int = 200_000,
                baseURL: URL = URL(string: "https://api.anthropic.com/v1")!, http: HTTPClient = HTTPClient()) {
        self.model = model
        self.apiKey = apiKey
        self.contextTokens = contextTokens
        self.baseURL = baseURL
        self.http = http
    }

    public func respond(to request: ChatRequest) async throws -> ChatResponse {
        let headers = ["x-api-key": apiKey, "anthropic-version": "2023-06-01"]
        let (json, _) = try await http.send(baseURL.appending(path: "messages"), headers: headers, json: body(for: request))
        return try Self.parse(json)
    }

    func body(for request: ChatRequest) -> JSONValue {
        var system = request.messages.filter { $0.role == .system }.map(\.content).joined(separator: "\n\n")
        if request.wantsJSON { system += "\n\nAnswer with a single JSON object and nothing else." }
        var body: [String: JSONValue] = [
            "model": .string(model),
            "max_tokens": .number(Double(request.maxTokens)),
            "temperature": .number(request.temperature),
            "messages": .array(Self.encode(request.messages.filter { $0.role != .system })),
        ]
        if !system.isEmpty { body["system"] = .string(system) }
        if !request.tools.isEmpty {
            body["tools"] = .array(request.tools.map { tool in
                ["name": .string(tool.name), "description": .string(tool.description), "input_schema": tool.parameters]
            })
        }
        return .object(body)
    }

    /// Anthropic wants tool results as user turns made of `tool_result` blocks, with consecutive
    /// results for one assistant turn grouped into a single user message.
    static func encode(_ messages: [ChatMessage]) -> [JSONValue] {
        var out: [JSONValue] = []
        var pendingResults: [JSONValue] = []
        func flush() {
            if !pendingResults.isEmpty {
                out.append(["role": "user", "content": .array(pendingResults)])
                pendingResults = []
            }
        }
        for message in messages {
            switch message.role {
            case .tool:
                pendingResults.append(["type": "tool_result", "tool_use_id": .string(message.toolCallID ?? ""), "content": .string(message.content)])
            case .assistant:
                flush()
                var blocks: [JSONValue] = []
                if !message.content.isEmpty { blocks.append(["type": "text", "text": .string(message.content)]) }
                for call in message.toolCalls {
                    blocks.append(["type": "tool_use", "id": .string(call.id), "name": .string(call.name), "input": call.arguments])
                }
                out.append(["role": "assistant", "content": .array(blocks)])
            case .user, .system:
                flush()
                out.append(["role": "user", "content": .string(message.content)])
            }
        }
        flush()
        return out
    }

    static func parse(_ json: JSONValue) throws -> ChatResponse {
        guard let blocks = json["content"]?.array else { throw ProviderError.badResponse("no content in \(json.jsonString.prefix(200))") }
        var text = ""
        var calls: [ToolCall] = []
        for block in blocks {
            switch block["type"]?.string {
            case "text": text += block["text"]?.string ?? ""
            case "tool_use":
                if let name = block["name"]?.string {
                    calls.append(ToolCall(id: block["id"]?.string ?? UUID().uuidString, name: name, arguments: block["input"] ?? .object([:])))
                }
            default: break
            }
        }
        return ChatResponse(message: .assistant(text, toolCalls: calls))
    }
}
