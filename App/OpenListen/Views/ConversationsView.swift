import BeePipeline
import SwiftData
import SwiftUI

/// Conversations by day, each with the day's digest, and search across everything said.
struct ConversationsView: View {
    @Environment(BeeStore.self) private var store
    /// Debug builds can start with a question asked (`OL_ASK`), for simulator screenshots.
    @State private var search = ProcessInfo.processInfo.environment["OL_ASK"] ?? ""
    /// Debug builds can start on a filter (`OL_FILTER`), for simulator screenshots.
    @State private var filter = ConversationFilter(rawValue: ProcessInfo.processInfo.environment["OL_FILTER"] ?? "") ?? .all

    var body: some View {
        NavigationStack {
            ConversationList(search: search, filter: $filter)
                .task {
                    if ProcessInfo.processInfo.environment["OL_ASK"] != nil { await store.recall.ask(search) }
                }
                .navigationTitle("Conversations")
                .searchable(text: $search, prompt: "Ask or search what was said")
                .onSubmit(of: .search) { Task { await store.recall.ask(search) } }
                .task(id: search) {
                    // Moments as you type, after a pause.
                    try? await Task.sleep(for: .milliseconds(300))
                    guard !Task.isCancelled else { return }
                    await store.recall.search(search)
                }
                .navigationDestination(for: Conversation.self) { ConversationDetailView(conversation: $0) }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink { PeopleView() } label: { Image(systemName: "person.2") }
                            .accessibilityLabel("People")
                    }
                }
        }
    }
}

/// What's waiting to be processed, and a button to do it now.
struct ProcessingCard: View {
    @Environment(BeeStore.self) private var store
    @State private var backlog = Processor.Backlog()

    var body: some View {
        let processor = store.processor
        VStack(alignment: .leading, spacing: 10) {
            if let progress = processor.progress {
                HStack {
                    Text(progress.step).font(.headline)
                    Spacer()
                    Text("\(min(progress.done + 1, progress.total)) of \(progress.total)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress.fraction)
                Button("Stop", role: .cancel) { processor.cancel() }
                    .font(.subheadline)
            } else if let downloading = processor.downloading {
                Text("Downloading Parakeet").font(.headline)
                ProgressView(value: downloading)
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text(backlog.isEmpty ? "All caught up" : waiting).font(.headline)
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !backlog.isEmpty {
                    Button("Process Now") { store.processNow() }
                        .buttonStyle(.glassProminent)
                        .tint(.honey)
                }
            }
            if let error = processor.lastError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.footnote)
                    .foregroundStyle(.orange)
            }
            if let reason = NoteTaker.availability.explanation {
                Label(reason, systemImage: "apple.intelligence")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .task(id: processor.isRunning) { backlog = processor.backlog }
        .task {
            // The backlog grows as segments close.
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                backlog = processor.backlog
            }
        }
    }

    private var waiting: String {
        var parts: [String] = []
        if backlog.segments > 0 { parts.append("\(backlog.segments) recording\(backlog.segments == 1 ? "" : "s")") }
        if backlog.conversations > 0 { parts.append("\(backlog.conversations) conversation\(backlog.conversations == 1 ? "" : "s")") }
        if backlog.notes > 0 && backlog.conversations == 0 { parts.append("\(backlog.notes) to summarize") }
        return parts.joined(separator: ", ") + " to process"
    }

    private var subtitle: String {
        if backlog.isEmpty, let finished = store.processor.lastFinished {
            let when = "Processed \(finished.formatted(.relative(presentation: .named)))"
            return store.processor.lastOutcome.map { "\(when): \($0)." } ?? "\(when)."
        }
        return "Or wait: OpenListen processes overnight while your iPhone charges."
    }
}

enum ConversationFilter: String, CaseIterable {
    case all = "All", todos = "To-dos", people = "With people", commands = "Commands", media = "TV & media"

    func matches(_ conversation: Conversation, assistant: String) -> Bool {
        switch self {
        case .all: true
        case .todos: conversation.todos.contains { $0.state != .dismissed }
        case .people: conversation.speakers.contains { !$0.isMe }
        case .commands: conversation.isCommand(assistant: assistant)
        case .media: conversation.soundsLikeMedia
        }
    }
}

extension Conversation {
    /// Said to the assistant ("OK Vision, …").
    func isCommand(assistant: String) -> Bool {
        let name = assistant.lowercased()
        guard !name.isEmpty else { return false }
        let text = ([title, summary].compactMap { $0 } + topics).joined(separator: " ").lowercased()
        return text.contains(name) || sortedLines.prefix(2).contains { $0.text.lowercased().contains(name) }
    }

    /// The icon on its card: what kind of conversation it was.
    func icon(assistant: String) -> (symbol: String, tint: Color) {
        if soundsLikeMedia { return ("tv", .gray) }
        if stage == .failed { return ("exclamationmark.triangle", .orange) }
        let text = ([title, summary].compactMap { $0 } + topics).joined(separator: " ").lowercased()
        if text.contains("email") || text.contains("mail") { return ("envelope", .orange) }
        if isCommand(assistant: assistant) { return ("sparkles", .purple) }
        if speakers.filter({ !$0.isMe }).count > 1 { return ("person.3", .blue) }
        if speakers.contains(where: { !$0.isMe }) { return ("person.2", .teal) }
        return ("text.bubble", .honey)
    }
}

private struct ConversationList: View {
    @Environment(BeeStore.self) private var store
    @Query(sort: \Conversation.start, order: .reverse) private var conversations: [Conversation]
    @Query(sort: \DayNote.day, order: .reverse) private var days: [DayNote]
    var search: String
    @Binding var filter: ConversationFilter

    var body: some View {
        List {
            if search.isEmpty {
                Section {
                    ChipBar(options: ConversationFilter.allCases.map { ($0, $0.rawValue, nil) }, selection: $filter)
                        .bareRow()
                }
                if filter == .all { Section { ProcessingCard() } }
            } else {
                RecallSection()
            }
            let shown = filtered
            if shown.isEmpty {
                ContentUnavailableView {
                    Label(search.isEmpty ? "No Conversations Yet" : "No Matches", systemImage: search.isEmpty ? "text.bubble" : "magnifyingglass")
                } description: {
                    Text(search.isEmpty
                        ? "Press your Bee's button to record. What you say shows up here once it's processed."
                        : "Nothing said matches \u{201C}\(search)\u{201D}.")
                }
                .listRowBackground(Color.clear)
            }
            ForEach(grouped(shown), id: \.day) { group in
                Section {
                    if search.isEmpty, filter == .all, let note = days.first(where: { $0.day == group.day }) {
                        DigestCard(note: note)
                    }
                    ForEach(group.items) { conversation in
                        NavigationLink(value: conversation) { ConversationRow(conversation: conversation) }
                    }
                    .onDelete { offsets in
                        for index in offsets { store.forget(group.items[index], withAudio: true) }
                    }
                } header: {
                    Text(dayTitle(group.day))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(nil)
                }
            }
        }
        .cardList()
        .listSectionSpacing(.compact)
    }

    private var filtered: [Conversation] {
        let needle = search.trimmingCharacters(in: .whitespaces)
        guard !needle.isEmpty else { return conversations.filter { filter.matches($0, assistant: store.assistant.name) } }
        return conversations.filter { c in
            [c.title, c.summary].compactMap { $0 }.contains { $0.localizedStandardContains(needle) }
                || c.topics.contains { $0.localizedStandardContains(needle) }
                || c.lines.contains { $0.text.localizedStandardContains(needle) }
        }
    }

    private func grouped(_ items: [Conversation]) -> [(day: Date, items: [Conversation])] {
        let calendar = Calendar.current
        return Dictionary(grouping: items) { calendar.startOfDay(for: $0.start) }
            .map { ($0.key, $0.value.sorted { $0.start > $1.start }) }
            .sorted { $0.day > $1.day }
    }

    private func dayTitle(_ day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        return day.formatted(.dateTime.weekday(.wide).month().day())
    }
}

private struct DigestCard: View {
    var note: DayNote

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: "sun.horizon.fill", tint: .honey)
            VStack(alignment: .leading, spacing: 6) {
                Text("Digest").font(.caption.weight(.semibold)).foregroundStyle(Color.honey)
                Text(note.headline).font(.headline)
                ForEach(note.commitments.prefix(3), id: \.self) { commitment in
                    Label(commitment, systemImage: "circle")
                        .font(.subheadline)
                        .lineLimit(1)
                        .foregroundStyle(.secondary)
                }
                if note.commitments.count > 3 {
                    Text("\(note.commitments.count - 3) more in To-dos").font(.caption).foregroundStyle(.secondary)
                }
                if !note.highlights.isEmpty {
                    Text(note.highlights.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
        }
        .padding(.vertical, 6)
    }
}

struct ConversationRow: View {
    @Environment(BeeStore.self) private var store
    var conversation: Conversation

    var body: some View {
        let icon = conversation.icon(assistant: store.assistant.name)
        HStack(alignment: .top, spacing: 14) {
            IconTile(symbol: icon.symbol, tint: icon.tint)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(conversation.displayTitle)
                        .font(.headline)
                        .foregroundStyle(conversation.stage == .pending ? .secondary : .primary)
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Text(conversation.start, format: .dateTime.hour().minute())
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                if let summary = conversation.summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                HStack(spacing: 14) {
                    Label(Format.duration(conversation.speechSeconds), systemImage: "waveform")
                        .accessibilityLabel("\(Format.duration(conversation.speechSeconds)) of speech")
                    if !conversation.speakers.isEmpty {
                        Label("\(conversation.speakers.count)", systemImage: "person")
                            .accessibilityLabel("\(conversation.speakers.count) speakers")
                    }
                    let todos = conversation.todos.filter { $0.state != .dismissed }.count
                    if todos > 0 {
                        Label("\(todos)", systemImage: "list.bullet.circle")
                            .accessibilityLabel("\(todos) to-dos")
                    }
                    if conversation.soundsLikeMedia {
                        Label("Media", systemImage: "tv")
                    }
                    if conversation.stage == .failed {
                        Label("Failed", systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
                .padding(.top, 3)
            }
        }
        .padding(.vertical, 6)
        .opacity(conversation.soundsLikeMedia ? 0.6 : 1)
    }
}


/// Answers and moments for what's typed in search: return asks for an answer with citations; each
/// moment plays from where it was said.
private struct RecallSection: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.modelContext) private var context
    @State private var playback = Playback()

    var body: some View {
        if let result = store.recall.result {
            if result.answering || result.answer != nil || result.error != nil {
                Section("Answer") {
                    if result.answering {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Looking through your conversations…").foregroundStyle(.secondary)
                        }
                    } else if let error = result.error {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    } else if let answer = result.answer {
                        Text(answer.text)
                        ForEach(answer.citations) { moment in momentRow(moment, compact: true) }
                    }
                }
            }
            Section {
                if result.hits.isEmpty {
                    Text("Nothing said matches.").foregroundStyle(.secondary)
                }
                ForEach(result.hits.prefix(6), id: \.moment.id) { hit in momentRow(hit.moment, compact: false) }
                if let error = playback.error {
                    Text(error).font(.footnote).foregroundStyle(.secondary)
                }
            } header: {
                Text("Moments")
            } footer: {
                if result.answer == nil && !result.answering {
                    Text("Press return to ask: the answer cites what was said, from your conversations only.")
                }
            }
        }
    }

    private func momentRow(_ moment: Moment, compact: Bool) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if playback.playing == moment.start { playback.stop() } else { playback.play(from: moment.start, context: context) }
            } label: {
                Image(systemName: playback.playing == moment.start ? "speaker.wave.2.fill" : "play.circle")
                    .font(.title3)
                    .foregroundStyle(Color.honey)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play")
            VStack(alignment: .leading, spacing: 3) {
                Text("\(moment.speaker) · \(moment.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute()))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\u{201C}\(moment.text)\u{201D}")
                    .font(.system(compact ? .footnote : .subheadline, design: .serif))
                    .italic()
                    .lineLimit(compact ? 2 : 4)
                if let conversation = store.recall.conversation(for: moment) {
                    NavigationLink(value: conversation) {
                        Text(conversation.displayTitle).font(.caption.weight(.medium))
                    }
                }
            }
        }
    }
}
