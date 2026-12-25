import BeePipeline
import Foundation
import SwiftData

/// Everything as a folder of linked Markdown notes: one per conversation, person and day, plus the
/// to-dos. Opens as an Obsidian vault (its graph view shows who you talk to about what) and stays
/// readable by anything, forever: your memory isn't locked in this app.
enum VaultExport {
    @MainActor static func make(from context: ModelContext) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("OpenListen Vault", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        for folder in ["Conversations", "People", "Days"] {
            try FileManager.default.createDirectory(at: root.appendingPathComponent(folder), withIntermediateDirectories: true)
        }
        let summarized = Conversation.Stage.summarized.rawValue
        let conversations = (try? context.fetch(FetchDescriptor<Conversation>(predicate: #Predicate { $0.stageRaw == summarized },
                                                                               sortBy: [SortDescriptor(\.start)]))) ?? []
        let todos = (try? context.fetch(FetchDescriptor<TodoItem>(sortBy: [SortDescriptor(\.created)]))) ?? []
        let days = (try? context.fetch(FetchDescriptor<DayNote>())) ?? []
        func day(_ date: Date) -> String { local("yyyy-MM-dd", date) }

        var noteNames: [UUID: String] = [:]
        var used = Set<String>()
        for conversation in conversations {
            var name = safe("\(day(conversation.start)) \(local("HHmm", conversation.start)) \(conversation.displayTitle)")
            while used.contains(name) { name += " (2)" }
            used.insert(name)
            noteNames[conversation.id] = name
        }

        // Conversations.
        for conversation in conversations {
            guard let name = noteNames[conversation.id] else { continue }
            let names = conversation.speakerNames
            let people = Set(conversation.speakers.filter { !$0.isMe }.compactMap(\.name)).sorted()
            var text = "---\ndate: \(conversation.start.ISO8601Format())\ntype: conversation\n"
            if !people.isEmpty { text += "people: [\(people.map { "\"\($0)\"" }.joined(separator: ", "))]\n" }
            if !conversation.topics.isEmpty { text += "tags: [\(conversation.topics.map { tag($0) }.joined(separator: ", "))]\n" }
            if conversation.soundsLikeMedia { text += "media: true\n" }
            text += "---\n\n# \(conversation.displayTitle)\n\n"
            text += "[[\(day(conversation.start))]] · \(conversation.start.formatted(date: .omitted, time: .shortened))"
            if !people.isEmpty { text += " · with " + people.map { "[[\($0)]]" }.joined(separator: ", ") }
            text += "\n\n"
            if let summary = conversation.summary { text += "\(summary)\n\n" }
            let items = conversation.todos.filter { $0.state != .dismissed }
            if !items.isEmpty {
                text += "## To-dos\n\n" + items.map { checkbox($0, link: false) }.joined(separator: "\n") + "\n\n"
            }
            text += "## Transcript\n\n"
            for line in conversation.sortedLines {
                let speaker = names[line.speaker] ?? line.speaker
                let who = speaker == "Me" || speaker.hasPrefix("Speaker ") ? speaker : "[[\(speaker)]]"
                text += "**\(who)** (\(line.start.formatted(date: .omitted, time: .shortened))): \(line.text)\n\n"
            }
            try text.write(to: root.appendingPathComponent("Conversations/\(name).md"), atomically: true, encoding: .utf8)
        }

        // People.
        for person in Person.everyone(in: conversations) {
            var text = "---\ntype: person\n---\n\n# \(person.name)\n\n"
            if let last = person.lastTalked { text += "Last talked \(last.formatted(date: .abbreviated, time: .omitted)).\n\n" }
            if !person.topics.isEmpty { text += "Often about: \(person.topics.joined(separator: ", ")).\n\n" }
            if !person.youOwe.isEmpty { text += "## You owe \(person.name)\n\n" + person.youOwe.map { checkbox($0, link: true, names: noteNames) }.joined(separator: "\n") + "\n\n" }
            if !person.theyOwe.isEmpty { text += "## \(person.name) owes you\n\n" + person.theyOwe.map { checkbox($0, link: true, names: noteNames) }.joined(separator: "\n") + "\n\n" }
            text += "## Conversations\n\n"
            text += person.conversations.compactMap { noteNames[$0.id].map { "- [[\($0)]]" } }.joined(separator: "\n") + "\n"
            try text.write(to: root.appendingPathComponent("People/\(safe(person.name)).md"), atomically: true, encoding: .utf8)
        }

        // Days.
        let byDay = Dictionary(grouping: conversations) { Calendar.current.startOfDay(for: $0.start) }
        for (date, list) in byDay {
            var text = "---\ntype: day\n---\n\n# \(date.formatted(date: .complete, time: .omitted))\n\n"
            if let note = days.first(where: { $0.day == date }) {
                text += "\(note.headline)\n\n"
                if !note.commitments.isEmpty { text += "## Commitments\n\n" + note.commitments.map { "- \($0)" }.joined(separator: "\n") + "\n\n" }
                if !note.highlights.isEmpty { text += "## Highlights\n\n" + note.highlights.map { "- \($0)" }.joined(separator: "\n") + "\n\n" }
            }
            text += "## Conversations\n\n" + list.compactMap { noteNames[$0.id].map { "- [[\($0)]]" } }.joined(separator: "\n") + "\n"
            try text.write(to: root.appendingPathComponent("Days/\(day(date)).md"), atomically: true, encoding: .utf8)
        }

        // To-dos.
        var text = "# To-dos\n\n"
        let groups: [(String, [TodoItem])] = [
            ("To do", todos.filter { $0.state == .accepted && !$0.isWaitingOn }),
            ("Waiting on", todos.filter { $0.state == .accepted && $0.isWaitingOn }),
            ("To check", todos.filter { $0.state == .inbox }),
            ("Done", todos.filter { $0.state == .done }),
        ]
        for (title, items) in groups where !items.isEmpty {
            text += "## \(title)\n\n" + items.map { checkbox($0, link: true, names: noteNames) }.joined(separator: "\n") + "\n\n"
        }
        try text.write(to: root.appendingPathComponent("To-dos.md"), atomically: true, encoding: .utf8)

        return try zip(root)
    }

    private static func checkbox(_ todo: TodoItem, link: Bool, names: [UUID: String] = [:]) -> String {
        var line = "- [\(todo.state == .done ? "x" : " ")] \(todo.task)"
        if let due = todo.dueDate { line += " 📅 \(local("yyyy-MM-dd", due))" }
        if todo.isWaitingOn, !todo.speaker.isEmpty { line += " (waiting on [[\(todo.speaker)]])" }
        if link, let conversation = todo.conversation, let name = names[conversation.id] { line += " — [[\(name)]]" }
        if !todo.quote.isEmpty { line += "\n  > \(todo.quote)" }
        return line
    }

    /// In the phone's time zone: a Thursday deadline stays Thursday.
    private static func local(_ format: String, _ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = format
        return formatter.string(from: date)
    }

    private static func tag(_ topic: String) -> String {
        topic.lowercased().replacingOccurrences(of: #"[^\p{L}\p{N}]+"#, with: "-", options: .regularExpression)
    }

    /// File names Obsidian and every file system accept.
    private static func safe(_ name: String) -> String {
        let cleaned = name.replacingOccurrences(of: #"[\\/:*?"<>|#^\[\]]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(cleaned.prefix(120))
    }

    /// The folder as one .zip, for sharing to Files or another app.
    private static func zip(_ folder: URL) throws -> URL {
        var result: Result<URL, Error> = .failure(CocoaError(.fileWriteUnknown))
        var coordinatorError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinatorError) { zipped in
            let destination = FileManager.default.temporaryDirectory.appendingPathComponent("OpenListen Vault.zip")
            try? FileManager.default.removeItem(at: destination)
            result = Result { try FileManager.default.copyItem(at: zipped, to: destination); return destination }
        }
        if let coordinatorError { throw coordinatorError }
        return try result.get()
    }
}
