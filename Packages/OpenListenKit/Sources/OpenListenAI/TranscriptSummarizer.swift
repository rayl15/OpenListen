import Foundation

/// Notes on one conversation, from any provider. Mirrors `ConversationNotes` in BeePipeline (which
/// uses Apple's `@Generable`) so the app can switch between them.
public struct TranscriptNotes: Sendable, Hashable, Codable {
    public struct ActionItem: Sendable, Hashable, Codable {
        public enum Owner: String, Sendable, Codable { case me, someoneElse, unclear }
        public var task: String
        public var owner: Owner
        public var due: String
        public var quote: String

        public init(task: String, owner: Owner, due: String = "", quote: String = "") {
            self.task = task
            self.owner = owner
            self.due = due
            self.quote = quote
        }
    }

    public var title: String
    public var summary: String
    public var actionItems: [ActionItem]
    public var topics: [String]
    /// Facts worth keeping about Me or the people Me talks to (second brain). Only stated, never guessed.
    public var facts: [String]
    public var people: [String]
    public var soundsLikeMedia: Bool

    public init(title: String, summary: String, actionItems: [ActionItem] = [], topics: [String] = [], facts: [String] = [], people: [String] = [], soundsLikeMedia: Bool = false) {
        self.title = title
        self.summary = summary
        self.actionItems = actionItems
        self.topics = topics
        self.facts = facts
        self.people = people
        self.soundsLikeMedia = soundsLikeMedia
    }
}

/// Map-reduce summaries with any `LanguageModelProvider`: the transcript is cut at speaker turns
/// into chunks that fit the model, each chunk gets notes, and the notes (never the raw text) are
/// merged. With a big cloud or Mac model the whole conversation is usually one chunk.
public struct TranscriptSummarizer: Sendable {
    public var provider: any LanguageModelProvider

    public init(provider: any LanguageModelProvider) {
        self.provider = provider
    }

    static let instructions = """
        You write notes on conversations recorded by a small microphone the user wears. In transcripts, "Me" \
        is the user. The transcript comes from speech recognition and can have mistakes. Be brief and factual. \
        Use only what was said; never invent tasks, names or facts. A task only counts if Me agreed to do it or \
        was asked to do it. Lines marked [bookmarked] matter to Me: cover them. Call Me "you" in what you write.

        Answer with one JSON object with these keys:
        "title": 3 to 7 words naming what the conversation was about
        "summary": two to four plain sentences on what was discussed and decided
        "actionItems": up to 5 of {"task": short imperative, "owner": "me" | "someoneElse" | "unclear", "due": when, in the speaker's words, or "", "quote": the transcript words it comes from, copied exactly}
        "topics": up to 4 topics, one or two words each
        "facts": up to 5 durable facts stated about Me or people Me knows (preferences, plans, relationships, dates), each one sentence; empty if none
        "people": names of people mentioned or speaking
        "soundsLikeMedia": true if this sounds like a TV show, podcast, video or song, not people talking with Me
        """

    public func notes(for lines: [String]) async throws -> TranscriptNotes {
        let budget = max(800, provider.contextTokens - 1_500)
        let chunks = Self.chunk(lines, budget: budget)
        guard !chunks.isEmpty else { throw ProviderError.badResponse("empty transcript") }
        var parts: [TranscriptNotes] = []
        for (i, chunk) in chunks.enumerated() {
            try Task.checkCancellation()
            let context = chunks.count > 1 ? "This is part \(i + 1) of \(chunks.count) of one conversation.\n\n" : ""
            parts.append(try await ask("\(context)Transcript:\n\n\(chunk)"))
        }
        return try await merge(parts)
    }

    func merge(_ parts: [TranscriptNotes]) async throws -> TranscriptNotes {
        if parts.count == 1 { return parts[0] }
        let listed = parts.enumerated().map { i, part in
            var text = "Part \(i + 1): \(part.title). \(part.summary)"
            for item in part.actionItems { text += "\n  task (\(item.owner.rawValue)): \(item.task) — \"\(item.quote)\"" }
            for fact in part.facts { text += "\n  fact: \(fact)" }
            if !part.people.isEmpty { text += "\n  people: \(part.people.joined(separator: ", "))" }
            return text
        }.joined(separator: "\n")
        var merged = try await ask("These are notes on consecutive parts of one conversation. Combine them into notes on the whole conversation. Merge duplicate tasks and facts and keep their quotes.\n\n\(listed)")
        merged.soundsLikeMedia = merged.soundsLikeMedia || parts.allSatisfy(\.soundsLikeMedia)
        return merged
    }

    func ask(_ prompt: String) async throws -> TranscriptNotes {
        let request = ChatRequest(messages: [.system(Self.instructions), .user(prompt)], temperature: 0.2, maxTokens: 1_200, wantsJSON: true)
        let response = try await provider.respond(to: request)
        guard let json = JSONValue.extractObject(from: response.text) else {
            throw ProviderError.badResponse("no JSON in the model's notes")
        }
        return Self.decode(json)
    }

    /// Lenient: small models drop keys and get types wrong; keep what's usable.
    static func decode(_ json: JSONValue) -> TranscriptNotes {
        func strings(_ key: String) -> [String] { json[key]?.array?.compactMap(\.string) ?? [] }
        let items: [TranscriptNotes.ActionItem] = (json["actionItems"]?.array ?? []).compactMap { item in
            guard let task = item["task"]?.string, !task.isEmpty else { return nil }
            let owner = TranscriptNotes.ActionItem.Owner(rawValue: item["owner"]?.string ?? "") ?? .unclear
            return .init(task: task, owner: owner, due: item["due"]?.string ?? "", quote: item["quote"]?.string ?? "")
        }
        return TranscriptNotes(
            title: json["title"]?.string ?? "Conversation",
            summary: json["summary"]?.string ?? "",
            actionItems: Array(items.prefix(5)),
            topics: Array(strings("topics").prefix(4)),
            facts: Array(strings("facts").prefix(5)),
            people: strings("people"),
            soundsLikeMedia: json["soundsLikeMedia"]?.bool ?? false
        )
    }

    /// Packs lines into chunks of about `budget` tokens, cutting only between lines.
    static func chunk(_ lines: [String], budget: Int) -> [String] {
        func estimate(_ text: String) -> Int { text.utf8.count / 3 + 1 }
        var chunks: [String] = []
        var current: [String] = []
        var size = 0
        for line in lines {
            let cost = estimate(line)
            if size + cost > budget, !current.isEmpty {
                chunks.append(current.joined(separator: "\n"))
                current = []
                size = 0
            }
            current.append(line)
            size += cost
        }
        if !current.isEmpty { chunks.append(current.joined(separator: "\n")) }
        return chunks
    }
}
