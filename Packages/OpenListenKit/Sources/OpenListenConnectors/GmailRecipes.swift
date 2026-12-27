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
        case let .findEmails(sender, topic, question): try await find(from: sender, about: topic, question: question)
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
        let sender = Self.displayName(message.from)
        // The greeting is ours: a small model copies the one in the email, which greets the user.
        let text = Self.withoutGreeting(Self.withoutSubject(try await write(Self.replyInstructions, """
            The email:
            \(email)

            What the user wants to say: \(saying)
            """)))
        let body = Self.greeting(for: message.from) + "\n\n" + text
        guard let draft = try await gmail.tools().first(where: { $0.spec.name == "gmail_draft_reply" }) else {
            throw ToolError("Gmail drafts aren't available.")
        }
        var arguments: JSONValue = ["id": .string(message.id), "body": .string(body)]
        let preview = await draft.preview(arguments)
        let name = sender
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

    /// A handful of matching emails (headers only), answered in a sentence or two.
    func find(from sender: String?, about topic: String?, question: String) async throws -> AgentResult {
        var query = Self.findQuery(from: sender, about: topic)
        var ids = try await gmail.messageIDs(query, max: 5)
        if ids.isEmpty, sender != nil {
            // The router sometimes puts the subject in the sender slot ("the email about my flight booking"
            // → from: flight booking). Search the same words anywhere instead.
            query = Self.keywordQuery([sender, topic].compactMap { $0 }.joined(separator: " "))
            ids = try await gmail.messageIDs(query, max: 5)
        }
        guard !ids.isEmpty else {
            let retried = sender != nil && query != Self.findQuery(from: sender, about: topic)
            let what = retried ? "from or about \([sender, topic].compactMap { $0 }.joined(separator: " "))"
                : [sender.map { "from \($0)" }, topic.map { "about \($0)" }].compactMap { $0 }.joined(separator: " ")
            let answer = "I couldn't find any emails \(what)."
            return AgentResult(answer: answer, events: [.usedTool(name: "gmail_search", arguments: ["query": .string(query)], result: "No emails."),
                                                        .answered(answer)])
        }
        var lines: [String] = []
        for id in ids {
            let message = try await gmail.metadata(id)
            lines.append("- \(message.date) | from \(Self.displayName(message.from)) | \(message.subject) | \(message.snippet.prefix(160))")
        }
        let list = lines.joined(separator: "\n")
        let answer = try await write(Self.findInstructions, """
            The user asked: \(question)

            Matching emails, newest first:
            \(list)
            """)
        return AgentResult(answer: answer, events: [.usedTool(name: "gmail_search", arguments: ["query": .string(query)], result: list),
                                                    .answered(answer)])
    }

    /// "from:priya refund", built in code from the router's slots; never text from an email.
    static func findQuery(from sender: String?, about topic: String?) -> String {
        let parts = [sender.map { "from:\(queryName($0))" }, topic.map { $0.replacingOccurrences(of: "\"", with: "") }].compactMap { $0 }
        return parts.isEmpty ? "in:inbox" : parts.joined(separator: " ")
    }

    /// The words that matter, for a plain Gmail search: "the fish oil company" → "fish oil company".
    static func keywordQuery(_ text: String) -> String {
        let small: Set = ["the", "a", "an", "my", "of", "for", "about", "and", "from", "to", "on", "in", "any", "email", "emails"]
        let words = text.replacingOccurrences(of: "\"", with: "").split(separator: " ").filter { !small.contains($0.lowercased()) }
        return words.isEmpty ? "in:inbox" : words.joined(separator: " ")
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

    static let findInstructions = """
        Answer the user's question from this list of their emails, to be read aloud. One or two plain \
        sentences: whether there are any, and the newest one or two that matter (who, what, when). Talk to the \
        user as "you". Use only what the list says. No lists, no markdown, no greeting.
        """

    static let replyInstructions = """
        Write the user's reply to this email, in their voice, without a greeting (it's added separately): what \
        the user wants to say, then a short closing line such as "Thanks" or "Best", without a name. Plain text, \
        short and ready to send. Say only what the user asked to say; don't add promises, dates or details they \
        didn't give. No subject line, no markdown.
        """

    /// "Hi Priya," for a person; "Hi," for a shop, a team or a no-reply address.
    static func greeting(for from: String) -> String {
        let name = displayName(from)
        let address = from.split(separator: "<").dropFirst().first.map { $0.lowercased() } ?? from.lowercased()
        let mailbox = address.split(separator: "@").first.map(String.init) ?? ""
        let roles = ["noreply", "no-reply", "donotreply", "info", "update", "alert", "offer", "newsletter", "news", "hello",
                     "support", "team", "marketing", "notification", "mailer", "sales", "estatement", "service", "contact", "admin"]
        let words = name.split(separator: " ")
        let personLike = (1...3).contains(words.count) && words.allSatisfy { $0.allSatisfy { $0.isLetter || $0 == "-" || $0 == "'" } }
        guard personLike, !roles.contains(where: { mailbox.contains($0) }), name != from, let first = words.first else { return "Hi," }
        return "Hi \(first.prefix(1).uppercased() + first.dropFirst().lowercased()),"
    }

    /// A greeting line the model wrote anyway.
    static func withoutGreeting(_ text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if let first = lines.first?.trimmingCharacters(in: .whitespaces).lowercased(),
           ["hi", "hello", "hey", "dear"].contains(where: { first == $0 || first.hasPrefix($0 + " ") || first.hasPrefix($0 + ",") }),
           first.count < 40 {
            lines.removeFirst()
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// "Priya Nair <priya@example.com>" → "Priya Nair".
    public static func displayName(_ from: String) -> String {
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
