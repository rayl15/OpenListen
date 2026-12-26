import Foundation

/// What the iPhone and the Watch say to each other over WatchConnectivity. Compiled into both apps.
///
/// - iPhone → Watch: a `WatchSnapshot` as the application context (the latest one wins; delivered when the
///   Watch app next runs).
/// - Watch → iPhone: recordings as file transfers with `WatchRecording` metadata, and taps on to-dos as
///   `WatchRequest` user-info transfers (queued, delivered even if the iPhone app isn't running).
enum WatchProtocol {
    static let snapshotKey = "snapshot"
    static let requestKey = "request"
}

/// What the Watch shows: your open to-dos, suggestions to check, and today's digest.
struct WatchSnapshot: Codable, Equatable, Sendable {
    struct Item: Codable, Equatable, Identifiable, Sendable {
        /// The to-do's identity on the iPhone, opaque to the Watch.
        var id: String
        var task: String
        /// "Tomorrow 5:00 PM · Priya asked you".
        var detail: String
        var quote: String?
        var waitingOn: Bool
        var overdue: Bool
    }

    var todos: [Item] = []
    var suggestions: [Item] = []
    /// All suggestions, when there are more than are sent.
    var suggestionCount = 0
    /// Today's digest headline, when there is one.
    var headline: String?
    var assistantName = "Vision"
    var updated = Date.now

    var context: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [WatchProtocol.snapshotKey: data]
    }

    init() {}

    init?(_ context: [String: Any]) {
        guard let data = context[WatchProtocol.snapshotKey] as? Data,
              let decoded = try? JSONDecoder().decode(WatchSnapshot.self, from: data) else { return nil }
        self = decoded
    }
}

/// A tap on the Watch, for the iPhone to carry out.
struct WatchRequest: Codable, Sendable {
    enum Action: String, Codable, Sendable {
        case done, accept, dismiss
    }

    var action: Action
    var id: String

    var userInfo: [String: Any] {
        guard let data = try? JSONEncoder().encode(self) else { return [:] }
        return [WatchProtocol.requestKey: data]
    }

    init(_ action: Action, id: String) {
        self.action = action
        self.id = id
    }

    init?(_ userInfo: [String: Any]) {
        guard let data = userInfo[WatchProtocol.requestKey] as? Data,
              let decoded = try? JSONDecoder().decode(WatchRequest.self, from: data) else { return nil }
        self = decoded
    }
}

/// A recording made on the Watch: sent as a file, with this as its metadata.
struct WatchRecording: Sendable {
    enum Kind: String, Sendable {
        /// A note or a conversation: processed like the Bee's recordings.
        case note
        /// A question or command for the assistant: run as soon as it arrives.
        case ask
    }

    var kind: Kind
    var start: Date
    var duration: TimeInterval

    var metadata: [String: Any] {
        ["kind": kind.rawValue, "start": start.timeIntervalSince1970, "duration": duration]
    }

    init(kind: Kind, start: Date, duration: TimeInterval) {
        self.kind = kind
        self.start = start
        self.duration = duration
    }

    init?(_ metadata: [String: Any]?) {
        guard let metadata, let kind = (metadata["kind"] as? String).flatMap(Kind.init),
              let start = metadata["start"] as? TimeInterval else { return nil }
        self.kind = kind
        self.start = Date(timeIntervalSince1970: start)
        duration = metadata["duration"] as? TimeInterval ?? 0
    }
}
