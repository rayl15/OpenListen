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
    /// The largest prompt sent to the model, estimated in tokens.
    public var promptTokens = 0
    /// Earlier exchanges dropped and tool results shortened to fit the model's window.
    public var droppedExchanges = 0
    public var shortenedResults = 0

    public init(answer: String, events: [AgentEvent], transcript: [ChatMessage] = [], promptTokens: Int = 0,
                droppedExchanges: Int = 0, shortenedResults: Int = 0) {
        self.answer = answer
        self.events = events
        self.transcript = transcript
        self.promptTokens = promptTokens
        self.droppedExchanges = droppedExchanges
        self.shortenedResults = shortenedResults
    }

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
    /// Room for each reply: an answer, a tool call or a draft. At most a quarter of a small model's window.
    public var replyTokens = 1_024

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
        let current = messages.count - 1
        var events: [AgentEvent] = []
        let specs = tools.map(\.spec)
        let reply = min(replyTokens, max(256, provider.contextTokens / 4))
        let budget = ContextBudget(contextTokens: provider.contextTokens, replyTokens: reply)
        var stats = (tokens: 0, dropped: 0, shortened: 0)
        func finish(_ answer: String) -> AgentResult {
            AgentResult(answer: answer, events: events, transcript: messages, promptTokens: stats.tokens,
                        droppedExchanges: stats.dropped, shortenedResults: stats.shortened)
        }
        var done: Set<String> = []
        // Set once the model repeats a call: from then on it gets no tools, so it has to answer.
        var mustAnswer = false

        for _ in 0..<maxSteps {
            try Task.checkCancellation()
            let offered = mustAnswer ? [] : specs
            // Only what's sent is cut: the transcript keeps every result whole.
            let fit = budget.fit(messages, current: current, tools: offered)
            stats = (max(stats.tokens, fit.tokens), max(stats.dropped, fit.droppedExchanges), max(stats.shortened, fit.shortenedResults))
            let response = try await provider.respond(to: ChatRequest(messages: fit.messages, tools: offered, temperature: 0.2,
                                                                      maxTokens: reply))
            messages.append(response.message)
            guard !response.toolCalls.isEmpty else {
                events.append(.answered(response.text))
                return finish(response.text)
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
        // Out of steps. Small models keep looking things up when they already have what they need (LFM3,
        // asked "is my last email important?", read it, then searched memory and Gmail for 7 more steps).
        // One last turn without tools: answer from the results so far.
        try Task.checkCancellation()
        messages.append(.user("Stop looking things up. Using only the results above, answer my request now in one or two short sentences. If they don't answer it, say what you found."))
        let fit = budget.fit(messages, current: current, tools: [])
        stats = (max(stats.tokens, fit.tokens), max(stats.dropped, fit.droppedExchanges), max(stats.shortened, fit.shortenedResults))
        if let last = try? await provider.respond(to: ChatRequest(messages: fit.messages, tools: [], temperature: 0.2, maxTokens: reply)),
           last.toolCalls.isEmpty, !last.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            messages.append(last.message)
            events.append(.answered(last.text))
            return finish(last.text)
        }
        let answer = "I stopped after \(maxSteps) steps without finishing. Try asking in smaller pieces."
        events.append(.answered(answer))
        return finish(answer)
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
