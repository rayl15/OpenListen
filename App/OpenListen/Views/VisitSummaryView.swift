import BeePipeline
import SwiftData
import SwiftUI

/// A doctor visit summary on the conversation screen. Every line plays the moment it came from, and
/// anything whose words or numbers weren't clearly heard says "check this".
struct VisitSummarySection: View {
    @Environment(Playback.self) private var playback
    @Environment(\.modelContext) private var context
    var visit: VisitSummary
    var conversation: Conversation

    var body: some View {
        Section {
            if !visit.reason.isEmpty { labelled("Why you went", visit.reason) }
            if !visit.findings.isEmpty { labelled("What the doctor found", visit.findings) }
            if visit.isEmpty {
                Text("No medicines, tests or advice were found in this conversation.")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Label("Doctor visit", systemImage: "stethoscope")
        }
        if !visit.medicines.isEmpty {
            Section("Medicines") {
                ForEach(visit.medicines, id: \.self) { medicine in
                    row(medicine.line, at: medicine.at, check: medicine.needsCheck ? checkNote(medicine.unclear) : nil,
                        symbol: medicine.change == "stop" ? "xmark.circle" : "pills")
                }
            }
        }
        items("Tests to book", visit.tests, symbol: "testtube.2")
        items("Follow-up", visit.followUps, symbol: "calendar")
        items("Get help if", visit.warningSigns, symbol: "exclamationmark.triangle")
        items("Advice", visit.advice, symbol: "leaf")
        Section {
            ShareLink(item: shareText, subject: Text("Doctor visit")) {
                Label("Share Visit Summary", systemImage: "square.and.arrow.up")
            }
        } footer: {
            Text("\(VisitSummary.disclaimer) Tap a line to hear what was said. Made on this iPhone; nothing was sent anywhere.")
        }
    }

    private var shareText: String {
        "Doctor visit, \(conversation.start.formatted(date: .abbreviated, time: .shortened))\n\n\(visit.text)"
    }

    @ViewBuilder private func items(_ title: String, _ list: [VisitSummary.Item], symbol: String) -> some View {
        if !list.isEmpty {
            Section(title) {
                ForEach(list, id: \.self) { item in
                    row(item.line, at: item.at, check: item.unclear ? "Check this: not clearly heard." : nil, symbol: symbol)
                }
            }
        }
    }

    private func labelled(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(text).font(.system(.body, design: .serif))
        }
    }

    private func row(_ text: String, at: TimeInterval?, check: String?, symbol: String) -> some View {
        let start = at.map { conversation.start.addingTimeInterval($0) }
        return Button {
            guard let start else { return }
            if playback.playing == start {
                playback.stop()
            } else {
                let line = conversation.sortedLines.first { abs($0.start.timeIntervalSince(start)) < 0.5 }
                playback.play(from: start, to: line?.end, context: context)
            }
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: symbol)
                    .foregroundStyle(check == nil ? Color.honey : .orange)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text(text).font(.system(.body, design: .serif))
                    if let check {
                        Label(check, systemImage: "questionmark.circle")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
                Spacer(minLength: 0)
                if start != nil {
                    Image(systemName: playback.playing == start ? "speaker.wave.2.fill" : "play.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(playback.playing == start ? "Playing" : "Hear what was said")
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func checkNote(_ unclear: [String]) -> String {
        let names = ["name": "the name", "dose": "the dose", "frequency": "how often", "duration": "how long"]
        let list = unclear.compactMap { names[$0] }
        return "Check \(ListFormatter.localizedString(byJoining: list)): not clearly heard."
    }
}
