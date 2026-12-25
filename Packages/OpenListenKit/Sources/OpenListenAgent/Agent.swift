import Foundation
import OpenListenAI

/// What happened while a command ran, in order. The app shows it as the command's activity and keeps
/// it in memory, so "what did Vision do yesterday?" has an answer.
public enum AgentEvent: Sendable, Hashable {
    case usedTool(name: String, arguments: JSONValue, result: String)
    case toolFailed(name: String, error: String)
    case confirmed(ActionPreview)
    case edited(ActionPreview, JSONValue)
    case declined(ActionPreview, reason: String?)
    case answered(String)
}

public struct AgentResult: Sendable {
    public var answer: String
    public var events: [AgentEvent]
    /// The whole exchange, for a follow-up command ("now send it").
    public var transcript: [ChatMessage]

    public var actionsTaken: [AgentEvent] {
        events.filter { if case .confirmed = $0 { true } else if case .edited = $0 { true } else { false } }
    }
}

/// The tool-calling loop: ask the model, run the tools it picks, feed back the results, repeat until it
/// answers. Tools that write or send stop at the `ConfirmationHandler` first; a "no" goes back to the
/// model as a result so it can adjust or explain, and nothing runs without your yes.
public struct Agent: Sendable {
    public var provider: any LanguageModelProvider
    public var tools: [any AgentTool]
    public var confirmations: any ConfirmationHandler
    public var instructions: String
    public var maxSteps: Int

    public init(provider: any LanguageModelProvider, tools: [any AgentTool], confirmations: any ConfirmationHandler,
                instructions: String = Agent.defaultInstructions(), maxSteps: Int = 8) {
        // Models without native tool calling get it through prompting.
        self.provider = provider.supportsNativeTools ? provider : PromptedToolsProvider(provider)
        self.tools = tools
        self.confirmations = confirmations
        self.instructions = instructions
        self.maxSteps = maxSteps
    }

    public static func defaultInstructions(name: String = "Vision", now: Date = .now) -> String {
        """
        You are \(name), the assistant inside OpenListen. The user wears a microphone and speaks commands \
        to you; they arrive as text from speech recognition, so expect small mistakes. Today is \
        \(now.formatted(date: .complete, time: .shortened)).
        Use the tools to look things up before answering; never invent emails, events or facts. Anything \
        about email or the inbox: use the gmail tools, never memory. To act \
        (draft, create, send), call the tool: the user sees a preview and confirms, so don't ask for \
        permission in words first. Write drafts in the user's voice, short and ready to send. If the user \
        declines an action, don't retry it unless they asked for a change. Answer exactly what was asked: \
        about one email, talk about that one only. Reply in one or two short sentences that can be read aloud.
        """
    }

    public func run(_ command: String, history: [ChatMessage] = []) async throws -> AgentResult {
        var messages: [ChatMessage] = [.system(instructions)] + history.filter { $0.role != .system } + [.user(command)]
        var events: [AgentEvent] = []
        let specs = tools.map(\.spec)
        var done: Set<String> = []
        // Set once the model repeats a call: from then on it gets no tools, so it has to answer.
        var mustAnswer = false

        for _ in 0..<maxSteps {
            try Task.checkCancellation()
            let response = try await provider.respond(to: ChatRequest(messages: messages, tools: mustAnswer ? [] : specs, temperature: 0.2))
            messages.append(response.message)
            guard !response.toolCalls.isEmpty else {
                events.append(.answered(response.text))
                return AgentResult(answer: response.text, events: events, transcript: messages)
            }
            for call in response.toolCalls {
                // Small models repeat a call they already made instead of answering. Don't run it again
                // (a second draft, a second send); point back at the result they have.
                let key = call.name + " " + Self.meaningful(call.arguments).jsonString
                if done.contains(key) {
                    messages.append(.tool("You already have this result above. Answer the user now, without calling a tool.", for: call))
                    mustAnswer = true
                    continue
                }
                done.insert(key)
                let result = await perform(call, events: &events)
                messages.append(.tool(result, for: call))
            }
        }
        let answer = "I stopped after \(maxSteps) steps without finishing. Try asking in smaller pieces."
        events.append(.answered(answer))
        return AgentResult(answer: answer, events: events, transcript: messages)
    }

    /// Arguments without empty values: {"query": ""} asks the same as {}.
    static func meaningful(_ arguments: JSONValue) -> JSONValue {
        guard let object = arguments.object else { return arguments }
        return .object(object.filter { _, value in value.string?.isEmpty != true && value != .null })
    }

    private func perform(_ call: ToolCall, events: inout [AgentEvent]) async -> String {
        guard let tool = tools.first(where: { $0.spec.name == call.name }) else {
            events.append(.toolFailed(name: call.name, error: "unknown tool"))
            return "There is no tool named \(call.name). Available: \(tools.map(\.spec.name).joined(separator: ", "))."
        }
        var arguments = call.arguments
        if tool.risk.needsConfirmation {
            let preview = await tool.preview(arguments)
            switch await confirmations.confirm(preview) {
            case .approve:
                events.append(.confirmed(preview))
            case let .approveEdited(edited):
                events.append(.edited(preview, edited))
                arguments = edited
            case let .reject(reason):
                events.append(.declined(preview, reason: reason))
                return "The user declined this action\(reason.map { ": \($0)" } ?? ""). It was not done."
            }
        }
        do {
            let result = try await tool.run(arguments)
            events.append(.usedTool(name: call.name, arguments: arguments, result: result))
            return result
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            events.append(.toolFailed(name: call.name, error: message))
            return "Error: \(message)"
        }
    }
}
