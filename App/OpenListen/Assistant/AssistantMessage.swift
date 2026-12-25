import Foundation
import SwiftData

/// One entry in the assistant's chat thread: what you asked, what it did, a draft waiting for your yes,
/// and its answer. Kept on this iPhone like everything else.
@Model
final class AssistantMessage {
    enum Role: String { case user, assistant, action, error }
    enum Status: String { case queued, running, pending, approved, edited, declined, expired, done }

    @Attribute(.unique) var id: UUID
    var date: Date
    var roleRaw: String
    var text: String
    /// Action cards: the full thing to check (the email draft). Answers: the steps taken.
    var detail: String?
    var statusRaw: String?
    /// How the command arrived (`CommandSource` raw value).
    var sourceRaw: String?
    /// The recording a spoken command came from.
    var conversationID: UUID?
    var toolName: String?
    var argumentsJSON: String?

    init(role: Role, text: String, detail: String? = nil, status: Status? = nil, source: String? = nil,
         conversationID: UUID? = nil, toolName: String? = nil, argumentsJSON: String? = nil, date: Date = .now) {
        id = UUID()
        self.date = date
        roleRaw = role.rawValue
        self.text = text
        self.detail = detail
        statusRaw = status?.rawValue
        sourceRaw = source
        self.conversationID = conversationID
        self.toolName = toolName
        self.argumentsJSON = argumentsJSON
    }

    var role: Role { Role(rawValue: roleRaw) ?? .assistant }
    var status: Status? {
        get { statusRaw.flatMap(Status.init(rawValue:)) }
        set { statusRaw = newValue?.rawValue }
    }
}
