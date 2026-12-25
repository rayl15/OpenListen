import Foundation
import OpenListenAI
import OpenListenMemory

/// "OK Vision": takes a spoken command from any source, runs it through the agent with whatever
/// connectors are switched on, and records what happened in the second brain.
public struct Assistant: Sendable {
    public var name: String
    public var router: ModelRouter
    public var tools: [any AgentTool]
    public var confirmations: any ConfirmationHandler
    public var memory: MemoryStore?
    /// Tried before the agent: a fixed recipe for the command, or nil to let the agent work it out.
    public var recipe: (@Sendable (String) async throws -> AgentResult?)?

    public init(name: String = "Vision", router: ModelRouter, tools: [any AgentTool], confirmations: any ConfirmationHandler, memory: MemoryStore? = nil) {
        self.name = name
        self.router = router
        self.tools = tools
        self.confirmations = confirmations
        self.memory = memory
    }

    public var wakePhrases: WakePhraseDetector { WakePhraseDetector(name: name) }

    /// Runs a command. Text that still starts with the wake phrase has it stripped.
    public func handle(_ text: String, from source: CommandSource, history: [ChatMessage] = []) async throws -> AgentResult {
        let command = wakePhrases.detect(in: text)?.command ?? text
        let provider = try router.provider(for: .assistant)
        let result: AgentResult
        if let recipe, let done = try await recipe(command) {
            result = done
        } else {
            let agent = Agent(provider: provider, tools: tools, confirmations: confirmations,
                              instructions: Agent.defaultInstructions(name: name))
            result = try await agent.run(command, history: history)
        }
        try? await memory?.save(Memory(
            kind: .command,
            title: command,
            text: Self.describe(result),
            tags: [source.rawValue, provider.locality == .cloud ? "cloud" : "private"]
        ))
        return result
    }

    static func describe(_ result: AgentResult) -> String {
        var lines: [String] = []
        for event in result.events {
            switch event {
            case let .usedTool(name, _, _): lines.append("used \(name)")
            case let .toolFailed(name, error): lines.append("\(name) failed: \(error)")
            case let .confirmed(preview): lines.append("you approved: \(preview.title)")
            case let .edited(preview, _): lines.append("you edited and approved: \(preview.title)")
            case let .declined(preview, _): lines.append("you declined: \(preview.title)")
            case let .answered(text): lines.append("answer: \(text)")
            }
        }
        return lines.joined(separator: "\n")
    }
}
