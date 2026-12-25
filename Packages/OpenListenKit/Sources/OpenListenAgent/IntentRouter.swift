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
        return Self.intent(routed.intent, sender: sender, saying: routed.reply)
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
        other: anything else, for example finding several emails, searching for a topic, calendar, memory or \
        general questions.
        sender: the person or company the user named, exactly as said: who the email is from, or who to reply         to ("reply to Priya" means Priya). Empty only if the user named nobody. Never the user themselves.
        reply: for draft_reply, what the reply should say, in the user's words; else empty.
        """

    #if canImport(FoundationModels)
    @Generable
    struct Routed {
        @Guide(description: "Which kind of command", .anyOf(["summarise_email", "draft_reply", "other"]))
        var intent: String
        @Guide(description: "The person or company the user named (who the email is from, or who to reply to), or empty")
        var sender: String
        @Guide(description: "For draft_reply: what the reply should say; otherwise empty")
        var reply: String
    }
    #endif

    static func intent(_ intent: String, sender: String, saying: String) -> CommandIntent {
        let sender = cleanSender(sender)
        let saying = saying.trimmingCharacters(in: .whitespacesAndNewlines)
        switch intent {
        case "summarise_email": return .summariseEmail(from: sender)
        case "draft_reply" where !saying.isEmpty: return .draftReply(to: sender, saying: saying)
        default: return .other
        }
    }

    /// A name the model missed: "reply to Priya …", "from Thomas Cook". Speech recognition capitalizes names.
    static func namedPerson(in command: String) -> String? {
        let pattern = #/\b(?:to|from)\s+((?:[A-Z][\w'’-]*)(?:\s+[A-Z][\w'’-]*)?)/#
        guard let match = command.firstMatch(of: pattern) else { return nil }
        return cleanSender(String(match.output.1))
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
