import Foundation
import OpenListenAgent
import OpenListenAI

/// Any Model Context Protocol server as a connector, over Streamable HTTP. This is how OpenListen
/// grows without new app releases: Slack, Notion, Linear, GitHub, Home Assistant, or your own
/// server on a Mac all publish tools the assistant can use. Tools the server marks read-only run
/// straight away; every other tool asks first.
public struct MCPConnector: Connector {
    public var id: String
    public var displayName: String
    public var endpoint: URL
    public var tokens: (any AccessTokenProvider)?
    var client: MCPClient

    public var summary: String { "Tools from the MCP server at \(endpoint.host() ?? endpoint.absoluteString). Anything that isn't read-only asks first." }

    public init(id: String? = nil, displayName: String, endpoint: URL, tokens: (any AccessTokenProvider)? = nil, http: HTTPClient = HTTPClient()) {
        self.id = id ?? "mcp.\(endpoint.host() ?? displayName)"
        self.displayName = displayName
        self.endpoint = endpoint
        self.tokens = tokens
        self.client = MCPClient(endpoint: endpoint, tokens: tokens, http: http)
    }

    public func tools() async throws -> [any AgentTool] {
        let client = client
        let prefix = Self.slug(displayName)
        return try await client.listTools().map { tool in
            let readOnly = tool["annotations"]?["readOnlyHint"]?.bool ?? false
            let destructive = tool["annotations"]?["destructiveHint"]?.bool ?? false
            let remoteName = tool["name"]?.string ?? "tool"
            let description = tool["description"]?.string ?? remoteName
            return ClosureTool(
                // Prefixed so two servers can both have a "search" tool.
                ToolSpec(name: "\(prefix)_\(remoteName)", description: "[\(displayName)] \(description)",
                         parameters: tool["inputSchema"] ?? Schema.object([:])),
                risk: readOnly ? .read : destructive ? .send : .write,
                preview: { arguments in
                    ActionPreview(toolName: remoteName, title: "\(displayName): \(remoteName)", detail: arguments.jsonString,
                                  risk: readOnly ? .read : destructive ? .send : .write, arguments: arguments)
                }
            ) { arguments in
                try await client.callTool(remoteName, arguments: arguments)
            }
        }
    }

    static func slug(_ text: String) -> String {
        let cleaned = text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "_" }
        return String(cleaned).split(separator: "_").joined(separator: "_")
    }
}

/// A minimal MCP client: initialize, tools/list, tools/call. JSON-RPC over HTTP POST; answers come
/// back as JSON or as a server-sent-event stream.
actor MCPClient {
    let endpoint: URL
    let tokens: (any AccessTokenProvider)?
    let http: HTTPClient
    private var sessionID: String?
    private var initialized = false
    private var nextID = 1

    static let protocolVersion = "2025-06-18"

    init(endpoint: URL, tokens: (any AccessTokenProvider)?, http: HTTPClient) {
        self.endpoint = endpoint
        self.tokens = tokens
        self.http = http
    }

    func listTools() async throws -> [JSONValue] {
        try await ensureInitialized()
        var tools: [JSONValue] = []
        var cursor: String?
        repeat {
            let result = try await request("tools/list", params: cursor.map { ["cursor": .string($0)] } ?? [:])
            tools += result["tools"]?.array ?? []
            cursor = result["nextCursor"]?.string
        } while cursor != nil
        return tools
    }

    func callTool(_ name: String, arguments: JSONValue) async throws -> String {
        try await ensureInitialized()
        let result = try await request("tools/call", params: ["name": .string(name), "arguments": arguments])
        let text = (result["content"]?.array ?? []).compactMap { block -> String? in
            switch block["type"]?.string {
            case "text": block["text"]?.string
            case "resource": block["resource"]?["text"]?.string
            default: nil
            }
        }.joined(separator: "\n")
        if result["isError"]?.bool == true { throw ToolError(text.isEmpty ? "The tool failed." : text) }
        if text.isEmpty, let structured = result["structuredContent"] { return structured.jsonString }
        return text.isEmpty ? "Done." : text
    }

    private func ensureInitialized() async throws {
        guard !initialized else { return }
        _ = try await request("initialize", params: [
            "protocolVersion": .string(Self.protocolVersion),
            "capabilities": [:],
            "clientInfo": ["name": "OpenListen", "version": "0.1"],
        ])
        try await notify("notifications/initialized")
        initialized = true
    }

    private func request(_ method: String, params: JSONValue) async throws -> JSONValue {
        let id = nextID
        nextID += 1
        let body: JSONValue = ["jsonrpc": "2.0", "id": .number(Double(id)), "method": .string(method), "params": params]
        let (data, response) = try await post(body)
        if let session = response.value(forHTTPHeaderField: "Mcp-Session-Id") { sessionID = session }
        let message = try Self.decode(data, contentType: response.value(forHTTPHeaderField: "Content-Type") ?? "", id: id)
        if let error = message["error"] {
            throw ToolError("MCP \(method) failed: \(error["message"]?.string ?? error.jsonString)")
        }
        return message["result"] ?? .null
    }

    private func notify(_ method: String) async throws {
        _ = try await post(["jsonrpc": "2.0", "method": .string(method)])
    }

    private func post(_ body: JSONValue) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json, text/event-stream", forHTTPHeaderField: "Accept")
        request.setValue(Self.protocolVersion, forHTTPHeaderField: "MCP-Protocol-Version")
        if let sessionID { request.setValue(sessionID, forHTTPHeaderField: "Mcp-Session-Id") }
        if let tokens { request.setValue("Bearer \(try await tokens.accessToken())", forHTTPHeaderField: "Authorization") }
        request.httpBody = Data(body.jsonString.utf8)
        let (data, response) = try await http.session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ProviderError.badResponse("not HTTP") }
        guard (200..<300).contains(http.statusCode) else {
            throw ProviderError.http(status: http.statusCode, body: String(decoding: data, as: UTF8.self))
        }
        return (data, http)
    }

    /// The JSON-RPC response with our id, from a plain JSON body or from SSE `data:` lines.
    static func decode(_ data: Data, contentType: String, id: Int) throws -> JSONValue {
        if contentType.contains("text/event-stream") {
            let text = String(decoding: data, as: UTF8.self)
            var payload = ""
            for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init) + [""] {
                if line.hasPrefix("data:") {
                    payload += line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                } else if line.isEmpty, !payload.isEmpty {
                    if let message = try? JSONValue.parse(payload), message["id"]?.int == id { return message }
                    payload = ""
                }
            }
            throw ProviderError.badResponse("no response with id \(id) in the event stream")
        }
        return try JSONValue.parse(data)
    }
}
