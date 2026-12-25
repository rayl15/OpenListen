import Foundation
import OpenListenAI

/// Keeps a request inside the model's context window. The prompt grows during a command (each tool
/// result is added) and across commands (history), and nothing else stops it at the model's limit:
/// a small on-device model given too much either fails or quietly loses the instructions.
///
/// Before every model call: drop the oldest earlier exchanges first, then shorten this command's
/// tool results, oldest first. The instructions and the current command are never touched, and a tool
/// result is shortened rather than removed, so each tool call keeps its answer.
public struct ContextBudget: Sendable {
    /// The model's whole window, prompt and reply together.
    public var contextTokens: Int
    /// Room kept for the reply.
    public var replyTokens: Int

    public init(contextTokens: Int, replyTokens: Int) {
        self.contextTokens = contextTokens
        self.replyTokens = replyTokens
    }

    /// Tokens the prompt may use.
    public var promptLimit: Int { max(256, contextTokens - replyTokens) }

    /// What fitting did, for the log.
    public struct Fit: Sendable, Equatable {
        public var messages: [ChatMessage]
        public var tokens: Int
        public var droppedExchanges = 0
        public var shortenedResults = 0
        public var trimmed: Bool { droppedExchanges > 0 || shortenedResults > 0 }
    }

    /// - Parameter current: index of the current command in `messages`. Before it: the instructions and
    ///   earlier exchanges; from it on: this command and its steps.
    public func fit(_ messages: [ChatMessage], current: Int, tools: [ToolSpec]) -> Fit {
        let toolTokens = tools.reduce(0) { $0 + Self.tokens($1) }
        var messages = messages
        var current = current
        var fit = Fit(messages: messages, tokens: 0)
        func total() -> Int { toolTokens + messages.reduce(0) { $0 + Self.tokens($1) } }

        // 1. Earlier exchanges, oldest first, a whole turn at a time (a user message and everything up
        //    to the next one), so a tool call never loses its result.
        let firstHistory = messages.first?.role == .system ? 1 : 0
        while total() > promptLimit, firstHistory < current {
            var end = firstHistory + 1
            while end < current, messages[end].role != .user { end += 1 }
            messages.removeSubrange(firstHistory..<end)
            current -= end - firstHistory
            fit.droppedExchanges += 1
        }

        // 2. This command's tool results, oldest first: first to a short excerpt, then, if that's not
        //    enough, whatever is left of the room goes to the newest.
        let results = messages.indices.filter { $0 > current && messages[$0].role == .tool }
        var shortened: Set<Int> = []
        for keep in [Self.excerptCharacters, 0] {
            for index in results.dropLast(keep == 0 ? 0 : 1) where total() > promptLimit {
                let original = messages[index].content
                var length = original.count
                // The estimate counts bytes, so a cut by characters can land a token short: cut again.
                while total() > promptLimit, length > keep {
                    let over = total() - promptLimit
                    length = max(keep, min(length - 1, length - over * Self.charactersPerToken - Self.cutNote.utf8.count))
                    messages[index].content = String(original.prefix(length)) + Self.cutNote
                }
                if messages[index].content != original { shortened.insert(index) }
            }
        }

        fit.shortenedResults = shortened.count
        fit.messages = messages
        fit.tokens = total()
        return fit
    }

    static let excerptCharacters = 400
    static let cutNote = "\n[…cut to fit]"

    // MARK: estimates

    /// Errs high on purpose: English runs about 4 characters a token, other languages and JSON fewer.
    static let charactersPerToken = 3

    static func tokens(_ text: String) -> Int { (text.utf8.count + charactersPerToken - 1) / charactersPerToken }

    static func tokens(_ message: ChatMessage) -> Int {
        // A few tokens of role and formatting per message.
        6 + tokens(message.content) + message.toolCalls.reduce(0) { $0 + 4 + tokens($1.name) + tokens($1.arguments.jsonString) }
    }

    static func tokens(_ tool: ToolSpec) -> Int {
        8 + tokens(tool.name) + tokens(tool.description) + tokens(tool.parameters.jsonString)
    }
}
