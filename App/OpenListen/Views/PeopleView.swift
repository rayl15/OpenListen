import BeePipeline
import SwiftData
import SwiftUI

/// Someone you talk to, put together from conversations where they were a named speaker. Nothing is
/// stored about them beyond what the conversations already hold, and no voiceprint is needed: names come
/// from the speakers you named.
struct Person: Hashable, Identifiable {
    var name: String
    var conversations: [Conversation]
    var id: String { name.lowercased() }

    var lastTalked: Date? { conversations.map(\.start).max() }

    /// To-dos you owe them: their requests you accepted, and your promises made while talking with them.
    var youOwe: [TodoItem] {
        conversations.flatMap(\.todos).filter { todo in
            todo.state == .accepted && !todo.isWaitingOn && (todo.speaker == name || todo.kind == .myPromise)
        }
    }

    /// What they said they'd do for you.
    var theyOwe: [TodoItem] {
        conversations.flatMap(\.todos).filter { $0.state == .accepted && $0.isWaitingOn && $0.speaker == name }
    }

    var suggestions: Int {
        conversations.flatMap(\.todos).filter { $0.state == .inbox }.count
    }

    var topics: [String] {
        let counts = Dictionary(conversations.flatMap(\.topics).map { ($0.capitalized, 1) }, uniquingKeysWith: +)
        return counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(6).map(\.key)
    }

    /// The last few things they said, newest first.
    var recentLines: [TranscriptLine] {
        let lines = conversations.sorted { $0.start > $1.start }.prefix(5).flatMap { conversation in
            let label = conversation.speakers.first { $0.displayName == name }?.label
            return conversation.sortedLines.filter { $0.speaker == label && $0.text.split(separator: " ").count >= 5 }.suffix(2)
        }
        return Array(lines.prefix(4))
    }

    /// Everyone named in your conversations, most recent first.
    static func everyone(in conversations: [Conversation]) -> [Person] {
        var byName: [String: (name: String, conversations: [Conversation])] = [:]
        for conversation in conversations where !conversation.soundsLikeMedia {
            for speaker in conversation.speakers where !speaker.isMe {
                guard let name = speaker.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty,
                      name.range(of: #"^Speaker \d+$"#, options: .regularExpression) == nil else { continue }
                byName[name.lowercased(), default: (name, [])].conversations.append(conversation)
            }
        }
        return byName.values.map { Person(name: $0.name, conversations: $0.conversations.sorted { $0.start > $1.start }) }
            .sorted { ($0.lastTalked ?? .distantPast) > ($1.lastTalked ?? .distantPast) }
    }
}

struct PeopleView: View {
    @Query(sort: \Conversation.start, order: .reverse) private var conversations: [Conversation]

    var body: some View {
        let people = Person.everyone(in: conversations)
        List {
            if people.isEmpty {
                ContentUnavailableView(
                    "No One Named Yet",
                    systemImage: "person.2",
                    description: Text("Name a speaker in a conversation's transcript and they get a page here: what you talked about, and what each of you promised.")
                )
                .listRowBackground(Color.clear)
            }
            ForEach(people) { person in
                NavigationLink {
                    PersonView(name: person.name)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(person.name).font(.headline)
                        HStack(spacing: 10) {
                            if let last = person.lastTalked {
                                Text(last.formatted(.relative(presentation: .named)))
                            }
                            Text("\(person.conversations.count) conversation\(person.conversations.count == 1 ? "" : "s")")
                            let open = person.youOwe.count + person.theyOwe.count
                            if open > 0 { Text("\(open) open") .foregroundStyle(Color.honey) }
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .warmBackground()
        .navigationTitle("People")
    }
}

struct PersonView: View {
    var name: String
    @Query(sort: \Conversation.start, order: .reverse) private var conversations: [Conversation]
    @State private var playback = Playback()

    var body: some View {
        let person = Person.everyone(in: conversations).first { $0.name.lowercased() == name.lowercased() }
        List {
            if let person {
                Section {
                    if let last = person.lastTalked {
                        LabeledContent("Last talked", value: last.formatted(.relative(presentation: .named)))
                    }
                    LabeledContent("Conversations", value: "\(person.conversations.count)")
                    if !person.topics.isEmpty {
                        LabeledContent("Often about", value: person.topics.joined(separator: ", "))
                    }
                }
                if !person.youOwe.isEmpty {
                    Section("You owe \(person.name)") { ForEach(person.youOwe) { TodoRow(todo: $0) } }
                }
                if !person.theyOwe.isEmpty {
                    Section("\(person.name) owes you") { ForEach(person.theyOwe) { TodoRow(todo: $0) } }
                }
                if person.suggestions > 0 {
                    Section {
                        Text("\(person.suggestions) suggestion\(person.suggestions == 1 ? "" : "s") from your conversations with \(person.name) to check in To-dos.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if !person.recentLines.isEmpty {
                    Section("Recently said") {
                        ForEach(person.recentLines) { line in
                            Text("\u{201C}\(line.text)\u{201D}")
                                .font(.system(.footnote, design: .serif))
                                .italic()
                        }
                    }
                }
                Section("Conversations") {
                    ForEach(person.conversations) { conversation in
                        NavigationLink(value: conversation) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(conversation.displayTitle)
                                Text(conversation.start.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .environment(playback)
        .warmBackground()
        .navigationTitle(name)
    }
}

