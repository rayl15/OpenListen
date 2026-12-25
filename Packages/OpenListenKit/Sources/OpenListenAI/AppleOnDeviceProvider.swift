import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Apple's on-device model (Foundation Models). Free, private and always there on Apple Intelligence
/// iPhones, but small: about 4K tokens of context. Asked to write tool calls as JSON it broke the
/// JSON and made up results, so each agent step is generated against a schema instead (guided
/// generation): one branch per tool with its arguments, plus an answer branch once a tool has run.
/// Summaries chunk to fit. Never routes to Private Cloud Compute.
public struct AppleOnDeviceProvider: LanguageModelProvider {
    public var id: String { "apple.on-device" }
    public var displayName: String { "Apple Intelligence (on device)" }
    public var locality: ModelLocality { .onDevice }
    public var supportsNativeTools: Bool { true }
    /// Room for input. The model's window is ~4K tokens; leave space for the answer.
    public var contextTokens: Int { 3_000 }

    public init() {}

    public static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability { return true }
        #endif
        return false
    }

    /// Why it can't run, in words for the settings screen. Nil when it can.
    public static var unavailableReason: String? {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case let .unavailable(reason):
            switch reason {
            case .deviceNotEligible: return "This iPhone can't run Apple Intelligence."
            case .appleIntelligenceNotEnabled: return "Turn on Apple Intelligence in Settings."
            case .modelNotReady: return "Apple Intelligence is still downloading its model."
            @unknown default: return "Apple Intelligence isn't available right now."
            }
        @unknown default: return "Apple Intelligence isn't available right now."
        }
        #else
        return "Foundation Models isn't available on this platform."
        #endif
    }

    public func respond(to request: ChatRequest) async throws -> ChatResponse {
        #if canImport(FoundationModels)
        guard Self.isAvailable else { throw ProviderError.unavailable(Self.unavailableReason ?? "unknown") }
        var instructions = request.messages.filter { $0.role == .system }.map(\.content).joined(separator: "\n\n")
        if request.wantsJSON { instructions += "\n\nAnswer with a single JSON object and nothing else." }
        if !request.tools.isEmpty {
            instructions += "\n\nTools (pick the one whose description fits the request best):\n"
                + request.tools.map { "- \($0.name): \($0.description)" }.joined(separator: "\n")
        }
        // A fresh session per request: the window is small, so callers keep their own history short.
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: instructions)
        let prompt = Self.flatten(request.messages.filter { $0.role != .system })
        let options = GenerationOptions(temperature: request.temperature, maximumResponseTokens: request.maxTokens)
        do {
            if !request.tools.isEmpty {
                // Look before answering: until a tool has run, a step can only be a tool call.
                let lookedUp = request.messages.contains { $0.role == .tool }
                let schema = try Self.stepSchema(request.tools, allowAnswer: lookedUp)
                let response = try await session.respond(to: prompt, schema: schema, includeSchemaInPrompt: true, options: options)
                return Self.step(from: response.content.jsonString)
            }
            let response = try await session.respond(
                to: prompt,
                options: GenerationOptions(temperature: request.temperature, maximumResponseTokens: request.maxTokens)
            )
            return ChatResponse(message: .assistant(response.content))
        } catch let error as LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = error { throw ProviderError.contextTooLong }
            throw ProviderError.unavailable(error.localizedDescription)
        }
        #else
        throw ProviderError.unavailable("Foundation Models isn't available on this platform.")
        #endif
    }

    #if canImport(FoundationModels)
    /// One agent step: a call to one of `tools` (name and arguments), or, when allowed, an answer.
    static func stepSchema(_ tools: [ToolSpec], allowAnswer: Bool) throws -> GenerationSchema {
        var choices = tools.map { tool in
            DynamicGenerationSchema(name: tool.name, description: tool.description, properties: [
                .init(name: "tool", schema: DynamicGenerationSchema(name: "\(tool.name)_name", anyOf: [tool.name])),
                .init(name: "arguments", schema: argumentSchema(tool)),
            ])
        }
        if allowAnswer {
            choices.append(DynamicGenerationSchema(
                name: "reply",
                description: "Answer the user from the tool results above. Never invent anything they don't say.",
                properties: [.init(name: "answer", description: "One or two short sentences", schema: DynamicGenerationSchema(type: String.self))]
            ))
        }
        let root = choices.count == 1
            ? choices[0]
            : DynamicGenerationSchema(name: "step", description: "The next step: use a tool, or reply", anyOf: choices)
        return try GenerationSchema(root: root, dependencies: [])
    }

    static func argumentSchema(_ tool: ToolSpec) -> DynamicGenerationSchema {
        let properties = tool.parameters["properties"]?.object ?? [:]
        let required = Set(tool.parameters["required"]?.array?.compactMap(\.string) ?? [])
        return DynamicGenerationSchema(name: "\(tool.name)_arguments", properties: properties.keys.sorted().map { key in
            let property = properties[key] ?? [:]
            return .init(name: key, description: property["description"]?.string,
                         schema: valueSchema(property, name: "\(tool.name)_\(key)"), isOptional: !required.contains(key))
        })
    }

    static func valueSchema(_ property: JSONValue, name: String) -> DynamicGenerationSchema {
        if let values = property["enum"]?.array?.compactMap(\.string), !values.isEmpty {
            return DynamicGenerationSchema(name: name, anyOf: values)
        }
        switch property["type"]?.string {
        case "integer": return DynamicGenerationSchema(type: Int.self)
        case "number": return DynamicGenerationSchema(type: Double.self)
        case "boolean": return DynamicGenerationSchema(type: Bool.self)
        case "array": return DynamicGenerationSchema(arrayOf: valueSchema(property["items"] ?? ["type": "string"], name: name + "_item"))
        default: return DynamicGenerationSchema(type: String.self)
        }
    }
    #endif

    /// A generated step back into a tool call or an answer.
    static func step(from json: String) -> ChatResponse {
        guard let object = try? JSONValue.parse(json) else { return ChatResponse(message: .assistant(json)) }
        if let name = object["tool"]?.string, !name.isEmpty {
            return ChatResponse(message: .assistant("", toolCalls: [ToolCall(name: name, arguments: object["arguments"] ?? .object([:]))]))
        }
        return ChatResponse(message: .assistant(object["answer"]?.string ?? json))
    }

    /// The conversation as one prompt. With a single user message, just that message.
    static func flatten(_ messages: [ChatMessage]) -> String {
        if messages.count == 1, messages[0].role == .user { return messages[0].content }
        return messages.map { message in
            switch message.role {
            case .user: "User: \(message.content)"
            case .assistant where !message.toolCalls.isEmpty:
                message.toolCalls.map { "Assistant used \($0.name) with \($0.arguments.jsonString)" }.joined(separator: "\n")
            case .assistant: "Assistant: \(message.content)"
            case .tool: "Result of \(message.toolName ?? "tool"): \(message.content)"
            case .system: message.content
            }
        }.joined(separator: "\n\n") + "\n\nAssistant:"
    }
}
