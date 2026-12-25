import Foundation
import OpenListenAI

/// How much a tool can change. Anything that writes outside OpenListen or speaks for you waits for
/// your yes: the agent drafts, you confirm.
public enum ToolRisk: Int, Sendable, Comparable, Codable {
    /// Looks something up (search email, read the calendar, search memory). Runs straight away.
    case read = 0
    /// Changes only OpenListen's own data, reversibly (save a note to memory). Runs straight away.
    case local = 1
    /// Creates or changes something in another app or account (a draft, a reminder, an event). Asks first.
    case write = 2
    /// Can't be taken back and reaches other people (send an email, post a message). Asks first, always.
    case send = 3

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    public var needsConfirmation: Bool { self >= .write }
}

/// What the confirmation sheet shows before a tool runs: a plain title ("Reply to Priya"), the full
/// content to check (the draft itself), and the arguments the model chose, which you can edit.
public struct ActionPreview: Sendable, Hashable {
    public var toolName: String
    public var title: String
    public var detail: String
    public var risk: ToolRisk
    public var arguments: JSONValue

    public init(toolName: String, title: String, detail: String, risk: ToolRisk, arguments: JSONValue) {
        self.toolName = toolName
        self.title = title
        self.detail = detail
        self.risk = risk
        self.arguments = arguments
    }
}

public enum ConfirmationDecision: Sendable, Hashable {
    case approve
    /// You changed the draft (or other arguments) before saying yes.
    case approveEdited(JSONValue)
    case reject(reason: String?)
}

/// The UI side of "draft, then confirm": a sheet in the app, a notification action, or a spoken
/// "Send it?" for hands-free use.
public protocol ConfirmationHandler: Sendable {
    func confirm(_ preview: ActionPreview) async -> ConfirmationDecision
}

/// Something the assistant can do.
public protocol AgentTool: Sendable {
    var spec: ToolSpec { get }
    var risk: ToolRisk { get }
    /// What to show before running it. Only called for tools that need confirmation.
    func preview(_ arguments: JSONValue) async -> ActionPreview
    /// Runs the tool and returns text for the model (keep it short: small models have small windows).
    func run(_ arguments: JSONValue) async throws -> String
}

extension AgentTool {
    public var name: String { spec.name }

    public func preview(_ arguments: JSONValue) async -> ActionPreview {
        ActionPreview(toolName: spec.name, title: spec.description, detail: arguments.jsonString, risk: risk, arguments: arguments)
    }
}

/// A tool made from closures, for small tools and tests.
public struct ClosureTool: AgentTool {
    public var spec: ToolSpec
    public var risk: ToolRisk
    let previewBody: (@Sendable (JSONValue) async -> ActionPreview)?
    let body: @Sendable (JSONValue) async throws -> String

    public init(_ spec: ToolSpec, risk: ToolRisk = .read,
                preview: (@Sendable (JSONValue) async -> ActionPreview)? = nil,
                run: @escaping @Sendable (JSONValue) async throws -> String) {
        self.spec = spec
        self.risk = risk
        self.previewBody = preview
        self.body = run
    }

    public func preview(_ arguments: JSONValue) async -> ActionPreview {
        if let previewBody { return await previewBody(arguments) }
        return ActionPreview(toolName: spec.name, title: spec.description, detail: arguments.jsonString, risk: risk, arguments: arguments)
    }

    public func run(_ arguments: JSONValue) async throws -> String {
        try await body(arguments)
    }
}

public struct ToolError: Error, LocalizedError, Sendable {
    public var message: String
    public init(_ message: String) { self.message = message }
    public var errorDescription: String? { message }
}

extension JSONValue {
    /// A required string argument, or a `ToolError` the model can read and correct.
    public func required(_ key: String) throws -> String {
        guard let value = self[key]?.string, !value.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ToolError("Missing argument “\(key)”.")
        }
        return value
    }
}
