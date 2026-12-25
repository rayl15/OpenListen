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
                    let notes = try await NoteTaker().notes(for: utterances, names: names)
                    let predicted = notes.actionItems.map {
                        EvalConversation.Item(task: $0.task, owner: owner($0.owner), quote: $0.quote, due: $0.due.isEmpty ? nil : $0.due)
                    }
                    let result = Scoring.score(id: conversation.id, predicted: predicted, media: notes.soundsLikeMedia, labels: labels)
                    total.add(result)
                    let mark = result.misses.isEmpty && result.mediaRight == 1 ? "✓" : "✗"
                    print("\(mark) \(conversation.id): \(result.matched)/\(labels.items.count) found, \(predicted.count) predicted, media \(notes.soundsLikeMedia ? "yes" : "no")\(conversation.note.map { " — \($0)" } ?? "")")
                    if verbose || mark == "✗" {
                        for item in predicted { print("    predicted [\(item.owner.rawValue)] \(item.task) — \"\(item.quote)\"") }
                        for item in labels.items { print("    expected  [\(item.owner.rawValue)] \(item.task) — \"\(item.quote)\"") }
                    }
                } catch {
                    print("! \(conversation.id): \(error)")
                }
            }
        }
        print("""

            Conversations scored: \(total.conversations)\(skipped > 0 ? " (\(skipped) not labelled, skipped)" : "")
            To-dos: precision \(percent(total.precision)), recall \(percent(total.recall)), F1 \(percent(total.f1)) \
            (\(total.matched) matched, \(total.predicted) predicted, \(total.expected) expected)
            Owner right: \(percent(total.ownerAccuracy)) of matched
            TV/media flag right: \(total.mediaRight)/\(total.mediaLabelled); to-dos made from media: \(total.itemsFromMedia)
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
