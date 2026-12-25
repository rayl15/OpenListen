import Foundation
import SQLite3

/// One thing the second brain knows: a conversation's notes, a fact, a to-do, a note you dictated,
/// a person, or a command you gave and what came of it. Every memory points back to its source so an
/// answer can always be checked against what was actually said.
public struct Memory: Sendable, Hashable, Codable, Identifiable {
    public enum Kind: String, Sendable, Codable, CaseIterable {
        case conversation, fact, todo, note, person, command
    }

    public var id: UUID
    public var kind: Kind
    public var title: String
    public var text: String
    public var occurredAt: Date
    /// The conversation (or other record) this came from, for "show me where I said that".
    public var sourceID: String?
    public var people: [String]
    public var tags: [String]

    public init(id: UUID = UUID(), kind: Kind, title: String = "", text: String, occurredAt: Date = .now,
                sourceID: String? = nil, people: [String] = [], tags: [String] = []) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.occurredAt = occurredAt
        self.sourceID = sourceID
        self.people = people
        self.tags = tags
    }
}

public enum MemoryStoreError: Error, LocalizedError, Sendable {
    case sqlite(String)

    public var errorDescription: String? {
        if case let .sqlite(message) = self { return "Memory store: \(message)" }
        return nil
    }
}

/// The second brain on disk: SQLite with an FTS5 index (BM25 ranking) over titles, text, people and
/// tags. At ~300 memories a day a year is ~100K rows, well within what full-text search handles on a
/// phone. Embeddings for semantic search come later as a second index keyed by the same ids.
public actor MemoryStore {
    nonisolated(unsafe) private var db: OpaquePointer?

    /// Opens (or creates) the store. `nil` keeps it in memory, for tests and previews.
    public init(url: URL? = nil) throws {
        var handle: OpaquePointer?
        let path = url?.path(percentEncoded: false) ?? ":memory:"
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &handle, flags, nil) == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "can't open \(path)"
            sqlite3_close(handle)
            throw MemoryStoreError.sqlite(message)
        }
        db = handle
        try Self.exec(handle, """
            PRAGMA journal_mode = WAL;
            CREATE TABLE IF NOT EXISTS memories (
                id TEXT PRIMARY KEY,
                kind TEXT NOT NULL,
                title TEXT NOT NULL,
                text TEXT NOT NULL,
                occurred_at REAL NOT NULL,
                source_id TEXT,
                people TEXT NOT NULL,
                tags TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS memories_time ON memories(occurred_at);
            CREATE VIRTUAL TABLE IF NOT EXISTS memories_fts USING fts5(id UNINDEXED, title, text, people, tags, tokenize = 'porter unicode61');
            """)
    }

    deinit {
        sqlite3_close(db)
    }

    // MARK: writing

    public func save(_ memory: Memory) throws {
        try transaction {
            try run("DELETE FROM memories_fts WHERE id = ?", [memory.id.uuidString])
            try run("""
                INSERT OR REPLACE INTO memories (id, kind, title, text, occurred_at, source_id, people, tags)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """, [memory.id.uuidString, memory.kind.rawValue, memory.title, memory.text,
                      memory.occurredAt.timeIntervalSince1970, memory.sourceID,
                      memory.people.joined(separator: "\n"), memory.tags.joined(separator: "\n")])
            try run("INSERT INTO memories_fts (id, title, text, people, tags) VALUES (?, ?, ?, ?, ?)",
                    [memory.id.uuidString, memory.title, memory.text, memory.people.joined(separator: " "), memory.tags.joined(separator: " ")])
        }
    }

    public func delete(id: UUID) throws {
        try transaction {
            try run("DELETE FROM memories WHERE id = ?", [id.uuidString])
            try run("DELETE FROM memories_fts WHERE id = ?", [id.uuidString])
        }
    }

    /// Deleting a conversation deletes everything learned from it.
    public func delete(sourceID: String) throws {
        try transaction {
            try run("DELETE FROM memories_fts WHERE id IN (SELECT id FROM memories WHERE source_id = ?)", [sourceID])
            try run("DELETE FROM memories WHERE source_id = ?", [sourceID])
        }
    }

    // MARK: reading

    public func memory(id: UUID) throws -> Memory? {
        try select("SELECT * FROM memories WHERE id = ?", [id.uuidString]).first
    }

    /// Full-text search, best match first. Words are matched by prefix and stem, so "meet" finds
    /// "meeting". An empty query returns the most recent memories.
    public func search(_ query: String, kinds: Set<Memory.Kind>? = nil, since: Date? = nil, limit: Int = 10) throws -> [Memory] {
        let match = Self.ftsQuery(query)
        var conditions: [String] = []
        var values: [Any?] = []
        if let kinds, !kinds.isEmpty {
            conditions.append("m.kind IN (\(kinds.map { _ in "?" }.joined(separator: ",")))")
            let names: [String] = kinds.map(\.rawValue).sorted()
            values.append(contentsOf: names.map { $0 as Any? })
        }
        if let since {
            conditions.append("m.occurred_at >= ?")
            values.append(since.timeIntervalSince1970)
        }
        let filter = conditions.isEmpty ? "" : " AND " + conditions.joined(separator: " AND ")
        if match.isEmpty {
            return try select("SELECT m.* FROM memories m WHERE 1 = 1\(filter) ORDER BY m.occurred_at DESC LIMIT ?", values + [limit])
        }
        return try select("""
            SELECT m.* FROM memories_fts f JOIN memories m ON m.id = f.id
            WHERE memories_fts MATCH ?\(filter)
            ORDER BY bm25(memories_fts, 0.0, 3.0, 1.0, 2.0, 1.0) LIMIT ?
            """, [match] + values + [limit])
    }

    public func recent(_ kinds: Set<Memory.Kind>? = nil, limit: Int = 20) throws -> [Memory] {
        try search("", kinds: kinds, limit: limit)
    }

    public func count() throws -> Int {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT COUNT(*) FROM memories", -1, &statement, nil) == SQLITE_OK else { throw error() }
        defer { sqlite3_finalize(statement) }
        return sqlite3_step(statement) == SQLITE_ROW ? Int(sqlite3_column_int64(statement, 0)) : 0
    }

    /// Turns what someone typed or said into a safe FTS5 query: each word quoted, prefix-matched,
    /// OR-ed so partial matches still rank.
    static func ftsQuery(_ text: String) -> String {
        let stop: Set<String> = ["a", "an", "the", "and", "or", "of", "to", "in", "on", "at", "for", "is", "was", "what",
                                 "did", "do", "does", "i", "me", "my", "about", "with", "say", "said", "tell", "who", "when"]
        let words = text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty && !stop.contains($0) }
        return words.map { "\"\($0)\"*" }.joined(separator: " OR ")
    }

    // MARK: SQLite plumbing

    private static func exec(_ db: OpaquePointer, _ sql: String) throws {
        var message: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &message) == SQLITE_OK else {
            let text = message.map { String(cString: $0) } ?? "unknown error"
            sqlite3_free(message)
            throw MemoryStoreError.sqlite(text)
        }
    }

    private func error() -> MemoryStoreError {
        .sqlite(String(cString: sqlite3_errmsg(db)))
    }

    private func transaction(_ body: () throws -> Void) throws {
        guard let db else { throw MemoryStoreError.sqlite("closed") }
        try Self.exec(db, "BEGIN IMMEDIATE")
        do {
            try body()
            try Self.exec(db, "COMMIT")
        } catch {
            try? Self.exec(db, "ROLLBACK")
            throw error
        }
    }

    private func prepare(_ sql: String, _ values: [Any?]) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw error() }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            switch value {
            case let text as String: sqlite3_bind_text(statement, index, text, -1, transient)
            case let number as Double: sqlite3_bind_double(statement, index, number)
            case let number as Int: sqlite3_bind_int64(statement, index, Int64(number))
            default: sqlite3_bind_null(statement, index)
            }
        }
        return statement
    }

    private func run(_ sql: String, _ values: [Any?]) throws {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_DONE else { throw error() }
    }

    private func select(_ sql: String, _ values: [Any?]) throws -> [Memory] {
        let statement = try prepare(sql, values)
        defer { sqlite3_finalize(statement) }
        func text(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        func list(_ column: Int32) -> [String] {
            (text(column) ?? "").split(separator: "\n").map(String.init)
        }
        var rows: [Memory] = []
        while true {
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw error() }
            guard let id = text(0).flatMap(UUID.init(uuidString:)), let kind = text(1).flatMap(Memory.Kind.init(rawValue:)) else { continue }
            rows.append(Memory(
                id: id, kind: kind, title: text(2) ?? "", text: text(3) ?? "",
                occurredAt: Date(timeIntervalSince1970: sqlite3_column_double(statement, 4)),
                sourceID: text(5), people: list(6), tags: list(7)
            ))
        }
        return rows
    }
}
