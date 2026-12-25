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
        if let i = arguments.firstIndex(of: "completion") {
            arguments.remove(at: i)
            await completion(arguments[0], trace: trace)
            return
        }
        if let i = arguments.firstIndex(of: "recall") {
            arguments.remove(at: i)
            await recall(questions: arguments[0], folders: Array(arguments.dropFirst()), verbose: verbose)
            return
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

    struct Question: Decodable {
        var question: String
        var conversation: String?
        var quote: String?
    }

    /// `openlisten-eval recall <questions.json> <folder>…`: does search put the right moment in the top
    /// five, and does the answer cite it (or say it couldn't find one when there is none)?
    static func recall(questions path: String, folders: [String], verbose: Bool) async {
        guard let data = FileManager.default.contents(atPath: path),
              let questions = try? JSONDecoder().decode([Question].self, from: data) else {
            print("Couldn't read \(path)")
            exit(1)
        }
        // Conversations spread over the last days, a few a day, as on a phone.
        var moments: [Moment] = []
        let now = Date.now
        var all: [EvalConversation] = []
        for folder in folders { all += (try? EvalConversation.load(from: URL(fileURLWithPath: folder))) ?? [] }
        for (n, conversation) in all.enumerated() {
            let start = now.addingTimeInterval(-Double(all.count - n) * 6 * 3600)
            for line in conversation.utterances {
                moments.append(Moment(id: moments.count, conversation: conversation.id, conversationTitle: conversation.id,
                                      start: start.addingTimeInterval(line.start), speaker: line.speaker, text: line.text))
            }
        }
        let clock = ContinuousClock.now
        let index = RecallIndex(moments: moments)
        print("Indexed \(moments.count) lines from \(all.count) conversations in \(ContinuousClock.now - clock)")
        var hitAt5 = 0, answerable = 0, answeredRight = 0, declinedRight = 0, unanswerable = 0, wrong = 0
        for question in questions {
            let hits = index.search(question.question, now: now)
            func isTarget(_ m: Moment) -> Bool {
                guard let c = question.conversation, let q = question.quote else { return false }
                return m.conversation == c && m.text.lowercased().contains(q.lowercased())
            }
            let rank = hits.prefix(5).firstIndex { isTarget($0.moment) }
            let answer = (try? await RecallAnswerer().answer(question.question, from: hits, in: index, now: now))
            if question.conversation != nil {
                answerable += 1
                if rank != nil { hitAt5 += 1 }
                let right = answer?.found == true && answer!.citations.contains(where: isTarget)
                if right { answeredRight += 1 } else if answer?.found == true { wrong += 1 }
                print("\(right ? "✓" : "✗") \(question.question) — search rank \(rank.map { "\($0 + 1)" } ?? "–")")
            } else {
                unanswerable += 1
                if answer?.found != true { declinedRight += 1 } else { wrong += 1 }
                print("\(answer?.found != true ? "✓" : "✗") \(question.question) — (no answer exists)")
            }
            if verbose || answer == nil {
                print("    \(answer?.text ?? "error") \(answer?.citations.map { "[\($0.speaker): \($0.text.prefix(60))]" }.joined(separator: " ") ?? "")")
            }
        }
        print("""

            Search: right moment in the top 5 for \(hitAt5)/\(answerable)
            Answers: right and citing it \(answeredRight)/\(answerable); declined when nothing fits \(declinedRight)/\(unanswerable); confidently wrong \(wrong)
            """)
    }

    struct CompletionCase: Decodable {
        var note: String
        var open: [String]
        var lines: [[String]]
        var done: [String]
    }

    /// `openlisten-eval completion <cases.json>`: does a later line mark the right open task done, and
    /// only that one?
    static func completion(_ path: String, trace: Bool) async {
        guard let data = FileManager.default.contents(atPath: path),
              let cases = try? JSONDecoder().decode([CompletionCase].self, from: data) else {
            print("Couldn't read \(path)")
            exit(1)
        }
        var right = 0, falseDone = 0, missed = 0
        for item in cases {
            let printer: (@Sendable (String) -> Void)? = trace ? { @Sendable line in print("    · \(line)") } : nil
            let open = item.open.map { CompletionChecker.OpenTask(id: $0, task: $0) }
            let lines = item.lines.map { CommitmentExtractor.Line(speaker: $0[0], text: $0[1]) }
            let found = Set(((try? await CompletionChecker(trace: printer).check(open, in: lines)) ?? []).map(\.taskID))
            let expected = Set(item.done)
            falseDone += found.subtracting(expected).count
            missed += expected.subtracting(found).count
            if found == expected { right += 1 }
            print("\(found == expected ? "✓" : "✗") \(item.note): \(found.sorted())")
        }
        print("\nCases right \(right)/\(cases.count); wrongly marked done \(falseDone); missed \(missed)")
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
