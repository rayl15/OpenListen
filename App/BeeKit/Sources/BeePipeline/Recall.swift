import Foundation
import FoundationModels
import NaturalLanguage

/// One thing said: a transcript line, the unit every answer cites.
public struct Moment: Sendable, Hashable, Identifiable {
    public var id: Int
    public var conversation: String
    public var conversationTitle: String
    public var start: Date
    public var speaker: String
    public var text: String

    public init(id: Int, conversation: String, conversationTitle: String, start: Date, speaker: String, text: String) {
        self.id = id
        self.conversation = conversation
        self.conversationTitle = conversationTitle
        self.start = start
        self.speaker = speaker
        self.text = text
    }
}

/// Finds the moments that answer a question, the way the research recommends for a lifelog
/// (docs/research/second-brain/README.md): keywords (BM25, good at names, numbers and rare words) and
/// meaning (on-device sentence vectors) ranked separately and fused, with times like "last Tuesday"
/// turned into a date filter in code rather than by the model. Everything stays on the phone.
public struct RecallIndex: Sendable {
    public struct Hit: Sendable, Hashable {
        public var moment: Moment
        public var score: Double
    }

    public let moments: [Moment]
    private let terms: [[String: Int]]
    private let lengths: [Int]
    private let documentFrequency: [String: Int]
    private let averageLength: Double
    /// Sentence vectors, parallel to `moments`, for storing so they're computed once.
    public let vectors: [[Float]?]

    /// `vectors`: precomputed sentence vectors, parallel to `moments` (nil entries are computed).
    public init(moments: [Moment], vectors: [[Float]?]? = nil) {
        self.moments = moments
        var terms: [[String: Int]] = []
        var lengths: [Int] = []
        var frequency: [String: Int] = [:]
        for moment in moments {
            let words = Self.tokens(moment.text + " " + moment.speaker)
            var counts: [String: Int] = [:]
            for word in words { counts[word, default: 0] += 1 }
            for word in counts.keys { frequency[word, default: 0] += 1 }
            terms.append(counts)
            lengths.append(words.count)
        }
        self.terms = terms
        self.lengths = lengths
        documentFrequency = frequency
        averageLength = lengths.isEmpty ? 1 : Double(lengths.reduce(0, +)) / Double(lengths.count)
        let embedding = NLEmbedding.sentenceEmbedding(for: .english)
        self.vectors = moments.indices.map { i in
            if let given = vectors?[safe: i] ?? nil { return given }
            return embedding?.vector(for: "\(moments[i].speaker): \(moments[i].text)").map { $0.map(Float.init) }
        }
    }

    /// A sentence vector for storing alongside a line, so the index needn't recompute it.
    /// The line after a hit in the same conversation: answers are often in the reply.
    public func reply(to moment: Moment) -> Moment? {
        guard let next = moments[safe: moment.id + 1], next.conversation == moment.conversation else { return nil }
        return next
    }

    public static func vector(for text: String) -> [Float]? {
        NLEmbedding.sentenceEmbedding(for: .english)?.vector(for: text).map { $0.map(Float.init) }
    }

    public func search(_ question: String, now: Date = .now, calendar: Calendar = .current, limit: Int = 8) -> [Hit] {
        let window = TimeFilter.parse(question, now: now, calendar: calendar)
        let query = window?.remainder ?? question
        let allowed = moments.indices.filter { i in window.map { $0.interval.contains(moments[i].start) } ?? true }
        guard !allowed.isEmpty else { return [] }

        // Keywords: BM25.
        let words = Set(Self.tokens(query))
        var keyword: [(Int, Double)] = []
        let n = Double(moments.count)
        for i in allowed {
            var score = 0.0
            for word in words {
                guard let count = terms[i][word], let df = documentFrequency[word] else { continue }
                let idf = log(1 + (n - Double(df) + 0.5) / (Double(df) + 0.5))
                let tf = Double(count)
                score += idf * tf * 2.2 / (tf + 1.2 * (0.25 + 0.75 * Double(lengths[i]) / averageLength))
            }
            if score > 0 { keyword.append((i, score)) }
        }
        keyword.sort { $0.1 > $1.1 }

        // Meaning: cosine similarity of sentence vectors.
        var meaning: [(Int, Double)] = []
        if let q = Self.vector(for: query) {
            for i in allowed {
                guard let v = vectors[i] else { continue }
                meaning.append((i, Self.cosine(q, v)))
            }
            meaning.sort { $0.1 > $1.1 }
            meaning = Array(meaning.prefix(20).filter { $0.1 > 0.35 })
        }

        // Reciprocal rank fusion.
        var fused: [Int: Double] = [:]
        // Keywords carry names, numbers and rare words ("Aadhaar"), which meaning blurs: weighted higher.
        for (rank, (i, _)) in keyword.prefix(30).enumerated() { fused[i, default: 0] += 1.5 / Double(60 + rank) }
        for (rank, (i, _)) in meaning.enumerated() { fused[i, default: 0] += 1 / Double(60 + rank) }
        // A time-only question ("what happened yesterday?") ranks that window by recency.
        if fused.isEmpty, window != nil, words.isEmpty {
            for (rank, i) in allowed.sorted(by: { moments[$0].start > moments[$1].start }).enumerated() { fused[i] = 1 / Double(60 + rank) }
        }
        return fused.sorted { $0.value > $1.value }.prefix(limit).map { Hit(moment: moments[$0.key], score: $0.value) }
    }

    static let stopwords: Set<String> = [
        "the", "a", "an", "and", "or", "of", "to", "in", "on", "at", "for", "is", "was", "were", "are", "be", "did", "do",
        "does", "what", "when", "where", "who", "why", "how", "which", "about", "say", "said", "tell", "me", "my", "i",
        "you", "your", "it", "that", "this", "with", "from", "by", "we", "us", "our", "they", "he", "she", "his", "her",
        "anything", "something", "mention", "mentioned", "talk", "talked", "ever", "any",
    ]

    static func tokens(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !stopwords.contains($0) }.map(stem)
    }

    /// Plurals and verb endings, roughly: "tickets" finds "ticket", "booked" finds "booking".
    static func stem(_ word: String) -> String {
        for suffix in ["ing", "ed", "es", "s"] where word.count > suffix.count + 3 && word.hasSuffix(suffix) {
            return String(word.dropLast(suffix.count))
        }
        return word
    }

    static func cosine(_ a: [Float], _ b: [Float]) -> Double {
        guard a.count == b.count, !a.isEmpty else { return 0 }
        var dot: Float = 0, x: Float = 0, y: Float = 0
        for i in a.indices {
            dot += a[i] * b[i]
            x += a[i] * a[i]
            y += b[i] * b[i]
        }
        return x == 0 || y == 0 ? 0 : Double(dot / (x.squareRoot() * y.squareRoot()))
    }
}

/// "Yesterday", "last Tuesday", "this week", "in March", "3 days ago": a date range, parsed in code.
public enum TimeFilter {
    public struct Window: Sendable {
        public var interval: DateInterval
        /// The question without the time words.
        public var remainder: String
    }

    public static func parse(_ question: String, now: Date, calendar: Calendar = .current) -> Window? {
        let text = question.lowercased()
        let today = calendar.startOfDay(for: now)
        func days(_ from: Int, _ count: Int) -> DateInterval {
            let start = calendar.date(byAdding: .day, value: from, to: today)!
            return DateInterval(start: start, end: calendar.date(byAdding: .day, value: count, to: start)!)
        }
        func strip(_ pattern: String) -> String {
            question.replacingOccurrences(of: pattern, with: " ", options: [.regularExpression, .caseInsensitive])
        }
        if text.contains("yesterday") { return Window(interval: days(-1, 1), remainder: strip("yesterday")) }
        if text.range(of: #"\b(today|this morning|this afternoon|this evening|tonight)\b"#, options: .regularExpression) != nil {
            return Window(interval: days(0, 1), remainder: strip(#"\b(today|this morning|this afternoon|this evening|tonight)\b"#))
        }
        if let match = text.firstMatch(of: /\b(\d+|two|three|four|five) days ago\b/) {
            let n = Int(match.1) ?? ["two": 2, "three": 3, "four": 4, "five": 5][String(match.1)] ?? 2
            return Window(interval: days(-n, 1), remainder: strip(#"\b(\d+|two|three|four|five) days ago\b"#))
        }
        if text.contains("last week") {
            let week = calendar.dateInterval(of: .weekOfYear, for: now)!
            let start = calendar.date(byAdding: .day, value: -7, to: week.start)!
            return Window(interval: DateInterval(start: start, end: week.start), remainder: strip("last week"))
        }
        if text.contains("this week") {
            return Window(interval: calendar.dateInterval(of: .weekOfYear, for: now)!, remainder: strip("this week"))
        }
        let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
        for (i, name) in weekdays.enumerated() where text.range(of: "\\b\(name)\\b", options: .regularExpression) != nil {
            // The most recent such day before today ("on Tuesday" asked on Thursday).
            let current = calendar.component(.weekday, from: today)
            var back = (current - (i + 1) + 7) % 7
            if back == 0 { back = 7 }
            return Window(interval: days(-back, 1), remainder: strip("\\b(last |on )?\(name)\\b"))
        }
        let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        for (i, name) in months.enumerated() where text.range(of: "\\bin \(name)\\b", options: .regularExpression) != nil {
            var parts = calendar.dateComponents([.year], from: now)
            parts.month = i + 1
            parts.day = 1
            var start = calendar.date(from: parts)!
            if start > now { start = calendar.date(byAdding: .year, value: -1, to: start)! }
            return Window(interval: calendar.dateInterval(of: .month, for: start)!, remainder: strip("\\bin \(name)\\b"))
        }
        return nil
    }
}

/// Answers a question from retrieved moments, citing them. Code checks every citation is one of the
/// moments shown, and says it couldn't find anything rather than let the model guess.
public struct RecallAnswerer: Sendable {
    public struct Answer: Sendable, Hashable {
        public var text: String
        /// Moments cited, in order: only ones that were retrieved.
        public var citations: [Moment]
        public var found: Bool
    }

    @Generable
    struct Draft {
        @Guide(description: "Brief notes: which numbered lines bear on the question, and what they say")
        var notes: String
        @Guide(description: "True only if the lines answer the question")
        var answered: Bool
        @Guide(description: "The answer in one to three plain sentences. Call the user \"you\" and everyone else by name. Empty if not answered.")
        var answer: String
        @Guide(description: "The numbers of the lines the answer comes from", .maximumCount(4))
        var lines: [Int]
    }

    public init() {}

    private static let instructions = """
        You answer the user's question about their own past conversations, using only the numbered lines \
        given, which were picked up by a microphone the user wears. "Me" is the user. Never use anything \
        that isn't in the lines. If they don't answer the question, say so by setting answered to false. \
        Speech recognition makes mistakes. No markdown.
        """

    @Generable
    struct Check {
        @Guide(description: "One short sentence on whether the lines say what the question asks")
        var reason: String
        @Guide(description: "True only if the lines directly answer the question")
        var answers: Bool
    }

    public func answer(_ question: String, from hits: [RecallIndex.Hit], in index: RecallIndex? = nil, now: Date = .now) async throws -> Answer {
        let notFound = Answer(text: "I couldn't find that in your conversations.", citations: [], found: false)
        guard !hits.isEmpty else { return notFound }
        let formatter = Date.FormatStyle().weekday(.abbreviated).day().month(.abbreviated).hour().minute()
        // The hits and the replies to them, in the order they were said.
        var shown: [Moment] = []
        for hit in hits.prefix(7) {
            for moment in [hit.moment, index?.reply(to: hit.moment)].compactMap({ $0 }) where !shown.contains(moment) {
                shown.append(moment)
            }
        }
        shown.sort { ($0.start, $0.id) < ($1.start, $1.id) }
        let listing = shown.enumerated().map { n, moment in
            "[\(n + 1)] \(moment.start.formatted(formatter)), \(moment.speaker): \(moment.text)"
        }.joined(separator: "\n")
        let today = now.formatted(Date.FormatStyle().weekday(.wide).day().month(.wide))
        let prompt = "Today is \(today).\n\nLines:\n\(listing)\n\nQuestion: \(question)"
        let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
        let session = LanguageModelSession(model: model, instructions: Instructions(Self.instructions))
        let draft: Draft
        do {
            draft = try await session.respond(to: prompt, generating: Draft.self, options: GenerationOptions(sampling: .greedy)).content
        } catch {
            throw NoteTaker.translate(error)
        }
        let cited = draft.lines.compactMap { n in shown.indices.contains(n - 1) ? shown[n - 1] : nil }
        let text = draft.answer.trimmingCharacters(in: .whitespacesAndNewlines)
        // No answer, or nothing real behind it: say so.
        guard draft.answered, !text.isEmpty, !cited.isEmpty else { return notFound }
        var unique: [Moment] = []
        for moment in cited where !unique.contains(moment) { unique.append(moment) }
        // Code check: the question's own words (names, things) have to be in what's cited, or close to it.
        let citedText = unique.map { "\($0.speaker) \($0.text)" }.joined(separator: " ")
        let asked = Set(RecallIndex.tokens(TimeFilter.parse(question, now: now)?.remainder ?? question))
        let said = Set(RecallIndex.tokens(citedText))
        let close = RecallIndex.vector(for: question).flatMap { q in RecallIndex.vector(for: citedText).map { RecallIndex.cosine(q, $0) } } ?? 0
        guard asked.isEmpty || !asked.isDisjoint(with: said) || close > 0.6 else { return notFound }
        // The model checks itself, on the cited lines alone.
        let check = LanguageModelSession(model: model, instructions: Instructions("You check whether a few lines from the user's conversations answer a question. \"Me\" is the user."))
        let lines = unique.map { "\($0.speaker): \($0.text)" }.joined(separator: "\n")
        if let verdict = try? await check.respond(to: "Lines:\n\(lines)\n\nQuestion: \(question)", generating: Check.self,
                                                   options: GenerationOptions(sampling: .greedy)).content, !verdict.answers {
            return notFound
        }
        return Answer(text: text, citations: unique, found: true)
    }
}

extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
