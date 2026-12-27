import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// What a command asks for, as far as the fixed recipes go. Anything else goes to the agent.
public enum CommandIntent: Sendable, Equatable {
    /// "What's my last email about?", "check my last email from Priya": one email, summarised.
    case summariseEmail(from: String?)
    /// "Reply to Priya saying I can join on Friday": a draft reply to their latest email.
    case draftReply(to: String?, saying: String)
    /// "Do I have any emails from the bank?", "find the email about my refund": a few matching emails,
    /// answered in a sentence or two. `question` is the command, for the answer.
    case findEmails(from: String?, about: String?, question: String)
    case other
}

/// Decides which recipe a command needs. One small, fixed question, instead of letting a small model
/// plan a chain of tool calls.
public protocol IntentRouter: Sendable {
    func route(_ command: String) async throws -> CommandIntent
}

/// Apple's on-device model, with its answer constrained to the three choices (guided generation).
public struct AppleIntentRouter: IntentRouter {
    public init() {}

    public func route(_ command: String) async throws -> CommandIntent {
        #if canImport(FoundationModels)
        let session = LanguageModelSession(instructions: Self.instructions)
        let routed = try await session.respond(to: command, generating: Routed.self,
                                               options: GenerationOptions(temperature: 0)).content
        let sender = routed.sender.isEmpty ? Self.namedPerson(in: command) ?? "" : routed.sender
        return Self.intent(routed.intent, sender: sender, saying: routed.reply, topic: routed.topic, command: command)
        #else
        return .other
        #endif
    }

    static let instructions = """
        You sort spoken commands for an email assistant. The text comes from speech recognition, so expect \
        filler words and small mistakes.
        summarise_email: the user wants to know what one email says or whether they need to act on it: their \
        last or latest email, or the latest one from a person or company.
        draft_reply: the user wants to reply, respond or write back to an email.
        find_emails: the user wants to know whether they have emails from someone or about something, or to \
        find, search for or list emails (not just their single latest email).
        other: anything that isn't about email, for example calendar, to-dos, reminders, their own \
        conversations or memory, or general questions. What someone said, talked about or mentioned \
        (in person, in a meeting, on a call) is other, unless the user says it was in an email.
        sender: the person or company the user named, exactly as said: who the email is from, or who to reply         to ("reply to Priya" means Priya). Empty only if the user named nobody. Never the user themselves.
        reply: for draft_reply, what the reply should say, in the user's words; else empty.
        topic: for find_emails, the subject to search for in a few words ("refund", "fish oil order"); empty if \
        the user only named a sender.
        """

    #if canImport(FoundationModels)
    @Generable
    struct Routed {
        @Guide(description: "Which kind of command", .anyOf(["summarise_email", "draft_reply", "find_emails", "other"]))
        var intent: String
        @Guide(description: "The person or company the user named (who the email is from, or who to reply to), or empty")
        var sender: String
        @Guide(description: "For draft_reply: what the reply should say; otherwise empty")
        var reply: String
        @Guide(description: "For find_emails: what the emails are about, in a few words; otherwise empty")
        var topic: String
    }
    #endif

    static func intent(_ intent: String, sender: String, saying: String, topic: String = "", command: String = "") -> CommandIntent {
        // A sender the user never said is the model's guess (it once replied to a name from its own
        // instructions): drop it rather than write to the wrong person.
        let sender = cleanSender(sender).flatMap { command.isEmpty || said($0, in: command) ? $0 : nil }
        let saying = saying.trimmingCharacters(in: .whitespacesAndNewlines)
        // "What did Sam say about the tickets?" is about a conversation; Apple's model calls it email anyway.
        if ["summarise_email", "find_emails"].contains(intent), aboutConversation(command) { return .other }
        switch intent {
        case "summarise_email": return .summariseEmail(from: sender)
        case "draft_reply" where !saying.isEmpty: return .draftReply(to: sender, saying: saying)
        case "find_emails":
            let topic = cleanTopic(topic, sender: sender)
            guard sender != nil || topic != nil else { return .other } // nothing to search for: ask the agent
            return .findEmails(from: sender, about: topic, question: command)
        default: return .other
        }
    }

    /// A name the model missed: "reply to Priya …", "from Thomas Cook". Speech recognition capitalizes names.
    static func namedPerson(in command: String) -> String? {
        let pattern = #/\b(?:to|from)\s+((?:[A-Z][\w'’-]*)(?:\s+[A-Z][\w'’-]*)?)/#
        guard let match = command.firstMatch(of: pattern) else { return nil }
        return cleanSender(String(match.output.1))
    }

    /// Talk of saying or discussing, with no word for email: a question for memory, not Gmail.
    static func aboutConversation(_ command: String) -> Bool {
        let words = Set(command.lowercased().split { !$0.isLetter }.map(String.init))
        let talk: Set = ["say", "said", "says", "talk", "talked", "talking", "mention", "mentioned", "discuss", "discussed",
                         "told", "tell", "meeting", "call", "conversation", "chat", "chatted"]
        let mail: Set = ["email", "emails", "mail", "mails", "inbox", "send", "sent", "wrote", "write", "message", "newsletter", "gmail"]
        return !words.isDisjoint(with: talk) && words.isDisjoint(with: mail)
    }

    /// Whether the user said this name: any word of it of three letters or more ("the bank" → "bank").
    static func said(_ name: String, in command: String) -> Bool {
        let spoken = Set(command.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
        let words = name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count >= 3 || name.count < 3 }
        return words.contains { spoken.contains($0) }
    }

    /// A topic worth searching for: not empty, not a filler, not just the sender again.
    static func cleanTopic(_ text: String, sender: String?) -> String? {
        let topic = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let fillers: Set = ["", "email", "emails", "mail", "inbox", "any", "anything", "none", "n/a", "unknown", "empty", "null"]
        guard !fillers.contains(topic.lowercased()), topic.lowercased() != sender?.lowercased(),
              topic.split(separator: " ").count <= 6 else { return nil }
        return topic
    }

    /// Small models fill an empty slot with something: "me", "unknown", "the sender".
    static func cleanSender(_ text: String) -> String? {
        var name = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["from:", "from "] where name.lowercased().hasPrefix(prefix) { name = String(name.dropFirst(prefix.count)) }
        name = name.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let placeholders: Set = ["", "me", "my", "myself", "i", "user", "the user", "you", "unknown", "none", "n/a", "na", "null",
                                 "empty", "from", "sender", "the sender", "someone", "anyone", "xyz", "inbox", "email", "my email"]
        guard !placeholders.contains(name.lowercased()), name.split(separator: " ").count <= 4 else { return nil }
        return name
    }
}
