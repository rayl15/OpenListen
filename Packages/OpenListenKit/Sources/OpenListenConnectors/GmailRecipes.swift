import Foundation
import OpenListenAgent
import OpenListenAI

/// Fixed steps for the email commands people say most, run in code: find exactly the email, have the
/// model write only the summary or the reply text, and show a draft for approval. A small model is good
/// at writing a few sentences about one email, and unreliable at planning tool calls; this asks it
/// only for the first.
public struct GmailRecipes: Sendable {
    public var gmail: GmailConnector
    /// Writes the summary or the reply. No tools.
    public var writer: any LanguageModelProvider
    public var confirmations: any ConfirmationHandler

    public init(gmail: GmailConnector, writer: any LanguageModelProvider, confirmations: any ConfirmationHandler) {
        self.gmail = gmail
        self.writer = writer
        self.confirmations = confirmations
    }

    /// nil: no recipe for this; let the agent handle it.
    public func run(_ intent: CommandIntent) async throws -> AgentResult? {
        switch intent {
        case .other: nil
        case let .summariseEmail(sender): try await summarise(from: sender)
        case let .draftReply(sender, saying): try await reply(to: sender, saying: saying)
        }
    }

    // MARK: recipes

    func summarise(from sender: String?) async throws -> AgentResult {
        let query = sender.map { "from:\(Self.queryName($0))" } ?? ""
        var message = try await newest(query)
        var lead = ""
        if message == nil, let sender {
            message = try await newest("")
            lead = "I couldn't find an email from \(sender). Your latest one instead: "
        }
        guard let message else { return AgentResult(answer: "Your inbox is empty.", events: []) }
        let email = message.text(limit: gmail.bodyLimit)
        let summary = try await write(Self.summaryInstructions, email)
        let answer = lead + summary
        return AgentResult(answer: answer, events: [.usedTool(name: "gmail_latest", arguments: ["query": .string(query)], result: email),
                                                    .answered(answer)])
    }

    func reply(to sender: String?, saying: String) async throws -> AgentResult {
        let query = sender.map { "from:\(Self.queryName($0))" } ?? ""
        guard let message = try await newest(query) else {
            let answer = sender.map { "I couldn't find an email from \($0), so I didn't draft anything." } ?? "Your inbox is empty."
            return AgentResult(answer: answer, events: [])
        }
        let email = message.text(limit: gmail.bodyLimit)
        var events: [AgentEvent] = [.usedTool(name: "gmail_latest", arguments: ["query": .string(query)], result: email)]
        let body = Self.withoutSubject(try await write(Self.replyInstructions,
                                                      "The email:\n\(email)\n\nWhat the user wants to say: \(saying)"))
        guard let draft = try await gmail.tools().first(where: { $0.spec.name == "gmail_draft_reply" }) else {
            throw ToolError("Gmail drafts aren't available.")
        }
        var arguments: JSONValue = ["id": .string(message.id), "body": .string(body)]
        let preview = await draft.preview(arguments)
        let name = Self.displayName(message.from)
        switch await confirmations.confirm(preview) {
        case .approve:
            events.append(.confirmed(preview))
        case let .approveEdited(edited):
            events.append(.edited(preview, edited))
            arguments = edited
        case let .reject(reason):
            events.append(.declined(preview, reason: reason))
            let answer = "OK, I didn't save the reply to \(name)."
            events.append(.answered(answer))
            return AgentResult(answer: answer, events: events)
        }
        let result = try await draft.run(arguments)
        events.append(.usedTool(name: "gmail_draft_reply", arguments: arguments, result: result))
        let answer = "Saved a draft reply to \(name) in Gmail. It hasn't been sent."
        events.append(.answered(answer))
        return AgentResult(answer: answer, events: events)
    }

    // MARK: pieces

    private func newest(_ query: String) async throws -> GmailConnector.Message? {
        guard let id = try await gmail.messageIDs(query.isEmpty ? "in:inbox" : query, max: 1).first else { return nil }
        return try await gmail.read(id)
    }

    private func write(_ instructions: String, _ input: String) async throws -> String {
        let response = try await writer.respond(to: ChatRequest(messages: [.system(instructions), .user(input)],
                                                                temperature: 0.3, maxTokens: 400))
        return Self.plain(response.text)
    }

    static let summaryInstructions = """
        Summarise this email for the user, to be read aloud. Two or three plain sentences: who it's from, \
        what it's about, and whether the user needs to do anything and by when (or that it's just for \
        information). Talk to the user as "you", never "the recipient". Use only what the email says. No lists, \
        no markdown, no greeting.
        """

    static let replyInstructions = """
        Write the body of the user's reply to this email, in their voice. Plain text, short and ready to send: \
        a greeting with the sender's first name, what the user wants to say, and a short closing line, without \
        a signature or name. Say only what the user asked to say; don't add promises, dates or details they \
        didn't give. No subject line, no markdown.
        """

    /// "Priya Nair <priya@example.com>" → "Priya Nair".
    static func displayName(_ from: String) -> String {
        let name = from.split(separator: "<").first.map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\""))) } ?? ""
        return name.isEmpty ? from : name
    }

    /// Gmail matches a name in from: best without spaces or quotes: "from:priya" finds "Priya Nair".
    static func queryName(_ sender: String) -> String {
        let words = sender.split(separator: " ")
        return words.count > 1 ? "\"\(sender)\"" : sender
    }

    /// Markdown a small model adds anyway, read aloud as "asterisk asterisk".
    static func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in
                var line = Substring(line)
                while line.hasPrefix("#") { line = line.dropFirst() }
                return line.trimmingCharacters(in: .whitespaces)
            }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func withoutSubject(_ text: String) -> String {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard let first = lines.first, first.lowercased().hasPrefix("subject:") else { return text }
        return lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
