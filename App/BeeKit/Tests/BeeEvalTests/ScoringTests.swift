import Foundation
import Testing
@testable import BeeEval

@Suite struct ScoringTests {
    typealias Item = EvalConversation.Item

    @Test func matchesTheSameMomentInOtherWords() {
        let labels = EvalConversation.Labels(media: false, items: [
            Item(task: "Send Sam the deck", owner: .me, quote: "I'll send you the deck by Friday"),
        ])
        let predicted = [Item(task: "Email the presentation to Sam", owner: .me, quote: "send you the deck by Friday")]
        let result = Scoring.score(id: "a", predicted: predicted, media: false, labels: labels)
        #expect(result.matched == 1)
        #expect(result.precision == 1 && result.recall == 1)
        #expect(result.ownerAccuracy == 1)
        #expect(result.misses.isEmpty)
    }

    @Test func countsExtraAndMissingItems() {
        let labels = EvalConversation.Labels(media: false, items: [
            Item(task: "Book the room", owner: .me, quote: "sure, I'll book the room for Tuesday"),
            Item(task: "Email the client", owner: .other, quote: "I'll email the client tomorrow"),
        ])
        let predicted = [
            Item(task: "Book the meeting room", owner: .me, quote: "I'll book the room for Tuesday"),
            Item(task: "Email the client", owner: .me, quote: "I'll email the client tomorrow"), // wrong owner
            Item(task: "Rent a scooter in Goa", owner: .me, quote: "we should rent a scooter"), // invented
        ]
        let result = Scoring.score(id: "b", predicted: predicted, media: false, labels: labels)
        #expect(result.matched == 2)
        #expect(result.predicted == 3 && result.expected == 2)
        #expect(result.ownerRight == 1)
        #expect(result.misses == ["b"])
    }

    @Test func chargesToDosFromTVToMedia() {
        let labels = EvalConversation.Labels(media: true, items: [])
        let predicted = [Item(task: "Buy the blender", owner: .me, quote: "order now and get two")]
        let result = Scoring.score(id: "tv", predicted: predicted, media: false, labels: labels)
        #expect(result.itemsFromMedia == 1)
        #expect(result.mediaRight == 0)
        #expect(result.precision == 0)
    }

    @Test func anEmptyConversationLeftEmptyIsRight() {
        let result = Scoring.score(id: "c", predicted: [], media: false, labels: .init(media: false, items: []))
        #expect(result.precision == 1 && result.recall == 1 && result.misses.isEmpty)
    }

    @Test func loadsTheSyntheticSet() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appending(path: "../../../../tools/eval/synthetic").standardizedFileURL
        let set = try EvalConversation.load(from: folder)
        #expect(set.count >= 12)
        #expect(set.allSatisfy { $0.labels != nil && $0.source == "synthetic" })
        // Every labelled quote is really in its transcript.
        for conversation in set {
            let text = conversation.utterances.map(\.text).joined(separator: " ").lowercased()
            for item in conversation.labels?.items ?? [] {
                #expect(text.contains(item.quote.lowercased()), "\(conversation.id): \(item.quote)")
            }
        }
    }
}
