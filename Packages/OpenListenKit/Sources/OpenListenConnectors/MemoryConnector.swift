import Foundation
import OpenListenAgent
import OpenListenAI
import OpenListenMemory

/// The second brain as tools: "what did Sam say about the offsite?", "remember that the gate code is 4412".
public struct MemoryConnector: Connector {
    public var store: MemoryStore
    public var id: String { "memory" }
    public var displayName: String { "Memory" }
    public var summary: String { "Your conversations, facts and notes. Stays on this iPhone." }

    public init(store: MemoryStore) {
        self.store = store
    }

    public func tools() async throws -> [any AgentTool] {
        let store = store
        let search = ClosureTool(
            ToolSpec(
                name: "search_memory",
                description: "Search what the user's microphone heard and what they saved: conversation notes, facts, to-dos, notes. Use for any question about the user's past, people or plans.",
                parameters: Schema.object([
                    "query": Schema.string("Keywords to look for, e.g. \"Sam offsite budget\""),
                    "kind": Schema.string("Only this kind of memory", enum: Memory.Kind.allCases.map(\.rawValue)),
                    "days": Schema.integer("Only the last N days"),
                ], required: ["query"])
            )
        ) { arguments in
            let kinds = arguments["kind"]?.string.flatMap(Memory.Kind.init(rawValue:)).map { Set([$0]) }
            let since = arguments["days"]?.int.map { Date.now.addingTimeInterval(-Double($0) * 86_400) }
            let found = try await store.search(arguments["query"]?.string ?? "", kinds: kinds, since: since, limit: 8)
            return found.isEmpty ? "Nothing found." : Self.format(found)
        }
        let remember = ClosureTool(
            ToolSpec(
                name: "remember",
                description: "Save a note or fact to the user's memory when they ask you to remember something.",
                parameters: Schema.object([
                    "text": Schema.string("What to remember, as one clear sentence"),
                    "kind": Schema.string("fact for something true about the user or people they know, note otherwise", enum: ["fact", "note"]),
                ], required: ["text"])
            ),
            risk: .local
        ) { arguments in
            let text = try arguments.required("text")
            let kind: Memory.Kind = arguments["kind"]?.string == "fact" ? .fact : .note
            try await store.save(Memory(kind: kind, text: text, tags: ["assistant"]))
            return "Saved."
        }
        return [search, remember]
    }

    static func format(_ memories: [Memory]) -> String {
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened)
        return memories.map { memory in
            let title = memory.title.isEmpty ? "" : " \(memory.title):"
            let people = memory.people.isEmpty ? "" : " (with \(memory.people.joined(separator: ", ")))"
            return "- [\(memory.kind.rawValue), \(memory.occurredAt.formatted(style))]\(title) \(memory.text.prefix(400))\(people)"
        }.joined(separator: "\n")
    }
}
