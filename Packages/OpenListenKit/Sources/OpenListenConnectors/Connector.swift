import Foundation
import OpenListenAgent
import OpenListenAI

/// A source of tools the assistant can use: your memory, Gmail, Calendar, any MCP server. Each one
/// is switched on separately in Settings and lists exactly what it can do and what needs your yes.
public protocol Connector: Sendable {
    var id: String { get }
    var displayName: String { get }
    /// Where the data goes when a tool runs. Your memory stays on the phone; Gmail talks to Google.
    var summary: String { get }
    func tools() async throws -> [any AgentTool]
}

/// Supplies an OAuth access token, refreshed as needed. The app implements it with
/// ASWebAuthenticationSession and keeps the refresh token in the Keychain.
public protocol AccessTokenProvider: Sendable {
    func accessToken() async throws -> String
}

public struct StaticToken: AccessTokenProvider {
    public var token: String
    public init(_ token: String) { self.token = token }
    public func accessToken() async throws -> String { token }
}

extension Array where Element == any Connector {
    /// Every tool from every connector. A connector that fails (signed out, server down) is skipped
    /// and reported, so one bad connector doesn't take the assistant down.
    public func allTools() async -> (tools: [any AgentTool], failures: [String: String]) {
        var tools: [any AgentTool] = []
        var failures: [String: String] = [:]
        for connector in self {
            do { tools += try await connector.tools() } catch {
                failures[connector.displayName] = (error as? LocalizedError)?.errorDescription ?? String(describing: error)
            }
        }
        return (tools, failures)
    }
}
