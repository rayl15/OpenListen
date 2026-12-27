import OpenListenConnectors
import SwiftData
import SwiftUI

/// "Send Priya the tickets" → an email to Priya, written on the phone from what was said, saved to Gmail
/// Drafts when you tap Save. Never sent from here: you attach anything and send it from Gmail.
struct PromiseDraftSheet: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    var todo: TodoItem

    @State private var name = ""
    @State private var contacts: [PromiseEmail.Contact] = []
    @State private var to = ""
    @State private var subject = ""
    @State private var emailBody = ""
    @State private var unsaid: [String] = []
    @State private var loading = true
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if contacts.count > 1 {
                        Picker("To", selection: $to) {
                            ForEach(contacts, id: \.self) { Text($0.formatted).tag($0.formatted) }
                        }
                    }
                    TextField("To (email address)", text: $to)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Subject", text: $subject)
                } footer: {
                    if !loading {
                        if contacts.isEmpty {
                            Text(name.isEmpty ? "Who is this for? Type their email address." : "No email address for \(name) in your Gmail. Type it.")
                        } else if contacts.count > 1 {
                            Text("More than one \(name) in your Gmail. Check it's the right one.")
                        } else {
                            Text("From your Gmail. Check it's the right \(name).")
                        }
                    }
                }
                Section {
                    if loading {
                        Label("Writing it on your iPhone…", systemImage: "envelope.badge")
                            .foregroundStyle(.secondary)
                            .symbolEffect(.pulse)
                    } else {
                        TextEditor(text: $emailBody)
                            .frame(minHeight: 180)
                            .font(.system(.body, design: .serif))
                    }
                } header: {
                    Text("Email")
                } footer: {
                    if !unsaid.isEmpty {
                        Label("Check \(ListFormatter.localizedString(byJoining: unsaid.map { "\u{201C}\($0)\u{201D}" })): it isn't in what was said.", systemImage: "questionmark.circle")
                            .foregroundStyle(.orange)
                    } else if !loading, emailBody.contains("[") {
                        Text("Replace the part in [brackets], or attach the file in Gmail before sending.")
                    }
                }
                if !todo.quote.isEmpty {
                    Section("What you said") {
                        Text("\u{201C}\(todo.quote)\u{201D}")
                            .font(.system(.callout, design: .serif))
                            .italic()
                            .foregroundStyle(.secondary)
                    }
                }
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.red) }
                }
                Section {
                } footer: {
                    Text("Saved to your Gmail Drafts, not sent. Written on this iPhone; only the draft goes to Gmail.")
                }
            }
            .navigationTitle("Draft Email")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save Draft") { Task { await save() } }
                        .disabled(loading || saving || !to.contains("@") || emailBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .task { await prepare() }
        }
    }

    private func prepare() async {
        guard loading else { return }
        defer { loading = false }
        do {
            let (gmail, drafter) = try store.assistant.promiseDrafting()
            let conversation = todo.conversation
            let names = conversation.map { Array($0.speakerNames.values) } ?? []
            name = PromiseEmail.recipient(task: todo.task, names: names) ?? ""
            if !name.isEmpty {
                contacts = (try? await gmail.contacts(named: name)) ?? []
                to = contacts.first?.formatted ?? ""
            }
            let draft = try await drafter.draft(task: todo.task, quote: todo.quote, context: around(), to: to.isEmpty ? name : to)
            subject = draft.subject
            emailBody = draft.body
            unsaid = draft.unsaid
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// A few lines either side of the promise, "Name: text".
    private func around() -> String {
        guard let conversation = todo.conversation else { return "Me: \(todo.quote)" }
        let names = conversation.speakerNames
        let lines = conversation.sortedLines
        let index = todo.quoteTime.flatMap { time in lines.firstIndex { abs($0.start.timeIntervalSince(time)) < 1 } }
            ?? lines.firstIndex { $0.text.localizedCaseInsensitiveContains(todo.quote.prefix(20)) } ?? 0
        return lines[max(0, index - 3)...min(lines.count - 1, index + 2)]
            .map { "\(names[$0.speaker] ?? $0.speaker): \($0.text)" }
            .joined(separator: "\n")
    }

    private func save() async {
        saving = true
        defer { saving = false }
        error = nil
        do {
            let (gmail, _) = try store.assistant.promiseDrafting()
            let id = try await gmail.createDraft(to: to.trimmingCharacters(in: .whitespaces), subject: subject, body: emailBody)
            todo.draftID = id
            todo.draftedTo = GmailRecipes.displayName(to)
            try? context.save()
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// On a promise's row: Draft Email, or that a draft is waiting in Gmail.
struct PromiseDraftButton: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.openURL) private var openURL
    var todo: TodoItem
    @State private var drafting = false

    var body: some View {
        Group {
            if let to = todo.draftedTo, todo.draftID != nil {
                HStack(spacing: 10) {
                    Label("Draft to \(to) in Gmail", systemImage: "envelope.fill")
                        .foregroundStyle(.secondary)
                    Button("Open Gmail") { openURL(URL(string: "https://mail.google.com/mail/u/0/#drafts")!) }
                        .buttonStyle(.bordered)
                }
            } else if todo.canDraftEmail, store.assistant.gmailConnected {
                Button("Draft Email", systemImage: "envelope") { drafting = true }
                    .buttonStyle(.bordered)
                    .tint(.honey)
            }
        }
        .font(.caption)
        .controlSize(.small)
        .sheet(isPresented: $drafting) { PromiseDraftSheet(todo: todo) }
    }
}
