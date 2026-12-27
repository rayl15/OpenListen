import BeePipeline
import SwiftData
import SwiftUI

/// The to-do tab. New items arrive as suggestions to check, each with the words it came from and the
/// audio a tap away; accepted ones form the list (and go to Reminders, if that's on); things other people
/// promised you sit under Waiting on.
struct TodosView: View {
    @State private var reviewing = ProcessInfo.processInfo.environment["OL_REVIEW"] != nil
    @State private var adding = false

    var body: some View {
        NavigationStack {
            TodoLists()
                .navigationTitle("To-dos")
                .navigationSubtitle(Date.now.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)))
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { reviewing = true } label: { Image(systemName: "calendar.badge.checkmark") }
                            .accessibilityLabel("Weekly Review")
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { adding = true } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                Text("Add")
                            }
                            .fontWeight(.semibold)
                        }
                            .buttonStyle(.borderedProminent)
                            .tint(.honey)
                            .foregroundStyle(.black)
                    }
                }
                .sheet(isPresented: $reviewing) { WeeklyReviewView() }
                .sheet(isPresented: $adding) { TodoEditor(todo: nil) }
                .navigationDestination(for: Conversation.self) { ConversationDetailView(conversation: $0) }
        }
    }
}

private struct TodoLists: View {
    enum Page: String, CaseIterable, Identifiable {
        case inbox = "Check", list = "To do", waiting = "Waiting on", done = "Done"
        var id: String { rawValue }
    }

    @Environment(BeeStore.self) private var store
    @Query(sort: \TodoItem.created, order: .reverse) private var todos: [TodoItem]
    @State private var page: Page = .list
    @State private var chosePage = false
    @State private var playback = Playback()

    var body: some View {
        let inbox = todos.filter { $0.state == .inbox }
            .sorted { ($0.firm ? 0 : 1, -$0.created.timeIntervalSince1970) < ($1.firm ? 0 : 1, -$1.created.timeIntervalSince1970) }
        let mine = todos.filter { $0.state == .accepted && !$0.isWaitingOn }
        let waiting = todos.filter { $0.state == .accepted && $0.isWaitingOn }
        let done = todos.filter { $0.state == .done }
        List {
            Section {
                ChipBar(options: Page.allCases.map { ($0, $0.rawValue, $0 == .inbox ? inbox.count : nil) }, selection: $page)
                    .bareRow()
            }
            switch page {
            case .inbox: inboxPage(inbox)
            case .list: listPage(mine)
            case .waiting: plainPage(waiting, empty: ("Nobody Owes You Anything", "When someone says they'll do something for you, it shows up here once you accept it."))
            case .done: plainPage(done, empty: ("Nothing Done Yet", "Finished to-dos collect here."))
            }
            if let error = playback.error {
                Text(error).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .cardList()
        .listSectionSpacing(.compact)
        .environment(playback)
        .onAppear {
            // Open on the inbox when there's something to check.
            if !chosePage, !inbox.isEmpty { page = .inbox }
            chosePage = true
        }
        .onDisappear { playback.stop() }
    }

    @ViewBuilder private func inboxPage(_ inbox: [TodoItem]) -> some View {
        let looksDone = todos.filter { $0.state == .accepted && $0.looksDoneQuote != nil }
        if !looksDone.isEmpty {
            Section("Looks done") { ForEach(looksDone) { TodoRow(todo: $0) } }
        }
        if inbox.isEmpty && looksDone.isEmpty {
            empty("All Checked", "Promises and requests from your conversations arrive here first. Accept the real ones; dismiss the rest.")
        } else if !inbox.isEmpty {
            Section {
                ForEach(inbox) { SuggestionRow(todo: $0) }
            } footer: {
                Text("Found in your conversations. Accepted ones go on your list\(store.reminders.enabled ? " and into Reminders" : ""). “Maybe” means the words and the model disagreed.")
            }
        }
    }

    @ViewBuilder private func listPage(_ mine: [TodoItem]) -> some View {
        if mine.isEmpty {
            empty("Nothing to Do", "Things you accept from your conversations show up here, with the words they came from.")
        } else {
            let calendar = Calendar.current
            let overdue = mine.filter(\.isOverdue)
            let today = mine.filter { !$0.isOverdue && ($0.dueDate.map(calendar.isDateInToday) ?? false) }
            let later = mine.filter { !$0.isOverdue && $0.dueDate.map { !calendar.isDateInToday($0) } ?? false }
                .sorted { $0.dueDate! < $1.dueDate! }
            let undated = mine.filter { $0.dueDate == nil }
            group("Overdue", overdue)
            group("Today", today)
            group("Coming up", later)
            group("No date", undated)
        }
    }

    @ViewBuilder private func group(_ title: String, _ items: [TodoItem]) -> some View {
        if !items.isEmpty {
            Section(title) { ForEach(items) { TodoRow(todo: $0) } }
        }
    }

    @ViewBuilder private func plainPage(_ items: [TodoItem], empty: (String, String)) -> some View {
        if items.isEmpty {
            self.empty(empty.0, empty.1)
        } else {
            Section { ForEach(items) { TodoRow(todo: $0) } }
        }
    }

    private func empty(_ title: String, _ text: String) -> some View {
        ContentUnavailableView(title, systemImage: "checklist", description: Text(text))
            .listRowBackground(Color.clear)
    }
}

/// A suggestion: accept it, or dismiss it with a reason (the reasons are how the extractor gets better).
struct SuggestionRow: View {
    @Environment(BeeStore.self) private var store
    var todo: TodoItem

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TodoDetails(todo: todo)
            HStack(spacing: 10) {
                Button {
                    withAnimation { store.accept(todo) }
                } label: {
                    Text(todo.isWaitingOn ? "Track" : "Add")
                        .fontWeight(.semibold)
                }
                .buttonStyle(.borderedProminent)
                Menu {
                    ForEach(TodoItem.DismissReason.allCases) { reason in
                        Button(reason.title) { withAnimation { store.dismiss(todo, because: reason) } }
                    }
                } label: {
                    Text("Dismiss")
                }
                .buttonStyle(.bordered)
                Spacer()
            }
            .controlSize(.small)
            .tint(.honey)
        }
        .padding(.vertical, 2)
    }
}

/// An accepted, waiting-on or done to-do.
struct TodoRow: View {
    @Environment(BeeStore.self) private var store
    var todo: TodoItem
    @State private var editing = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if todo.state == .inbox {
                Image(systemName: "tray").foregroundStyle(.secondary)
            } else {
                Button {
                    withAnimation { store.setDone(todo, todo.state != .done) }
                } label: {
                    Image(systemName: todo.state == .done ? "checkmark.circle.fill" : "circle")
                        .font(.title2.weight(.light))
                        .foregroundStyle(todo.state == .done ? Color.honey : Color.secondary.opacity(0.6))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(todo.state == .done ? "Mark as not done" : "Mark as done")
            }
            VStack(alignment: .leading, spacing: 8) {
                TodoDetails(todo: todo)
                if todo.state == .accepted, let quote = todo.looksDoneQuote {
                    LooksDone(todo: todo, quote: quote)
                }
                PromiseDraftButton(todo: todo)
            }
        }
        .swipeActions {
            if todo.state != .inbox {
                Button("Back to Check", systemImage: "tray") { store.reopen(todo) }
                Button("Edit", systemImage: "pencil") { editing = true }.tint(.blue)
            }
        }
        .sheet(isPresented: $editing) { TodoEditor(todo: todo) }
    }
}

/// "Looks done?": a later conversation sounded like it. You decide.
private struct LooksDone: View {
    @Environment(BeeStore.self) private var store
    var todo: TodoItem
    var quote: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Looks done?").font(.caption.weight(.semibold))
            Text("\u{201C}\(quote)\u{201D}\(todo.looksDoneTime.map { ", " + $0.formatted(.relative(presentation: .named)) } ?? "")")
                .font(.system(.caption, design: .serif))
                .italic()
                .foregroundStyle(.secondary)
            HStack {
                Button("Mark Done") { withAnimation { store.confirmDone(todo, true) } }
                    .buttonStyle(.borderedProminent)
                Button("Not Yet") { withAnimation { store.confirmDone(todo, false) } }
                    .buttonStyle(.bordered)
            }
            .controlSize(.small)
            .tint(.honey)
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.honey.opacity(0.08)))
    }
}

/// Task, who and when, the quote (tap to hear it), and the conversation.
private struct TodoDetails: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(Playback.self) private var playback: Playback?
    var todo: TodoItem

    /// Capitalized, and in the second person even for items written before the model was told to.
    private var title: String {
        let task = todo.task.replacingOccurrences(of: "the user's", with: "your", options: .caseInsensitive)
        return task.prefix(1).uppercased() + task.dropFirst()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.headline)
                .strikethrough(todo.state == .done)
                .foregroundStyle(todo.state == .done ? .secondary : .primary)
            HStack(spacing: 8) {
                Text(todo.origin)
                if let due = todo.dueText {
                    Text("\(Image(systemName: "calendar")) \(due)")
                        .foregroundStyle(todo.isOverdue ? Color.red : Color.secondary)
                }
                if todo.mentions > 1 {
                    Text("Mentioned \(todo.mentions)×")
                }
                if !todo.firm, todo.state == .inbox {
                    Text("Maybe")
                        .padding(.horizontal, 6)
                        .background(Capsule().fill(Color.secondary.opacity(0.15)))
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if !todo.quote.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if todo.quoteTime != nil, playback != nil {
                        Image(systemName: playback?.playing == todo.quoteTime && todo.quoteTime != nil ? "speaker.wave.2.fill" : "play.circle")
                            .font(.caption)
                            .foregroundStyle(Color.honey)
                    }
                    Text("\u{201C}\(todo.quote)\u{201D}")
                        .font(.system(.footnote, design: .serif))
                        .italic()
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    guard let time = todo.quoteTime, let playback else { return }
                    if playback.playing == time { playback.stop() } else { playback.play(from: time, context: context) }
                }
                .accessibilityAddTraits(todo.quoteTime != nil ? .isButton : [])
                .accessibilityHint(todo.quoteTime != nil ? "Plays the moment it was said" : "")
            }
            if let conversation = todo.conversation {
                NavigationLink(value: conversation) {
                    let icon = conversation.icon(assistant: store.assistant.name)
                    HStack(spacing: 6) {
                        Image(systemName: icon.symbol).foregroundStyle(icon.tint)
                        Text(conversation.displayTitle).foregroundStyle(.primary)
                    }
                    .font(.footnote)
                }
                .padding(.top, 2)
            }
        }
    }
}

struct TodoEditor: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// nil: a new to-do of your own.
    var todo: TodoItem?
    @State private var task = ""
    @State private var hasDate = false
    @State private var date = Date.now
    @State private var hasTime = false

    var body: some View {
        NavigationStack {
            Form {
                TextField("Task", text: $task, axis: .vertical)
                Toggle("Due", isOn: $hasDate)
                if hasDate {
                    Toggle("At a time", isOn: $hasTime)
                    DatePicker("When", selection: $date, displayedComponents: hasTime ? [.date, .hourAndMinute] : [.date])
                }
                if let quote = todo?.quote, !quote.isEmpty {
                    Section("Said") { Text("\u{201C}\(quote)\u{201D}").italic() }
                }
            }
            .navigationTitle(todo == nil ? "New To-do" : "Edit To-do")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let text = task.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let todo {
                            store.edit(todo, task: text, due: hasDate ? date : nil, hasTime: hasTime)
                        } else {
                            store.add(text, due: hasDate ? date : nil, hasTime: hasTime)
                        }
                        dismiss()
                    }
                    .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                guard let todo else { return }
                task = todo.task
                hasDate = todo.dueDate != nil
                date = todo.dueDate ?? .now
                hasTime = todo.dueHasTime
            }
        }
    }
}
