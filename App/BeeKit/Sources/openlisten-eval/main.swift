import BeeEval
import BeePipeline
import Foundation

// Runs the to-do extractor (Apple's on-device model, as on the phone) over an evaluation set and scores
// it. Usage: swift run openlisten-eval <folder> [<folder>…] [--verbose]
// Needs a Mac with Apple Intelligence on. See docs/EVAL.md.

@main
struct EvalRunner {
    static func main() async {
        var arguments = Array(CommandLine.arguments.dropFirst())
        let verbose = arguments.contains("--verbose")
        let trace = arguments.contains("--trace")
        arguments.removeAll { $0.hasPrefix("--") }
        guard !arguments.isEmpty else {
            print("usage: openlisten-eval <folder>… [--verbose]")
            exit(2)
        }
        guard NoteTaker.availability == .available else {
            print("Apple's on-device model isn't available: \(NoteTaker.availability.explanation ?? "")")
            exit(1)
        }
        print("Model: \(NoteTaker.modelDescription)")
        var total = Scoring.Result()
        var skipped = 0
        var seconds = 0.0
        var firm = Scoring.Result()
        for folder in arguments {
            let set: [EvalConversation]
            do { set = try EvalConversation.load(from: URL(fileURLWithPath: folder)) } catch {
                print("Couldn't read \(folder): \(error)")
                exit(1)
            }
            for conversation in set {
                guard let labels = conversation.labels else { skipped += 1; continue }
                let utterances = conversation.utterances.map {
                    Utterance(speaker: $0.speaker, span: TimeSpan(start: $0.start, end: $0.end), text: $0.text)
                }
                let names = Dictionary(conversation.utterances.map { ($0.speaker, $0.speaker) }, uniquingKeysWith: { a, _ in a })
                do {
                    let clock = ContinuousClock.now
                    // Media: the notes' flag, as on the phone. A refused language leaves it unknown (false).
                    let media = (try? await NoteTaker().notes(for: utterances, names: names))?.soundsLikeMedia ?? false
                    let lines = conversation.utterances.map { CommitmentExtractor.Line(speaker: $0.speaker, text: $0.text) }
                    let start = conversation.start ?? Date(timeIntervalSince1970: 1_798_200_000)
                    let printer: (@Sendable (String) -> Void)? = trace ? { @Sendable line in print("    · \(line)") } : nil
                    let extractor = CommitmentExtractor(trace: printer)
                    let found: [Commitment] = media ? [] : try await extractor.commitments(in: lines, start: start)
                    let predicted = found.map {
                        EvalConversation.Item(task: $0.task, owner: owner($0.owner), quote: $0.quote, due: $0.timePhrase.isEmpty ? nil : $0.timePhrase)
                    }
                    seconds += (ContinuousClock.now - clock) / .seconds(1)
                    let result = Scoring.score(id: conversation.id, predicted: predicted, media: media, labels: labels)
                    let firmItems = zip(found, predicted).filter { $0.0.firm }.map(\.1)
                    firm.add(Scoring.score(id: conversation.id, predicted: firmItems, media: media, labels: labels))
                    total.add(result)
                    let mark = result.misses.isEmpty && result.mediaRight == 1 ? "✓" : "✗"
                    print("\(mark) \(conversation.id): \(result.matched)/\(labels.items.count) found, \(predicted.count) predicted, media \(media ? "yes" : "no")\(conversation.note.map { " — \($0)" } ?? "")")
                    if verbose || mark == "✗" {
                        for (item, raw) in zip(predicted, found) { print("    predicted [\(item.owner.rawValue)\(raw.firm ? "" : ", maybe")] \(item.task) — \"\(item.quote)\"") }
                        for item in labels.items { print("    expected  [\(item.owner.rawValue)] \(item.task) — \"\(item.quote)\"") }
                    }
                } catch {
                    print("! \(conversation.id): \(error)")
                }
            }
        }
        print("""

            Conversations scored: \(total.conversations)\(skipped > 0 ? " (\(skipped) not labelled, skipped)" : "")
            Inbox (every suggestion): precision \(percent(total.precision)), recall \(percent(total.recall)), F1 \(percent(total.f1)) \
            (\(total.matched) matched, \(total.predicted) predicted, \(total.expected) expected)
            Firm only (may notify): precision \(percent(firm.precision)), recall \(percent(firm.recall)) \
            (\(firm.matched) matched, \(firm.predicted) predicted)
            Owner right: \(percent(total.ownerAccuracy)) of matched
            TV/media flag right: \(total.mediaRight)/\(total.mediaLabelled); to-dos made from media: \(total.itemsFromMedia)
            Time: \(String(format: "%.1f", seconds)) s, \(String(format: "%.1f", seconds / Double(max(total.conversations, 1)))) s a conversation
            """)
    }

    static func owner(_ owner: TaskOwner) -> EvalConversation.Owner {
        switch owner {
        case .me: .me
        case .someoneElse: .other
        case .unclear: .unclear
        }
    }

    static func percent(_ value: Double) -> String { "\(Int((value * 100).rounded()))%" }
}
