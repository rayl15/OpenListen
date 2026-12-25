import Foundation

/// Scores extracted to-dos against labels. A prediction matches a label when their quotes share most of
/// their words, or failing that their tasks do: the model's wording varies, the moment it points at
/// shouldn't.
public enum Scoring {
    public struct Result: Sendable, Equatable {
        public var conversations = 0
        public var predicted = 0
        public var expected = 0
        public var matched = 0
        /// Matched items whose owner (Me or someone else) was right.
        public var ownerRight = 0
        /// Items predicted in conversations labelled as TV or other media.
        public var itemsFromMedia = 0
        public var mediaRight = 0
        public var mediaLabelled = 0
        /// Per conversation: ids with a wrong or missing item, for reading.
        public var misses: [String] = []

        public init() {}

        public var precision: Double { predicted == 0 ? 1 : Double(matched) / Double(predicted) }
        public var recall: Double { expected == 0 ? 1 : Double(matched) / Double(expected) }
        public var f1: Double { precision + recall == 0 ? 0 : 2 * precision * recall / (precision + recall) }
        public var ownerAccuracy: Double { matched == 0 ? 1 : Double(ownerRight) / Double(matched) }

        public mutating func add(_ other: Result) {
            conversations += other.conversations
            predicted += other.predicted
            expected += other.expected
            matched += other.matched
            ownerRight += other.ownerRight
            itemsFromMedia += other.itemsFromMedia
            mediaRight += other.mediaRight
            mediaLabelled += other.mediaLabelled
            misses += other.misses
        }
    }

    public static let threshold = 0.5

    /// One conversation. `media`: what the extractor said about TV.
    public static func score(id: String, predicted: [EvalConversation.Item], media: Bool,
                             labels: EvalConversation.Labels) -> Result {
        var result = Result()
        result.conversations = 1
        result.predicted = predicted.count
        result.expected = labels.items.count
        result.mediaLabelled = 1
        if media == labels.media { result.mediaRight = 1 }
        if labels.media { result.itemsFromMedia = predicted.count }

        // Greedy: best pairs first.
        var pairs: [(score: Double, p: Int, e: Int)] = []
        for (p, prediction) in predicted.enumerated() {
            for (e, expected) in labels.items.enumerated() {
                let score = similarity(prediction, expected)
                if score >= threshold { pairs.append((score, p, e)) }
            }
        }
        var usedP = Set<Int>(), usedE = Set<Int>()
        for pair in pairs.sorted(by: { $0.score > $1.score }) where !usedP.contains(pair.p) && !usedE.contains(pair.e) {
            usedP.insert(pair.p)
            usedE.insert(pair.e)
            result.matched += 1
            if predicted[pair.p].owner == labels.items[pair.e].owner { result.ownerRight += 1 }
        }
        if result.matched != result.predicted || result.matched != result.expected { result.misses = [id] }
        return result
    }

    static func similarity(_ a: EvalConversation.Item, _ b: EvalConversation.Item) -> Double {
        max(overlap(a.quote, b.quote), overlap(a.task, b.task))
    }

    /// Shared words over the shorter side's words: a quote cut shorter or longer still matches.
    static func overlap(_ a: String, _ b: String) -> Double {
        let x = words(a), y = words(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        return Double(x.intersection(y).count) / Double(min(x.count, y.count))
    }

    static let stopwords: Set = ["the", "a", "an", "to", "and", "or", "of", "i", "you", "it", "is", "be", "will", "i'll",
                                 "on", "for", "in", "at", "by", "me", "my", "your", "that", "this", "can", "ok", "okay"]

    static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.map(String.init).filter { !stopwords.contains($0) })
    }
}
