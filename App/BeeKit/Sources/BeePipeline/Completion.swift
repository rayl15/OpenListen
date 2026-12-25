import Foundation
import FoundationModels
import NaturalLanguage

/// Notices when a later conversation says an open to-do is done ("I sent Sam the deck", "bill bhar
/// diya"). It never closes anything: it suggests, with the words, and you confirm. Code finds lines that
/// sound finished and share words with an open task; Apple's model judges each pair, reason first.
public struct CompletionChecker: Sendable {
    public struct OpenTask: Sendable, Hashable {
        public var id: String
        public var task: String
        public init(id: String, task: String) {
            self.id = id
            self.task = task
        }
    }

    public struct Evidence: Sendable, Hashable {
        public var taskID: String
        public var line: Int
        public var quote: String
        public var reason: String
    }

    public var trace: (@Sendable (String) -> Void)?

    public init(trace: (@Sendable (String) -> Void)? = nil) {
        self.trace = trace
    }

    /// Past tense and "done" words, English and Hinglish.
    static let finished = try! NSRegularExpression(pattern: #"\b(done|finished|completed|already|sent|paid|booked|submitted|filed|signed|ordered|returned|fixed|called|emailed|messaged|picked up|dropped|renewed|transferred|shared|bought|gave|got it done|took care|sorted|ho gaya|ho gayi|kar diya|kar di|bhej diya|bhej di|de diya|de di|bhar diya|bhar di|le liya|le li)\b"#, options: .caseInsensitive)

    static let ignored: Set<String> = ["the", "a", "an", "to", "and", "of", "for", "me", "my", "your", "by", "on", "in", "with",
                                       "it", "be", "do", "get", "i", "you", "is", "was", "this", "that", "yes", "yeah"]

    /// Content words as roots: "sent" and "send" match, "tickets" and "ticket".
    static func roots(_ text: String) -> Set<String> {
        let tagger = NLTagger(tagSchemes: [.lemma])
        tagger.string = text.lowercased()
        var roots = Set<String>()
        tagger.enumerateTags(in: tagger.string!.startIndex..<tagger.string!.endIndex, unit: .word, scheme: .lemma,
                             options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            let word = tag?.rawValue ?? String(tagger.string![range])
            if !ignored.contains(word), word.count > 1 { roots.insert(word) }
            return true
        }
        return roots
    }

    static let hindiDone = try! NSRegularExpression(pattern: #"\b(ho gaya|ho gayi|kar diya|kar di|bhej diya|bhej di|de diya|de di|bhar diya|bhar di|le liya|le li)\b"#, options: .caseInsensitive)

    /// Verb roots in a task ("Send Sam the deck" → send).
    static func verbs(_ text: String) -> Set<String> {
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        let string = text.lowercased()
        tagger.string = string
        var verbs = Set<String>()
        tagger.enumerateTags(in: string.startIndex..<string.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .omitPunctuation]) { tag, range in
            if tag == .verb {
                let lemma = tagger.tag(at: range.lowerBound, unit: .word, scheme: .lemma).0?.rawValue ?? String(string[range])
                if !["be", "do", "get", "have"].contains(lemma) { verbs.insert(lemma) }
            }
            return true
        }
        return verbs
    }

    /// Names of people, places and organizations ("Mehra and Sons", "Kapoor Traders").
    static func names(in text: String) -> [String] {
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        var names: [String] = []
        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType, options: [.omitWhitespace, .omitPunctuation, .joinNames]) { tag, range in
            if let tag, [.personalName, .placeName, .organizationName].contains(tag) { names.append(String(text[range])) }
            return true
        }
        // Capitalized words mid-sentence, which the tagger misses in short text ("Mehra and Sons").
        for sentence in text.split(whereSeparator: { ".?!".contains($0) }) {
            for word in sentence.split(separator: " ").dropFirst() {
                let clean = word.trimmingCharacters(in: .punctuationCharacters)
                if let first = clean.first, first.isUppercase, clean != "I", !names.contains(clean) { names.append(clean) }
            }
        }
        return names
    }

    @Generable
    struct Judgment {
        @Guide(description: "One short sentence: what the line says about the task")
        var reason: String
        @Guide(description: "Whether the line says the task has now been done")
        var status: Status
    }

    @Generable
    enum Status: String {
        case doneNow
        case notDoneYet
        case aboutSomethingElse
        case unclear
    }

    private static let instructions = """
        You check whether a line from a conversation, picked up by a microphone the user wears, says that \
        a task on the user's to-do list has been done. "Me" is the user. Speech recognition makes mistakes, \
        and some lines mix Hindi and English. Only say doneNow if the line clearly says this task is \
        finished, not planned, not partly done and not a different task.
        """

    public func check(_ open: [OpenTask], in lines: [CommitmentExtractor.Line]) async throws -> [Evidence] {
        guard !open.isEmpty else { return [] }
        var found: [Evidence] = []
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        for (i, line) in lines.enumerated() where CommitmentExtractor.matches(Self.finished, line.text) {
            // The open tasks this line is about, by shared words.
            // The line and the one before it ("Bijli ka bill?" / "Haan, bhar diya"), by word roots.
            let nearby = (i > 0 ? lines[i - 1].text + " " : "") + line.text
            let roots = Self.roots(nearby)
            let related = open.filter { task in
                guard !found.contains(where: { $0.taskID == task.id }) else { return false }
                let wanted = Self.roots(task.task)
                guard !wanted.isEmpty, Double(wanted.intersection(roots).count) / Double(wanted.count) >= 0.3 else { return false }
                // The task's action has to be what was done ("renewed the insurance" doesn't finish "call
                // the insurance agent"), unless it's said in Hindi ("bhar diya").
                let verbs = Self.verbs(task.task)
                if !verbs.isEmpty, verbs.isDisjoint(with: roots), !CommitmentExtractor.matches(Self.hindiDone, line.text) { return false }
                // A task naming someone isn't finished by a line about someone else ("Kapoor Traders" isn't
                // "Mehra and Sons").
                let names = Self.names(in: task.task)
                let speakers = lines[max(0, i - 2)...i].map(\.speaker).joined(separator: " ")
                let around = (nearby + " " + speakers).lowercased()
                if !names.isEmpty, !names.contains(where: { around.contains($0.lowercased()) }), !Self.names(in: nearby).isEmpty { return false }
                return true
            }
            for task in related.prefix(3) {
                try Task.checkCancellation()
                let context = lines[max(0, i - 2)...i].map { "\($0.speaker): \($0.text)" }.joined(separator: "\n")
                let prompt = "Task: \(task.task)\n\nLines (the last one is the one to judge):\n\(context)"
                let session = LanguageModelSession(model: model, instructions: Instructions(Self.instructions))
                let judgment: Judgment
                do {
                    judgment = try await session.respond(to: prompt, generating: Judgment.self, options: GenerationOptions(sampling: .greedy)).content
                } catch {
                    let translated = NoteTaker.translate(error)
                    if case PipelineError.rateLimited = translated { throw translated }
                    trace?("[\(i)] \(task.task): model failed (\(translated))")
                    continue
                }
                trace?("[\(i)] \(task.task) ← \(line.text.prefix(60)): \(judgment.status.rawValue) (\(judgment.reason))")
                if judgment.status == .doneNow {
                    found.append(Evidence(taskID: task.id, line: i, quote: line.text, reason: judgment.reason))
                }
            }
        }
        return found
    }
}
