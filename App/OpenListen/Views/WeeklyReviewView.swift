import BeePipeline
import SwiftData
import SwiftUI

/// The weekly review (David Allen's "critical success factor"): clear the inbox, look at what's late and
/// what's next, chase what you're waiting on, and see the week you had. All from what's stored; no model.
struct WeeklyReviewView: View {
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TodoItem.created, order: .reverse) private var todos: [TodoItem]
    @Query(sort: \Conversation.start, order: .reverse) private var conversations: [Conversation]
    @State private var playback = Playback()

    var body: some View {
        let calendar = Calendar.current
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: .now)!
        let nextWeek = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: .now))!
        let inbox = todos.filter { $0.state == .inbox }
        let overdue = todos.filter(\.isOverdue)
        let upcoming = todos.filter { $0.state == .accepted && !$0.isOverdue && ($0.dueDate.map { $0 < nextWeek } ?? false) }
            .sorted { $0.dueDate! < $1.dueDate! }
        let stale = todos.filter { $0.state == .accepted && $0.isWaitingOn && $0.created < calendar.date(byAdding: .day, value: -3, to: .now)! }
        let done = todos.filter { $0.state == .done && ($0.completed ?? .distantPast) >= weekAgo }
        let week = conversations.filter { $0.start >= weekAgo && !$0.soundsLikeMedia && $0.stage == .summarized }
        let people = Person.everyone(in: week).sorted { $0.conversations.count > $1.conversations.count }.prefix(3)
        let topics = Dictionary(week.flatMap(\.topics).map { ($0.capitalized, 1) }, uniquingKeysWith: +)
            .sorted { $0.value > $1.value }.prefix(6).map(\.key)

        NavigationStack {
            List {
                Section {
                    Text("\(week.count) conversation\(week.count == 1 ? "" : "s") this week\(people.isEmpty ? "" : ", most with \(people.map(\.name).joined(separator: ", "))").")
                    if !topics.isEmpty {
                        Text("About: \(topics.joined(separator: ", ")).").foregroundStyle(.secondary)
                    }
                }
                Section {
                    if inbox.isEmpty {
                        Label("Inbox clear", systemImage: "checkmark.circle").foregroundStyle(.secondary)
                    } else {
                        ForEach(inbox.prefix(10)) { SuggestionRow(todo: $0) }
                        if inbox.count > 10 { Text("+\(inbox.count - 10) more in To-dos").foregroundStyle(.secondary) }
                    }
                } header: {
                    Text("1. Clear the inbox")
                } footer: {
                    Text("Add what's real; dismiss the rest with a reason.")
                }
                Section("2. Late") {
                    if overdue.isEmpty { Text("Nothing overdue.").foregroundStyle(.secondary) }
                    ForEach(overdue) { TodoRow(todo: $0) }
                }
                Section("3. Next 7 days") {
                    if upcoming.isEmpty { Text("Nothing due this week.").foregroundStyle(.secondary) }
                    ForEach(upcoming) { TodoRow(todo: $0) }
                }
                Section {
                    if stale.isEmpty { Text("Nobody's late.").foregroundStyle(.secondary) }
                    ForEach(stale) { TodoRow(todo: $0) }
                } header: {
                    Text("4. Waiting on, for days")
                } footer: {
                    if !stale.isEmpty { Text("Worth a nudge?") }
                }
                Section("5. Done this week") {
                    if done.isEmpty { Text("Nothing ticked off yet.").foregroundStyle(.secondary) }
                    ForEach(done) { Text($0.task).strikethrough().foregroundStyle(.secondary) }
                }
            }
            .environment(playback)
            .warmBackground()
            .navigationTitle("Weekly Review")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Conversation.self) { ConversationDetailView(conversation: $0) }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
