import OpenListenAgent
import SwiftData
import SwiftUI

/// The assistant's thread: commands you typed, said holding the Bee's button, or said as "OK Vision, …", what it did, drafts
/// waiting for your yes, and its answers.
struct AssistantView: View {
    @Environment(BeeStore.self) private var store
    @Query(sort: \AssistantMessage.date) private var messages: [AssistantMessage]
    @State private var draft = ""
    @State private var editing: AssistantMessage?
    @State private var confirmClear = false
    @FocusState private var typing: Bool

    private var assistant: AssistantStore { store.assistant }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if messages.isEmpty { emptyState }
                        ForEach(messages) { message in
                            MessageRow(message: message, isBusy: assistant.isRunning, edit: { editing = $0 })
                                .id(message.id)
                        }
                        if let status = assistant.status {
                            Label(status, systemImage: "ellipsis")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .symbolEffect(.variableColor.iterative, isActive: true)
                                .id("status")
                        }
                    }
                    .padding()
                }
                .defaultScrollAnchor(.bottom)
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: messages.count) { withAnimation { proxy.scrollTo(messages.last?.id, anchor: .bottom) } }
                .onChange(of: assistant.status) { if $1 != nil { withAnimation { proxy.scrollTo("status", anchor: .bottom) } } }
            }
            .safeAreaInset(edge: .bottom) { composer }
            .navigationTitle(assistant.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        NavigationLink { AssistantSettingsView() } label: { Label("Assistant Settings", systemImage: "gearshape") }
                        Button("Clear Thread", systemImage: "trash", role: .destructive) { confirmClear = true }
                            .disabled(messages.isEmpty || assistant.isRunning)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                }
            }
            .confirmationDialog("Clear the whole thread?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear Thread", role: .destructive) { assistant.clearThread() }
            }
            .sheet(item: $editing) { card in
                DraftEditor(card: card)
            }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Hold your Bee's button and ask")
                .font(.headline)
            Text("Say what you need, like \u{201C}check my email from Priya and draft a reply saying Friday works,\u{201D} then let go. The answer shows up here in a few seconds, or as a notification when your phone is locked. Anything that writes to Gmail waits for your OK. You can also type below.")
                .foregroundStyle(.secondary)
            if assistant.googleEmail == nil {
                NavigationLink { AssistantSettingsView() } label: {
                    Label("Connect Gmail", systemImage: "envelope")
                }
                .buttonStyle(.bordered)
                .padding(.top, 4)
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16))
    }

    private var composer: some View {
        HStack(spacing: 8) {
            TextField("Ask \(assistant.name)…", text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($typing)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.background.secondary, in: .rect(cornerRadius: 20))
                .onSubmit(send)
            Button(action: send) {
                Image(systemName: "arrow.up.circle.fill").font(.title)
            }
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .accessibilityLabel("Send")
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func send() {
        let text = draft
        draft = ""
        assistant.submit(text, source: .app)
    }
}

private struct MessageRow: View {
    @Environment(BeeStore.self) private var store
    let message: AssistantMessage
    let isBusy: Bool
    let edit: (AssistantMessage) -> Void
    @State private var showSteps = false

    var body: some View {
        switch message.role {
        case .user: user
        case .assistant: answer
        case .action: card
        case .error:
            Label(message.text, systemImage: "exclamationmark.triangle")
                .font(.callout)
                .foregroundStyle(.red)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var user: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text(message.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(Color.honey.opacity(0.25), in: .rect(cornerRadius: 18))
            HStack(spacing: 6) {
                if message.sourceRaw == "transcript" {
                    Label("From your Bee", systemImage: "waveform").labelStyle(.titleAndIcon)
                }
                Text(message.date, format: .dateTime.hour().minute())
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
            if message.status == .queued, !isBusy {
                Button("Run", systemImage: "play.fill") { store.assistant.run(message) }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 40)
    }

    private var answer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(message.text))
                .textSelection(.enabled)
            if let steps = message.detail {
                DisclosureGroup(isExpanded: $showSteps) {
                    Text(steps).font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text("What I did").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.trailing, 40)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message.text, systemImage: message.toolName?.contains("send") == true ? "paperplane" : "envelope.badge")
                .font(.headline)
            if let detail = message.detail {
                Text(detail)
                    .font(.callout)
                    .textSelection(.enabled)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.background, in: .rect(cornerRadius: 10))
            }
            switch message.status {
            case .pending:
                HStack {
                    Button("Approve") { store.assistant.approve(message) }
                        .buttonStyle(.borderedProminent)
                    Button("Edit") { edit(message) }
                        .buttonStyle(.bordered)
                    Spacer()
                    Button("Decline", role: .destructive) { store.assistant.decline(message) }
                        .buttonStyle(.bordered)
                }
            case .approved: Label("Approved", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.footnote)
            case .edited: Label("Edited and approved", systemImage: "checkmark.circle.fill").foregroundStyle(.green).font(.footnote)
            case .declined: Label("Declined", systemImage: "xmark.circle").foregroundStyle(.secondary).font(.footnote)
            case .expired: Label("Expired when the app closed. Ask again.", systemImage: "clock").foregroundStyle(.secondary).font(.footnote)
            default: EmptyView()
            }
        }
        .padding()
        .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 16))
    }
}

/// Change the draft before approving it.
private struct DraftEditor: View {
    @Environment(BeeStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let card: AssistantMessage
    @State private var text = ""

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .padding(.horizontal)
                .navigationTitle("Edit Draft")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Approve") {
                            store.assistant.approve(card, editedText: text)
                            dismiss()
                        }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .onAppear { text = store.assistant.editableText(of: card) }
        }
    }
}
