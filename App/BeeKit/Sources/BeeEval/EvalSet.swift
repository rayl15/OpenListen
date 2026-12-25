import Foundation

/// One conversation in the evaluation set: the transcript as the pipeline sees it, and what a person
/// says should come out of it. Real conversations live in `eval/` (git-ignored, personal); synthetic
/// ones in `tools/eval/synthetic/`. Format: `docs/EVAL.md`.
public struct EvalConversation: Codable, Sendable, Hashable {
    public var id: String
    /// "device" (exported from the phone) or "synthetic".
    public var source: String
    public var start: Date?
    public var utterances: [Line]
    /// What a person labelled. Nil: not labelled yet; skipped when scoring.
    public var labels: Labels?
    /// What the app produced on the phone at export time, for reference.
    public var appItems: [Item]?
    /// What this example is meant to test ("tv in the background", "hypothetical").
    public var note: String?

    public struct Line: Codable, Sendable, Hashable {
        /// "Me", a name, or "Speaker 2".
        public var speaker: String
        public var start: Double
        public var end: Double
        public var text: String

        public init(speaker: String, start: Double, end: Double, text: String) {
            self.speaker = speaker
            self.start = start
            self.end = end
            self.text = text
        }
    }

    public struct Labels: Codable, Sendable, Hashable {
        /// TV, a podcast, a video or a song, not people talking with Me.
        public var media: Bool
        /// Everything that should become a to-do or a "waiting on". Empty: nothing should.
        public var items: [Item]

        public init(media: Bool, items: [Item]) {
            self.media = media
            self.items = items
        }
    }

    public struct Item: Codable, Sendable, Hashable {
        public var task: String
        public var owner: Owner
        /// The words it comes from, copied from the transcript.
        public var quote: String
        public var due: String?

        public init(task: String, owner: Owner, quote: String, due: String? = nil) {
            self.task = task
            self.owner = owner
            self.quote = quote
            self.due = due
        }
    }

    /// Me: Me agreed to it or was asked and accepted. Other: someone else agreed to do it for Me.
    public enum Owner: String, Codable, Sendable, Hashable {
        case me, other, unclear
    }

    public init(id: String, source: String, start: Date? = nil, utterances: [Line], labels: Labels?, appItems: [Item]? = nil, note: String? = nil) {
        self.id = id
        self.source = source
        self.start = start
        self.utterances = utterances
        self.labels = labels
        self.appItems = appItems
        self.note = note
    }

    public static func load(from directory: URL) throws -> [EvalConversation] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return try files.map { url in
            do { return try decoder.decode(EvalConversation.self, from: Data(contentsOf: url)) }
            catch { throw EvalError("\(url.lastPathComponent): \(error)") }
        }
    }
}

public struct EvalError: Error, CustomStringConvertible {
    public var description: String
    public init(_ description: String) { self.description = description }
}
