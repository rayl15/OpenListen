import Foundation
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import OpenListenAI
import Tokenizers

/// Keeps one downloaded model loaded on the GPU between commands, and lets it go when asked (the app
/// going to the background: iOS doesn't let apps use the GPU there).
public actor LocalModelRuntime {
    public static let shared = LocalModelRuntime()

    private var loadedID: String?
    private var container: ModelContainer?

    func container(for model: LocalModel, in directory: URL? = nil) async throws -> ModelContainer {
        if loadedID == model.id, let container { return container }
        unload()
        guard directory != nil || LocalModelStorage.isInstalled(model) else {
            throw ProviderError.unavailable("\(model.displayName) isn't downloaded yet. Download it in Settings → Assistant.")
        }
        // Keep MLX's buffer cache small: the phone's memory is shared with everything else.
        Memory.cacheLimit = 256 << 20
        let loaded = try await LLMModelFactory.shared.loadContainer(
            from: directory ?? LocalModelStorage.directory(for: model),
            using: #huggingFaceTokenizerLoader()
        )
        loadedID = model.id
        container = loaded
        return loaded
    }

    public func unload() {
        guard container != nil else { return }
        container = nil
        loadedID = nil
        Memory.clearCache()
    }
}

/// An open model on the phone's GPU through MLX, with the model's own tool-call format: MLX renders
/// the tools with the model's chat template and parses its calls, so there is no JSON to repair.
public struct MLXProvider: LanguageModelProvider {
    public var model: LocalModel
    /// Where the weights are, when not in the app's model storage (tests on a Mac).
    public var directory: URL?

    public init(model: LocalModel = .lfm3, directory: URL? = nil) {
        self.model = model
        self.directory = directory
    }

    public var id: String { "mlx.\(model.id)" }
    public var displayName: String { "\(model.displayName) (on this iPhone)" }
    public var locality: ModelLocality { .onDevice }
    public var supportsNativeTools: Bool { true }
    public var contextTokens: Int { model.contextTokens }

    public func respond(to request: ChatRequest) async throws -> ChatResponse {
        let container = try await LocalModelRuntime.shared.container(for: model, in: directory)
        let tools = request.tools.isEmpty ? nil : request.tools.map(Self.schema)
        let input = UserInput(
            messages: Self.messages(request.messages),
            tools: tools,
            // Answers right away: no hidden reasoning before each step.
            additionalContext: ["enable_thinking": false]
        )
        let prepared = try await container.prepare(input: input)
        let parameters = GenerateParameters(maxTokens: request.maxTokens, temperature: Float(request.temperature))
        let stream = try await container.generate(input: prepared, parameters: parameters, tools: tools)

        var text = ""
        var calls: [OpenListenAI.ToolCall] = []
        for await event in stream {
            switch event {
            case let .chunk(chunk):
                text += chunk
            case let .toolCall(call):
                calls.append(Self.convert(call))
            case let .rejectedToolCall(rejected):
                // A named call with bad arguments still goes to the agent, which reports the problem
                // back to the model; a call to a tool that doesn't exist gets the list of real ones.
                if let name = rejected.toolName { calls.append(OpenListenAI.ToolCall(name: name, arguments: .object([:]))) }
            default:
                break
            }
        }
        try Task.checkCancellation()
        return ChatResponse(message: .assistant(text.trimmingCharacters(in: .whitespacesAndNewlines), toolCalls: calls))
    }

    // MARK: conversion

    /// The conversation as the chat template expects it, earlier tool calls included.
    static func messages(_ messages: [ChatMessage]) -> [[String: any Sendable]] {
        messages.map { message in
            var out: [String: any Sendable] = ["role": message.role.rawValue, "content": message.content]
            if message.role == .assistant, !message.toolCalls.isEmpty {
                out["tool_calls"] = message.toolCalls.map { call -> [String: any Sendable] in
                    let function: [String: any Sendable] = ["name": call.name, "arguments": sendable(call.arguments.object == nil ? .object([:]) : call.arguments)]
                    return ["id": call.id, "type": "function", "function": function]
                }
            }
            if message.role == .tool {
                if let name = message.toolName { out["name"] = name }
                if let id = message.toolCallID { out["tool_call_id"] = id }
            }
            return out
        }
    }

    static func schema(_ tool: OpenListenAI.ToolSpec) -> [String: any Sendable] {
        let function: [String: any Sendable] = [
            "name": tool.name,
            "description": tool.description,
            "parameters": sendable(tool.parameters),
        ]
        return ["type": "function", "function": function]
    }

    static func sendable(_ value: OpenListenAI.JSONValue) -> any Sendable {
        switch value {
        case .null: return ""
        case let .bool(bool): return bool
        case let .number(number): return number.rounded() == number && abs(number) < 1e15 ? Int(number) : number
        case let .string(string): return string
        case let .array(array): return array.map(sendable)
        case let .object(object): return object.filter { $0.value != .null }.mapValues(sendable)
        }
    }

    static func convert(_ call: MLXLMCommon.ToolCall) -> OpenListenAI.ToolCall {
        let arguments = (try? JSONEncoder().encode(call.function.arguments))
            .flatMap { try? JSONDecoder().decode(OpenListenAI.JSONValue.self, from: $0) } ?? .object([:])
        return OpenListenAI.ToolCall(id: call.id ?? "call_" + UUID().uuidString.prefix(8).lowercased(), name: call.function.name, arguments: arguments)
    }
}
