import SwiftUI
import WatchKit

/// Record a note or a conversation, or ask the assistant. Double tap starts and stops.
struct RecordPage: View {
    @Environment(PhoneLink.self) private var link
    @Environment(Recorder.self) private var recorder

    var body: some View {
        VStack(spacing: 8) {
            if let started = recorder.started {
                Text(recorder.kind == .ask ? "Listening" : "Recording")
                    .font(.headline)
                    .foregroundStyle(recorder.kind == .ask ? .purple : .green)
                Text(timerInterval: started...Date.distantFuture, countsDown: false)
                    .font(.system(.title2, design: .rounded).monospacedDigit())
                LevelBars(level: recorder.level)
                    .frame(height: 18)
                Button { stop() } label: {
                    Label("Stop", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .tint(.red)
                .handGestureShortcut(.primaryAction)
            } else {
                Button { start(.note) } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "mic.fill").font(.title)
                        Text("Record").font(.headline)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 84)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.roundedRectangle(radius: 26))
                .tint(.accentColor)
                .handGestureShortcut(.primaryAction)
                Button { start(.ask) } label: {
                    Label("Ask \(link.snapshot.assistantName)", systemImage: "sparkles").frame(maxWidth: .infinity)
                }
                .tint(.purple)
            }
            if let error = recorder.error {
                Text(error).font(.footnote).foregroundStyle(.orange).multilineTextAlignment(.center)
            } else if link.sending > 0 {
                Label("Sending \(link.sending) to iPhone", systemImage: "iphone.and.arrow.forward")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else if !recorder.isRecording {
                Text("Processed on your iPhone").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 4)
        .animation(.snappy, value: recorder.isRecording)
    }

    private func start(_ kind: WatchRecording.Kind) {
        Task { await recorder.start(kind) }
    }

    private func stop() {
        if let (file, recording) = recorder.stop() { link.send(file, recording) }
    }
}

private struct LevelBars: View {
    var level: Float

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<12, id: \.self) { bar in
                Capsule()
                    .fill(Float(bar) / 12 < level ? Color.accentColor : Color.secondary.opacity(0.3))
                    .frame(width: 5)
            }
        }
        .animation(.linear(duration: 0.1), value: level)
        .accessibilityHidden(true)
    }
}

/// Your open to-dos; tap the circle when one's done.
struct TodosPage: View {
    @Environment(PhoneLink.self) private var link

    var body: some View {
        NavigationStack {
            List {
                if let headline = link.snapshot.headline {
                    Section {
                        Label(headline, systemImage: "sun.horizon.fill")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                if link.todos.isEmpty {
                    Text("Nothing to do. To-dos you add on your iPhone show up here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(link.todos) { item in
                    Button {
                        WKInterfaceDevice.current().play(.success)
                        withAnimation { link.request(.done, item) }
                    } label: {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "circle").foregroundStyle(Color.accentColor).padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.task).font(.headline).lineLimit(3)
                                if !item.detail.isEmpty {
                                    Text(item.detail).font(.caption2).foregroundStyle(item.overdue ? .red : .secondary)
                                }
                            }
                        }
                    }
                    .accessibilityHint("Marks it done")
                }
            }
            .navigationTitle("To-dos")
        }
    }
}

/// Suggestions from your conversations, to add or dismiss.
struct CheckPage: View {
    @Environment(PhoneLink.self) private var link

    var body: some View {
        NavigationStack {
            List(link.suggestions) { item in
                NavigationLink(value: item.id) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.task).font(.headline).lineLimit(3)
                        Text(item.detail).font(.caption2).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("Check \(link.snapshot.suggestionCount)")
            .navigationDestination(for: String.self) { id in
                if let item = link.suggestions.first(where: { $0.id == id }) {
                    SuggestionPage(item: item)
                }
            }
        }
    }
}

private struct SuggestionPage: View {
    @Environment(PhoneLink.self) private var link
    @Environment(\.dismiss) private var dismiss
    var item: WatchSnapshot.Item

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.task).font(.headline)
                Text(item.detail).font(.caption).foregroundStyle(.secondary)
                if let quote = item.quote {
                    Text("\u{201C}\(quote)\u{201D}").font(.caption).italic()
                }
                Button(item.waitingOn ? "Track" : "Add") { act(.accept) }
                    .tint(.accentColor)
                Button("Dismiss", role: .destructive) { act(.dismiss) }
            }
        }
        .navigationTitle("Check")
    }

    private func act(_ action: WatchRequest.Action) {
        WKInterfaceDevice.current().play(.click)
        link.request(action, item)
        dismiss()
    }
}
